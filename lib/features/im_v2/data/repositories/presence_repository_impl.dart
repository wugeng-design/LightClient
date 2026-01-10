/// Presence Repository Implementation
///
/// PresenceRepository 接口的具体实现
///
/// 职责：
/// - 实现 Domain 层定义的在线状态管理契约
/// - 协调 SendCoordinator（发送状态）和 EventBus（接收状态）
/// - 维护本地状态缓存
///
/// 架构位置：
/// ```
/// Domain 层                          Data 层
/// ┌──────────────────┐              ┌────────────────────────────────┐
/// │PresenceRepository│◄──implements──│ PresenceRepositoryImpl         │
/// │   (interface)    │              │   ├─ SendCoordinator (发送)     │
/// │                  │              │   └─ EventBus (接收)            │
/// └──────────────────┘              └────────────────────────────────┘
/// ```
///
/// 注意：当前实现使用内存缓存存储在线状态。
/// 未来可考虑持久化到数据库以支持离线查询。
library;

import 'dart:async';

import '../../core/events/event_bus.dart';
import '../../core/logging/im_logger.dart';
import '../../core/utils/jid_helper.dart';
import '../../domain/entities/im_presence.dart';
import '../../domain/repositories/presence_repository.dart';
import '../module/send_coordinator.dart';

/// 在线状态仓库实现
class PresenceRepositoryImpl implements PresenceRepository {
  final SendCoordinator _sendCoordinator;

  // 保留用于 EventBus 集成（接收入站 Presence）
  // ignore: unused_field
  final EventBus _eventBus;

  /// 自身状态
  PresenceStatus _myPresence = PresenceStatus.available;
  String? _myStatusText;

  /// 他人状态缓存 (JID -> ImPresence)
  final Map<String, ImPresence> _presenceCache = {};

  /// 待处理的订阅请求
  final List<ImPresence> _pendingSubscriptions = [];

  /// 状态变化流控制器
  final StreamController<ImPresence> _presenceController =
      StreamController<ImPresence>.broadcast();

  /// 订阅请求流控制器
  final StreamController<ImPresence> _subscriptionRequestController =
      StreamController<ImPresence>.broadcast();

  /// EventBus 订阅
  StreamSubscription? _presenceSubscription;

  PresenceRepositoryImpl({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus {
    // 订阅 EventBus 中的 Presence 事件
    _subscribeToPresenceEvents();
  }

  // ===========================================================================
  // 自身状态管理
  // ===========================================================================

  @override
  Future<void> setMyPresence(
    PresenceStatus status, {
    String? statusText,
    int? priority,
  }) async {
    _myPresence = status;
    _myStatusText = statusText;

    // 构建 ImPresence 并发送
    final presence = ImPresence(
      from: '', // 发送时不需要 from，服务器会填充
      show: _statusToShow(status),
      status: statusText,
      priority: priority,
      type: status == PresenceStatus.unavailable ? 'unavailable' : null,
    );

    await _sendCoordinator.sendPresence(presence);

    imLog('设置状态 - ${status.name}', tag: 'Presence');
  }

  @override
  PresenceStatus get myPresence => _myPresence;

  @override
  String? get myStatusText => _myStatusText;

  // ===========================================================================
  // 订阅管理
  // ===========================================================================

  @override
  Future<void> subscribePresence(String userBareJid) async {
    _sendCoordinator.sendRosterSubscribe(userBareJid);
    imLog('发送订阅请求 - $userBareJid', tag: 'Presence');
  }

  @override
  Future<void> unsubscribePresence(String userBareJid) async {
    _sendCoordinator.sendRosterUnsubscribe(userBareJid);
    imLog('取消订阅 - $userBareJid', tag: 'Presence');
  }

  @override
  Future<void> approveSubscription(String userBareJid) async {
    _sendCoordinator.sendRosterSubscribed(userBareJid);
    imLog('批准订阅请求 - $userBareJid', tag: 'Presence');

    // 从待处理列表移除
    _pendingSubscriptions.removeWhere((p) => p.from.startsWith(userBareJid));
  }

  @override
  Future<void> denySubscription(String userBareJid) async {
    _sendCoordinator.sendRosterUnsubscribed(userBareJid);
    imLog('拒绝订阅请求 - $userBareJid', tag: 'Presence');

    // 从待处理列表移除
    _pendingSubscriptions.removeWhere((p) => p.from.startsWith(userBareJid));
  }

  // ===========================================================================
  // 状态查询
  // ===========================================================================

  @override
  Stream<ImPresence> watchPresence(String userBareJid) {
    final bareJid = JidHelper.normalizeBareJid(userBareJid);
    return _presenceController.stream.where((presence) {
      return JidHelper.equalsBareJid(presence.from, bareJid);
    });
  }

  @override
  Stream<ImPresence> watchAllPresences() {
    return _presenceController.stream;
  }

  @override
  Future<ImPresence?> getPresence(String userBareJid) async {
    final bareJid = JidHelper.normalizeBareJid(userBareJid);
    return _presenceCache[bareJid];
  }

  @override
  Future<Map<String, ImPresence>> getPresences(List<String> jids) async {
    final result = <String, ImPresence>{};
    for (final userBareJid in jids) {
      final bareJid = JidHelper.normalizeBareJid(userBareJid);
      final presence = _presenceCache[bareJid];
      if (presence != null) {
        result[bareJid] = presence;
      }
    }
    return result;
  }

  @override
  Future<List<String>> getOnlineUsers() async {
    return _presenceCache.entries
        .where((entry) => entry.value.isOnline)
        .map((entry) => entry.key)
        .toList();
  }

  // ===========================================================================
  // 待处理请求
  // ===========================================================================

  @override
  Future<List<ImPresence>> getPendingSubscriptionRequests() async {
    return List.unmodifiable(_pendingSubscriptions);
  }

  @override
  Stream<ImPresence> watchSubscriptionRequests() {
    return _subscriptionRequestController.stream;
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 订阅 EventBus 中的 Presence 事件
  void _subscribeToPresenceEvents() {
    // 监听 PresenceReceived 事件（需要在 im_event.dart 中定义）
    // 目前 ReceiveCoordinator 通过 EventBus 发布 presence 事件
    // TODO: 确认事件类型并订阅
    imLog('等待 EventBus Presence 事件集成', tag: 'Presence');
  }

  /// 处理收到的 Presence
  ///
  /// 将由 _subscribeToPresenceEvents 中的 EventBus 订阅调用
  // ignore: unused_element
  void _handlePresenceReceived(ImPresence presence) {
    final bareJid = JidHelper.normalizeBareJid(presence.from);

    // 处理订阅请求
    if (presence.isSubscriptionRequest) {
      _pendingSubscriptions.add(presence);
      _subscriptionRequestController.add(presence);
      imLog('收到订阅请求 - $bareJid', tag: 'Presence');
      return;
    }

    // 更新缓存
    _presenceCache[bareJid] = presence;

    // 通知监听者
    _presenceController.add(presence);

    imLog('状态更新 - $bareJid: ${presence.show}', tag: 'Presence');
  }

  /// 将 PresenceStatus 转换为 XMPP show 值
  String? _statusToShow(PresenceStatus status) {
    switch (status) {
      case PresenceStatus.available:
        return null; // available 不需要 show 元素
      case PresenceStatus.away:
        return 'away';
      case PresenceStatus.dnd:
        return 'dnd';
      case PresenceStatus.xa:
        return 'xa';
      case PresenceStatus.unavailable:
        return null; // unavailable 通过 type 表示
    }
  }

  /// 释放资源
  void dispose() {
    _presenceSubscription?.cancel();
    _presenceController.close();
    _subscriptionRequestController.close();
  }
}
