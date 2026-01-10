/// 订阅请求处理器
///
/// 职责：
/// - 监听 PresenceChanged 事件中的订阅请求（type='subscribe'）
/// - DEBUG 模式：存储待审批请求，由用户手动处理
/// - PRODUCTION 模式：根据权限自动批准/拒绝
///
/// 使用示例：
/// ```dart
/// // 在应用启动或连接建立后
/// ref.read(subscriptionHandlerProvider);
/// ```
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/user/im_permission_provider.dart';

import '../../messaging/senders/roster_sender.dart';

/// 待处理的订阅请求
class PendingSubscription {
  final String userBareJid;
  final String? nickname;
  final DateTime receivedAt;

  const PendingSubscription({
    required this.userBareJid,
    this.nickname,
    required this.receivedAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PendingSubscription &&
          runtimeType == other.runtimeType &&
          JidHelper.equalsBareJid(userBareJid, other.userBareJid);

  @override
  int get hashCode => JidHelper.normalizeBareJid(userBareJid).hashCode;
}

/// 订阅请求处理器
///
/// 监听 PresenceChanged 事件，处理订阅请求
///
/// 安全特性：
/// - 构造时绑定 userBareJid，用于日志追踪
/// - dispose 后不再处理事件，防止用户切换后的竞态问题
class SubscriptionHandler {
  final EventBus _eventBus;
  final RosterSender _rosterSender;

  /// 当前绑定的用户 bare JID（用于日志标识和防护）
  final String _boundUserBareJid;

  /// 是否已销毁
  bool _disposed = false;

  /// 待处理的订阅请求
  final List<PendingSubscription> _pendingRequests = [];

  /// 待处理请求流控制器
  final _pendingController = StreamController<List<PendingSubscription>>.broadcast();

  StreamSubscription<PresenceChanged>? _subscription;

  SubscriptionHandler({
    required EventBus eventBus,
    required RosterSender rosterSender,
    required String userBareJid,
  })  : _eventBus = eventBus,
        _rosterSender = rosterSender,
        _boundUserBareJid = userBareJid;

  /// 获取待处理请求列表
  List<PendingSubscription> get pendingRequests => List.unmodifiable(_pendingRequests);

  /// 获取待处理请求数量
  int get pendingCount => _pendingRequests.length;

  /// 监听待处理请求变化
  Stream<List<PendingSubscription>> get pendingStream => _pendingController.stream;

  /// 启动订阅处理
  void start() {
    if (_disposed) {
      imLogError('已销毁，无法启动 (user=$_boundUserBareJid)', tag: 'SubscriptionHandler');
      if (kDebugMode) {
        throw StateError('SubscriptionHandler 已销毁，无法启动');
      }
      return;
    }

    if (_subscription != null) {
      imLogWarn('已经在运行 (user=$_boundUserBareJid)', tag: 'SubscriptionHandler');
      return;
    }

    _subscription = _eventBus.on<PresenceChanged>().listen(_handlePresenceChanged);
    imLogSuccess('已启动 (user=$_boundUserBareJid, debugMode=$kImDebugBypassPermissions)', tag: 'SubscriptionHandler');
  }

  /// 处理 PresenceChanged 事件
  void _handlePresenceChanged(PresenceChanged event) {
    // 安全检查：是否已销毁
    if (_disposed) {
      imLogError(
        '收到事件但已销毁，忽略 (user=$_boundUserBareJid, from=${event.userBareJid})',
        tag: 'SubscriptionHandler',
      );
      if (kDebugMode) {
        throw StateError('SubscriptionHandler 已销毁但仍收到事件: ${event.userBareJid}');
      }
      return;
    }

    final presence = event.presence;

    // 只处理订阅请求 (type='subscribe')
    if (!presence.isSubscriptionRequest) {
      return;
    }

    final bareJid = JidHelper.normalizeBareJid(event.userBareJid);
    imLog('收到订阅请求 - $bareJid (owner=$_boundUserBareJid)', tag: 'SubscriptionHandler');

    // DEBUG 模式：存储待审批（允许手动测试）
    if (kImDebugBypassPermissions) {
      _addPendingRequest(bareJid);
      return;
    }

    // PRODUCTION 模式：自动批准所有请求
    // 业务规则：教育平台场景，允许所有在 Roster 中的用户互相看到在线状态
    _autoApprove(bareJid);
  }

  /// 添加到待审批列表
  void _addPendingRequest(String bareJid) {
    JidHelper.assertBareJid(bareJid, 'bareJid');

    // 避免重复
    if (_pendingRequests.any((r) => JidHelper.equalsBareJid(r.userBareJid, bareJid))) {
      imLogWarn('重复请求，忽略 - $bareJid', tag: 'SubscriptionHandler');
      return;
    }

    final request = PendingSubscription(
      userBareJid: bareJid,
      receivedAt: DateTime.now(),
    );

    _pendingRequests.add(request);
    _notifyPendingChanged();

    imLog('添加待审批 - $bareJid (共 ${_pendingRequests.length} 个)', tag: 'SubscriptionHandler');
  }

  /// 自动批准订阅请求
  void _autoApprove(String bareJid) {
    _rosterSender.sendSubscribed(bareJid);
    imLogSuccess('自动批准 - $bareJid', tag: 'SubscriptionHandler');

    // 同时发起反向订阅（实现双向订阅）
    _rosterSender.sendSubscribe(bareJid);
    imLog('发起反向订阅 - $bareJid', tag: 'SubscriptionHandler');
  }

  /// 手动批准订阅请求
  void approveRequest(String bareJid) {
    _rosterSender.sendSubscribed(bareJid);
    imLogSuccess('手动批准 - $bareJid', tag: 'SubscriptionHandler');

    // 同时发起反向订阅（实现双向订阅）
    _rosterSender.sendSubscribe(bareJid);
    imLog('发起反向订阅 - $bareJid', tag: 'SubscriptionHandler');

    // 从待审批列表移除
    _removeRequest(bareJid);
  }

  /// 手动拒绝订阅请求
  void denyRequest(String bareJid) {
    _rosterSender.sendUnsubscribed(bareJid);
    imLogError('手动拒绝 - $bareJid', tag: 'SubscriptionHandler');

    // 从待审批列表移除
    _removeRequest(bareJid);
  }

  /// 从待审批列表移除
  void _removeRequest(String bareJid) {
    JidHelper.assertBareJid(bareJid, 'bareJid');

    _pendingRequests.removeWhere((r) => JidHelper.equalsBareJid(r.userBareJid, bareJid));
    _notifyPendingChanged();
    imLog('移除请求 - $bareJid (剩余 ${_pendingRequests.length} 个)', tag: 'SubscriptionHandler');
  }

  /// 通知待审批列表变化
  void _notifyPendingChanged() {
    _pendingController.add(List.unmodifiable(_pendingRequests));
  }

  /// 清空待审批列表
  void clearPending() {
    _pendingRequests.clear();
    _notifyPendingChanged();
    imLog('清空待审批列表', tag: 'SubscriptionHandler');
  }

  /// 停止处理
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _subscription = null;
    _pendingController.close();
    imLog('已停止 (user=$_boundUserBareJid)', tag: 'SubscriptionHandler');
  }
}
