/// 群 API 同步触发器
///
/// 监听 XMPP 消息事件，当收到来自未知群的消息时，
/// 主动调用 v2 API 获取会话信息和群成员。
///
/// 仅在 [DataSourceMode.apiIncremental] 模式下生效。
///
/// 触发场景：
/// - 用户离线期间被添加到群
/// - 首次收到某群的消息但 API 数据未缓存
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/events/event_bus.dart';
import '../../../core/config/im_config.dart';
import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../domain/events/im_event.dart';
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, conversationApiDatasourceProvider, apiGroupSyncServiceProvider;
import '../connection/im_module_provider.dart' show imEventBusRequiredProvider;
import '../infrastructure/api_data_providers.dart' show apiGroupsDaoRequiredProvider;

/// 群 API 同步触发器 Provider
///
/// 在 apiIncremental 模式下：
/// - 监听 MessageReceived 事件
/// - 检测来自未知群的消息（ApiGroups 中无 conversationId）
/// - 主动调用 v2 API 同步群信息和成员
///
/// 其他模式下不做任何处理。
final groupApiSyncTriggerProvider = Provider<GroupApiSyncTrigger>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  // 非 apiIncremental 模式不启用
  if (mode != DataSourceMode.apiIncremental) {
    return GroupApiSyncTrigger.disabled();
  }

  final eventBus = ref.watch(imEventBusRequiredProvider);
  return GroupApiSyncTrigger(ref, eventBus);
});

/// 群 API 同步触发器
class GroupApiSyncTrigger {
  GroupApiSyncTrigger(this._ref, this._eventBus) : _enabled = true {
    _initialize();
  }

  GroupApiSyncTrigger.disabled()
      : _ref = null,
        _eventBus = null,
        _enabled = false;

  final Ref? _ref;
  final EventBus? _eventBus;
  final bool _enabled;
  StreamSubscription? _subscription;

  /// 已处理的群 JID 集合（避免重复触发）
  final Set<String> _processedGroups = {};

  void _initialize() {
    if (!_enabled || _eventBus == null) return;

    imLog('群 API 同步触发器已启用 (apiIncremental 模式)', tag: 'GroupApiSyncTrigger');

    // 监听消息接收事件
    _subscription = _eventBus.on<MessageReceived>().listen((event) {
      _onMessageReceived(event);
    });
  }

  /// 处理消息接收事件
  Future<void> _onMessageReceived(MessageReceived event) async {
    final message = event.message;

    // 只处理群聊消息
    if (message.type != 'groupchat') return;

    // 提取群 JID
    final roomBareJid = JidHelper.normalizeBareJid(message.toJid);

    // 检查是否已处理过（避免频繁触发）
    if (_processedGroups.contains(roomBareJid)) return;

    // 检查该群是否已有 conversationId
    final hasConversationId = await _checkHasConversationId(roomBareJid);
    if (hasConversationId) {
      // 已有数据，标记为已处理
      _processedGroups.add(roomBareJid);
      return;
    }

    // 没有 conversationId，触发 API 同步
    imLog('检测到未知群消息，触发 API 同步: $roomBareJid', tag: 'GroupApiSyncTrigger');
    _processedGroups.add(roomBareJid);

    // 异步执行同步（不阻塞消息处理）
    unawaited(_syncGroupFromApi(roomBareJid));
  }

  /// 检查群是否已有 conversationId
  Future<bool> _checkHasConversationId(String roomBareJid) async {
    if (_ref == null) return false;
    final ref = _ref;

    try {
      final apiGroupsDao = ref.read(apiGroupsDaoRequiredProvider);
      final group = await apiGroupsDao.getGroup(roomBareJid);
      return group?.conversationId != null;
    } catch (e) {
      imLogWarn('检查 conversationId 失败: $e', tag: 'GroupApiSyncTrigger');
      return false;
    }
  }

  /// 从 v2 API 同步群信息
  Future<void> _syncGroupFromApi(String roomBareJid) async {
    if (_ref == null) return;
    final ref = _ref;

    try {
      final apiDatasource = ref.read(conversationApiDatasourceProvider);
      final apiGroupSyncService = ref.read(apiGroupSyncServiceProvider);

      // 1. 调用 by-jid API 获取会话信息
      final conversation = await apiDatasource.getConversationByJid(roomBareJid);

      if (conversation == null) {
        imLogWarn('v2 API 未找到会话: $roomBareJid（可能不是该群成员）',
            tag: 'GroupApiSyncTrigger');
        return;
      }

      imLog('v2 API 获取会话成功: id=${conversation.id}, name=${conversation.name}',
          tag: 'GroupApiSyncTrigger');

      // 2. 同步会话信息到 ApiGroups
      await apiGroupSyncService.syncConversationsToLocal([conversation]);
      imLogSuccess('会话信息已同步到 ApiGroups', tag: 'GroupApiSyncTrigger');

      // 3. 同步群成员
      final result = await apiGroupSyncService.syncGroupMembers(
        conversationId: conversation.id,
        roomBareJid: roomBareJid,
      );
      imLogSuccess('群成员同步完成: ${result.total} 个成员', tag: 'GroupApiSyncTrigger');
    } catch (e) {
      imLogError('群 API 同步失败: $roomBareJid, error: $e', tag: 'GroupApiSyncTrigger');
    }
  }

  /// 清除已处理记录（用于测试或强制刷新）
  void clearProcessedGroups() {
    _processedGroups.clear();
    imLog('已清除已处理群记录', tag: 'GroupApiSyncTrigger');
  }

  void dispose() {
    _subscription?.cancel();
    _processedGroups.clear();
  }
}
