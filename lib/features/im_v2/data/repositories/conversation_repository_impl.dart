import '../../core/utils/jid_helper.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/conversation_repository.dart';
import '../../presentation/services/im_user_info_service.dart' show SyncMode;
import '../infrastructure/database/daos/conversations_dao.dart';
import '../infrastructure/database/daos/groups_dao.dart';
import '../mappers/conversation_mapper.dart';

/// 会话仓库实现
///
/// 使用 Drift 数据库实现会话数据访问
/// 依赖: ConversationsDao (数据访问), ConversationMapper (数据映射)
///
/// Phase 11-B: 集成 ContactRepository 获取真实联系人信息
/// Phase 17: 集成 GroupsDao 获取群聊名称
/// Phase 26: 简化 Repository，异步数据增强逻辑移至 Provider 层
///          - watchConversations() 只做同步映射
///          - enrichConversations() 静态方法供 Provider 调用
class ConversationRepositoryImpl implements ConversationRepository {
  final ConversationsDao _dao;

  /// 构造函数
  ///
  /// Phase 26: 简化参数，GroupsDao/ContactRepository/currentUserUid
  /// 改为通过 enrichConversations() 静态方法的参数传入
  /// 这样 Provider 层可以使用 ref.watch() 获取最新实例
  ConversationRepositoryImpl(this._dao);

  @override
  Stream<List<Conversation>> watchConversations() {
    // Phase 26: 简化 Repository，只做基础映射
    // 异步数据增强（联系人同步、群组信息）移至 Provider 层
    // 这样 Provider 重建时，整个 Stream 转换链都会重建，避免旧引用问题
    return _dao.watchConversations().map((dbConvList) {
      // 基础转换：Drift 实体 → Domain 实体（无联系人/群组信息）
      final conversations = dbConvList.map((dbConv) {
        return ConversationMapper.toDomain(dbConv, null, null);
      }).toList();

      // 排序：置顶优先 → 时间降序
      conversations.sort((a, b) {
        if (a.isPinned != b.isPinned) {
          return a.isPinned ? -1 : 1;
        }
        return b.lastMessageTime.compareTo(a.lastMessageTime);
      });

      return conversations;
    });
  }

  /// 数据增强：填充联系人和群组信息
  ///
  /// Phase 26: 提取为独立方法，供 Provider 层调用
  /// Provider 层可以使用 ref.watch() 获取最新的依赖实例
  ///
  /// v2.6 班级群优化：优先使用班级成员接口
  /// - 班级群：调用 /api/v1/classes/{classId}/members（一次性获取所有成员）
  /// - 非班级 JID：通过 batch-jid 接口补充
  ///
  /// v2.6.1 防抖优化：避免频繁触发
  /// - 会话列表首次加载：同步所有班级群（合理）
  /// - 进入群聊详情页标记已读：不应该再次同步（防抖）
  ///
  /// [conversations] 基础会话列表（无联系人/群组信息）
  /// [contactRepository] 联系人仓库（从 Provider 传入，确保最新实例）
  /// [groupsDao] 群组 DAO（从 Provider 传入，确保最新实例）
  /// [imUserInfoService] IM 用户信息服务（用于班级群成员同步）
  /// [currentUserUid] 当前用户 UID
  ///
  /// 返回增强后的会话列表
  static Future<List<Conversation>> enrichConversations({
    required List<Conversation> conversations,
    required ContactRepository? contactRepository,
    required GroupsDao? groupsDao,
    required dynamic imUserInfoService, // ImUserInfoService
    required int currentUserUid,
  }) async {
    if (conversations.isEmpty) return conversations;

    // 分类：单聊 vs 群聊
    final singleChatJids = conversations
        .where((conv) => !JidHelper.isGroupJid(conv.id))
        .map((conv) => conv.id)
        .toList();

    final groupBareJids = conversations
        .where((conv) => JidHelper.isGroupJid(conv.id))
        .map((conv) => conv.id)
        .toList();

    // v2.7.1 重构：单聊用户信息获取策略
    //
    // 问题：之前只读本地缓存，缓存未命中时触发懒加载（防抖队列）
    // 但 ImUserCache 变化不会触发 conversationProvider 刷新，导致 UI 不更新
    //
    // 解决方案：使用 ImUserInfoService.syncUserInfoByJids 同步获取
    // - 内部先查缓存，缓存未命中调用 batch-jid API
    // - 同步等待结果，立即拿到数据用于 UI 显示
    //
    // 设计考量：
    // - 单聊数量通常 < 20，同步获取不会明显阻塞
    // - 群聊使用 ensureGroupMembersInfo（班级群成员可能很多，有缓存机制）
    Map<String, dynamic> contactsMap = {};
    if (imUserInfoService != null && singleChatJids.isNotEmpty) {
      try {
        // 使用 ImUserInfoService 同步获取单聊用户信息
        // 内部会先查缓存，缓存未命中再调用 batch-jid API
        contactsMap = await imUserInfoService.syncUserInfoByJids(singleChatJids);
      } catch (e) {
        // 数据库关闭等错误：跳过，使用空 map
      }
    }

    // 获取群组信息（群聊）
    final groupsMap = <String, dynamic>{};
    if (groupsDao != null && groupBareJids.isNotEmpty) {
      try {
        for (final roomBareJid in groupBareJids) {
          final group = await groupsDao.getGroup(roomBareJid);
          if (group != null) {
            groupsMap[roomBareJid] = group;
          }
        }
      } catch (e) {
        // 群组查询失败：跳过
      }
    }

    // v2.6.1 优化：班级群成员同步（会话列表加载时）
    // v20: classId 已迁移到 ApiGroups 表，此处暂时禁用班级群成员同步
    //
    // TODO(api-groups): 需要从 ApiGroups 获取 classId，重新启用班级群成员同步
    // 原逻辑：遍历 groupsMap，检查 classId != null 的班级群，
    // 调用 imUserInfoService.ensureGroupMembersInfo(roomBareJid, mode: SyncMode.passive)
    //
    // 当前：跳过，等待多数据源架构重构后统一处理

    // 重新映射，填充联系人/群组信息
    return conversations.map((conv) {
      final contactInfo = contactsMap[conv.id];
      final groupInfo = groupsMap[conv.id];

      // 如果没有额外信息，直接返回原对象
      if (contactInfo == null && groupInfo == null) {
        return conv;
      }

      // 有额外信息，更新 name 和 avatarUrl
      String name = conv.name;
      String? avatarUrl = conv.avatarUrl;

      if (contactInfo != null) {
        // 联系人信息：ImContactsData
        name = contactInfo.nickname ?? name;
        avatarUrl = contactInfo.avatar ?? avatarUrl;
      }

      if (groupInfo != null) {
        // 群组信息：Group（只有 name，没有 avatar 字段）
        // 群头像由 GroupAvatarService 单独处理（九宫格成员头像）
        //
        // v20: 简化群名获取逻辑
        // - Groups.name 存储 XMPP 侧群名（来自 Bookmarks/disco#info）
        // - ApiGroups.title 存储业务侧群名（来自业务 API）
        // - 业务群名优先级更高，但需要从 ApiGroups 获取（不在此处处理）
        //
        // TODO(api-groups): 需要从 ApiGroups 获取 title 作为优先显示名称
        name = groupInfo.name;
      }

      return conv.copyWith(
        name: name,
        avatarUrl: avatarUrl,
      );
    }).toList();
  }

  @override
  Future<List<Conversation>> getAllConversations() async {
    final dbConvList = await _dao.getAllConversations();
    final conversations = ConversationMapper.toDomainList(dbConvList);

    // 排序：置顶优先 → 时间降序
    conversations.sort((a, b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      return b.lastMessageTime.compareTo(a.lastMessageTime);
    });

    return conversations;
  }

  @override
  Future<Conversation?> getConversationByJid(String conversationBareJid) async {
    final dbConv = await _dao.getConversationByJid(conversationBareJid);
    return dbConv != null ? ConversationMapper.toDomain(dbConv) : null;
  }

  @override
  Future<void> togglePin(String conversationBareJid) async {
    final conversation = await getConversationByJid(conversationBareJid);
    if (conversation != null) {
      // 会话存在：切换置顶状态
      final companion = ConversationMapper.toCompanion(
        conversation.copyWith(isPinned: !conversation.isPinned),
      );
      await _dao.updateConversation(companion);
    } else {
      // 会话不存在（API 群还没有消息）：创建记录并设为置顶
      await _dao.ensureExists(conversationBareJid);
      // ensureExists 创建的会话默认 isPinned=false，需要再次更新
      final newConversation = await getConversationByJid(conversationBareJid);
      if (newConversation != null) {
        final companion = ConversationMapper.toCompanion(
          newConversation.copyWith(isPinned: true),
        );
        await _dao.updateConversation(companion);
      }
    }
  }

  @override
  Future<void> deleteConversation(String conversationBareJid) async {
    await _dao.deleteConversation(conversationBareJid);
  }

  @override
  Future<void> updateLastMessage({
    required String conversationBareJid,
    required String lastMessageBody,
    required int lastMessageTimestamp,
    bool force = false,
  }) async {
    await _dao.updateLastMessage(conversationBareJid, lastMessageBody, lastMessageTimestamp, force: force);
  }

  @override
  Future<void> incrementUnreadCount(String conversationBareJid) async {
    await _dao.incrementUnreadCount(conversationBareJid);
  }

  @override
  Future<void> resetUnreadCount(String conversationBareJid) async {
    await _dao.resetUnreadCount(conversationBareJid);
  }

  @override
  Future<void> saveDraft(String conversationBareJid, String draft) async {
    await _dao.saveDraft(conversationBareJid, draft);
  }

  @override
  Future<String?> getDraft(String conversationBareJid) async {
    return await _dao.getDraft(conversationBareJid);
  }

  @override
  Future<void> clearDraft(String conversationBareJid) async {
    await _dao.clearDraft(conversationBareJid);
  }

  @override
  Future<void> setMuted(String conversationBareJid, bool isMuted) async {
    final conversation = await getConversationByJid(conversationBareJid);
    if (conversation != null) {
      final companion = ConversationMapper.toCompanion(
        conversation.copyWith(isMuted: isMuted),
      );
      await _dao.updateConversation(companion);
    }
  }
}
