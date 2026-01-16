/// 会话数据确保器
///
/// 确保进入聊天页前，会话相关数据已同步到本地数据库：
/// - 群聊：ApiGroups 表有记录
/// - 单聊：ApiUsers 表有对方信息
///
/// 使用场景：
/// - 从搜索结果进入聊天页
/// - 从新建会话进入聊天页
/// - 从联系人进入聊天页
/// - 创建群组后同步数据
///
/// 策略：
/// 1. 检查本地缓存（ApiGroups/ApiUsers）
/// 2. 缓存未命中时，调用 by-jid API 同步
/// 3. 同步成功后，返回完整的 Conversation 对象
library;

import 'dart:async';

import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../../../domain/entities/conversation.dart';
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../../infrastructure/database/daos/api_users_dao.dart';
import '../../sync/api/api_group_sync_service.dart';
import '../datasources/conversation_dto.dart';

/// 会话数据确保器
///
/// 在导航到聊天页前，确保以下数据已就绪：
/// - 群聊：ApiGroups 表有记录，后台触发成员同步
/// - 单聊：ApiUsers 表有对方信息
class ConversationDataEnsurer {
  ConversationDataEnsurer({
    required ApiGroupSyncService apiGroupSyncService,
    required ApiGroupsDao apiGroupsDao,
    required ApiUsersDao apiUsersDao,
  })  : _apiGroupSyncService = apiGroupSyncService,
        _apiGroupsDao = apiGroupsDao,
        _apiUsersDao = apiUsersDao;

  final ApiGroupSyncService _apiGroupSyncService;
  final ApiGroupsDao _apiGroupsDao;
  final ApiUsersDao _apiUsersDao;

  static const String _tag = 'ConvDataEnsurer';

  /// 正在同步中的 JID 集合（防止并发重复请求）
  final _syncingJids = <String>{};
  final _syncCompleters = <String, Completer<void>>{};

  // ===========================================================================
  // 主入口
  // ===========================================================================

  /// 确保会话数据完整
  ///
  /// [conversationJid] 会话 JID（单聊或群聊）
  /// [fallbackName] 会话名称（API 获取失败时的备用）
  /// [fallbackAvatarUrl] 头像 URL（API 获取失败时的备用）
  ///
  /// 返回增强后的 Conversation 对象
  Future<Conversation> ensureConversationData({
    required String conversationJid,
    String? fallbackName,
    String? fallbackAvatarUrl,
  }) async {
    final normalizedJid = JidHelper.normalizeBareJid(conversationJid);
    final isGroup = JidHelper.isGroupJid(normalizedJid);

    imLog(
      '📋 确保会话数据: $normalizedJid (isGroup=$isGroup)',
      tag: _tag,
    );

    try {
      if (isGroup) {
        return await _ensureGroupConversation(
          roomBareJid: normalizedJid,
          fallbackName: fallbackName,
          fallbackAvatarUrl: fallbackAvatarUrl,
        );
      } else {
        return await _ensurePrivateConversation(
          userBareJid: normalizedJid,
          fallbackName: fallbackName,
          fallbackAvatarUrl: fallbackAvatarUrl,
        );
      }
    } catch (e) {
      imLogWarn('📋 确保数据失败，使用 fallback: $e', tag: _tag);
      return _buildFallbackConversation(
        jid: normalizedJid,
        name: fallbackName,
        avatarUrl: fallbackAvatarUrl,
        isGroup: isGroup,
      );
    }
  }

  // ===========================================================================
  // 群聊数据确保
  // ===========================================================================

  /// 确保群聊数据完整
  Future<Conversation> _ensureGroupConversation({
    required String roomBareJid,
    String? fallbackName,
    String? fallbackAvatarUrl,
  }) async {
    // 1. 检查本地缓存
    var apiGroup = await _apiGroupsDao.getGroup(roomBareJid);

    if (apiGroup != null) {
      imLog('📋 群数据已缓存: ${apiGroup.title}', tag: _tag);
      return _buildConversationFromApiGroup(apiGroup, fallbackAvatarUrl);
    }

    // 2. 缓存未命中，调用 API 同步
    imLog('📋 群数据未缓存，调用 API 同步: $roomBareJid', tag: _tag);

    final dto = await _syncConversationByJidWithDedup(roomBareJid);

    // 同步完成后（无论是本次同步还是等待其他并发请求），重新检查数据库
    apiGroup = await _apiGroupsDao.getGroup(roomBareJid);
    if (apiGroup != null) {
      return _buildConversationFromApiGroup(apiGroup, fallbackAvatarUrl);
    }

    // 如果 dto 有值但数据库没有（理论上不应该发生），用 dto
    if (dto != null) {
      return _buildConversationFromDto(dto);
    }

    // 3. API 也没数据，使用 fallback
    imLogWarn('📋 API 未找到群: $roomBareJid', tag: _tag);
    return _buildFallbackConversation(
      jid: roomBareJid,
      name: fallbackName,
      avatarUrl: fallbackAvatarUrl,
      isGroup: true,
    );
  }

  /// 公开方法：确保群数据（用于创建群后同步）
  ///
  /// 只同步数据，不返回 Conversation
  Future<void> ensureGroupData(String roomBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);

    // 检查是否已有缓存
    final existing = await _apiGroupsDao.getGroup(normalizedJid);
    if (existing != null) {
      imLog('📋 群数据已存在: ${existing.title}', tag: _tag);
      return;
    }

    // 同步数据
    await _syncConversationByJidWithDedup(normalizedJid);
  }

  // ===========================================================================
  // 单聊数据确保
  // ===========================================================================

  /// 确保单聊数据完整
  Future<Conversation> _ensurePrivateConversation({
    required String userBareJid,
    String? fallbackName,
    String? fallbackAvatarUrl,
  }) async {
    // 1. 检查本地缓存
    final apiUser = await _apiUsersDao.getByBareJid(userBareJid);

    if (apiUser != null) {
      imLog('📋 用户数据已缓存: ${apiUser.name}', tag: _tag);
      return _buildConversationFromApiUser(apiUser);
    }

    // 2. 缓存未命中，尝试通过 by-jid API 获取
    // 单聊的 by-jid API 可能返回会话信息
    imLog('📋 用户数据未缓存，调用 API: $userBareJid', tag: _tag);

    final dto = await _syncConversationByJidWithDedup(userBareJid);

    // 同步完成后，重新检查数据库（可能由并发请求完成）
    final updatedApiUser = await _apiUsersDao.getByBareJid(userBareJid);
    if (updatedApiUser != null) {
      return _buildConversationFromApiUser(updatedApiUser);
    }

    // 如果 dto 有值且是单聊，使用 dto
    if (dto != null && !dto.isGroup) {
      return _buildConversationFromDto(dto);
    }

    // 3. API 也没数据，使用 fallback
    imLogWarn('📋 API 未找到用户会话: $userBareJid', tag: _tag);
    return _buildFallbackConversation(
      jid: userBareJid,
      name: fallbackName,
      avatarUrl: fallbackAvatarUrl,
      isGroup: false,
    );
  }

  /// 公开方法：确保用户数据
  Future<void> ensureUserData(String userBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(userBareJid);

    // 检查是否已有缓存
    final existing = await _apiUsersDao.getByBareJid(normalizedJid);
    if (existing != null) {
      imLog('📋 用户数据已存在: ${existing.name}', tag: _tag);
      return;
    }

    // 单聊场景：尝试通过 by-jid API 获取
    await _syncConversationByJidWithDedup(normalizedJid);
  }

  // ===========================================================================
  // API 同步（带去重）
  // ===========================================================================

  /// 通过 JID 同步会话（带并发去重）
  Future<ConversationDto?> _syncConversationByJidWithDedup(String jid) async {
    // 检查是否正在同步
    if (_syncingJids.contains(jid)) {
      imLog('📋 等待已有同步完成: $jid', tag: _tag);
      await _syncCompleters[jid]?.future;
      // 同步完成后，重新从数据库获取
      return null; // 调用方会重新查数据库
    }

    // 标记开始同步
    _syncingJids.add(jid);
    _syncCompleters[jid] = Completer<void>();

    try {
      return await _apiGroupSyncService.syncConversationByJid(jid);
    } finally {
      _syncingJids.remove(jid);
      _syncCompleters[jid]?.complete();
      _syncCompleters.remove(jid);
    }
  }

  // ===========================================================================
  // Conversation 构建
  // ===========================================================================

  /// 从 ApiGroup 构建 Conversation
  Conversation _buildConversationFromApiGroup(
    dynamic apiGroup, // ApiGroup from database
    String? fallbackAvatarUrl,
  ) {
    return Conversation(
      id: apiGroup.roomBareJid,
      name: apiGroup.title ?? apiGroup.roomBareJid,
      avatarUrl: fallbackAvatarUrl, // ApiGroups 表目前没有头像字段
      lastMessageTime: DateTime.now(),
      isGroup: true,
    );
  }

  /// 从 ApiUser 构建 Conversation
  Conversation _buildConversationFromApiUser(dynamic apiUser) {
    return Conversation(
      id: apiUser.bareJid,
      name: apiUser.name ?? apiUser.bareJid,
      avatarUrl: apiUser.avatar,
      lastMessageTime: DateTime.now(),
      isGroup: false,
    );
  }

  /// 从 ConversationDto 构建 Conversation
  Conversation _buildConversationFromDto(ConversationDto dto) {
    // 使用 dto.toDomain() 自动计算权限字段
    return dto.toDomain();
  }

  /// 构建 Fallback Conversation
  Conversation _buildFallbackConversation({
    required String jid,
    String? name,
    String? avatarUrl,
    required bool isGroup,
  }) {
    return Conversation(
      id: jid,
      name: name ?? JidHelper.getJidLocalpart(jid) ?? jid,
      avatarUrl: avatarUrl,
      lastMessageTime: DateTime.now(),
      isGroup: isGroup,
    );
  }
}
