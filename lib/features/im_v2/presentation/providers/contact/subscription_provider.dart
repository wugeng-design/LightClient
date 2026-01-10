/// 订阅请求管理 Provider
///
/// 提供订阅请求的状态管理：
/// - 待审批请求列表
/// - 批准/拒绝操作
/// - 待审批数量（用于角标显示）
///
/// DEBUG 模式：显示待审批 UI
/// PRODUCTION 模式：自动处理，UI 隐藏
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/features/contacts/handlers/subscription_handler.dart';
import 'package:arise_edx/features/im_v2/data/features/messaging/senders/roster_sender.dart';

import '../conversation/conversation_provider.dart' show rosterDaoProvider;
import '../connection/im_module_provider.dart' show imRosterSenderRequiredProvider, imSubscriptionHandlerProvider;
import '../user/im_permission_provider.dart';

// ===========================================================================
// SubscriptionHandler Provider
// ===========================================================================

/// RosterSender Provider
///
/// @deprecated 已迁移到 ImModuleManager，使用 imRosterSenderRequiredProvider 替代
///
/// 委托到 ImModuleManager 管理的 RosterSender
final rosterSenderProvider = Provider<RosterSender>((ref) {
  return ref.watch(imRosterSenderRequiredProvider);
});

/// SubscriptionHandler Provider
///
/// @deprecated 已迁移到 ImModuleManager，使用 imSubscriptionHandlerProvider 替代
///
/// 委托到 ImModuleManager 管理的 SubscriptionHandler
final subscriptionHandlerProvider = Provider<SubscriptionHandler>((ref) {
  final handler = ref.watch(imSubscriptionHandlerProvider);
  if (handler == null) {
    throw StateError('ImModuleManager 未初始化，SubscriptionHandler 不可用');
  }
  return handler;
});

// ===========================================================================
// Pending Subscriptions Provider
// ===========================================================================

/// 待审批订阅请求列表 Provider
///
/// 监听 SubscriptionHandler 的 pendingStream
final pendingSubscriptionsProvider = StreamProvider<List<PendingSubscription>>((ref) {
  final handler = ref.watch(subscriptionHandlerProvider);

  // 初始值
  final initial = handler.pendingRequests;

  // 将 Stream 与初始值合并（直接使用 startWith 扩展）
  return handler.pendingStream.startWith(initial);
});

/// 待审批数量 Provider
///
/// 用于角标显示
final pendingSubscriptionCountProvider = Provider<int>((ref) {
  final pendingAsync = ref.watch(pendingSubscriptionsProvider);
  return pendingAsync.maybeWhen(
    data: (list) => list.length,
    orElse: () => 0,
  );
});

/// 是否有待审批请求 Provider
final hasPendingSubscriptionsProvider = Provider<bool>((ref) {
  return ref.watch(pendingSubscriptionCountProvider) > 0;
});

// ===========================================================================
// Subscription Actions
// ===========================================================================

/// 订阅操作 Provider
///
/// 提供批准/拒绝/清空操作
final subscriptionActionsProvider = Provider<SubscriptionActions>((ref) {
  final handler = ref.watch(subscriptionHandlerProvider);
  return SubscriptionActions(handler);
});

/// 订阅操作
class SubscriptionActions {
  final SubscriptionHandler _handler;

  SubscriptionActions(this._handler);

  /// 批准订阅请求
  ///
  /// 发送 subscribed 响应，并发起反向订阅
  void approve(String bareJid) {
    _handler.approveRequest(bareJid);
  }

  /// 拒绝订阅请求
  ///
  /// 发送 unsubscribed 响应
  void deny(String bareJid) {
    _handler.denyRequest(bareJid);
  }

  /// 清空待审批列表
  void clearAll() {
    _handler.clearPending();
  }

  /// 批准所有待审批请求
  void approveAll() {
    final pending = _handler.pendingRequests.toList();
    for (final request in pending) {
      _handler.approveRequest(request.userBareJid);
    }
  }
}

// ===========================================================================
// Debug Mode Helper
// ===========================================================================

/// 是否显示订阅管理 UI
///
/// - DEBUG 模式 (kImDebugBypassPermissions=true): 显示 UI
/// - PRODUCTION 模式: 隐藏 UI（自动处理）
final showSubscriptionUIProvider = Provider<bool>((ref) {
  return kImDebugBypassPermissions;
});

// ===========================================================================
// Stream Extension
// ===========================================================================

extension _StreamStartWith<T> on Stream<T> {
  /// 在流的开头插入初始值
  Stream<T> startWith(T initialValue) async* {
    yield initialValue;
    await for (final event in this) {
      yield event;
    }
  }
}

// ===========================================================================
// Roster Subscription Provider
// ===========================================================================

/// 好友订阅状态
///
/// 封装 XMPP 订阅状态，提供便捷的判断方法
class ContactSubscriptionState {
  /// 订阅状态字符串: 'both', 'to', 'from', 'none', null
  final String? subscription;

  const ContactSubscriptionState(this.subscription);

  /// 是否已互相订阅（可以看到对方在线状态）
  bool get isBoth => subscription == 'both';

  /// 是否订阅了对方（我可以看到对方在线状态）
  bool get hasSubscribedTo => subscription == 'both' || subscription == 'to';

  /// 是否被对方订阅（对方可以看到我的在线状态）
  bool get isSubscribedBy => subscription == 'both' || subscription == 'from';

  /// 是否没有任何订阅关系
  bool get isNone => subscription == null || subscription == 'none';

  /// 获取用于显示的描述文本
  String getDisplayText({
    required String bothText,
    required String toText,
    required String fromText,
    required String noneText,
  }) {
    switch (subscription) {
      case 'both':
        return bothText;
      case 'to':
        return toText;
      case 'from':
        return fromText;
      default:
        return noneText;
    }
  }
}

/// 获取好友订阅状态
///
/// 从 ImRoster 表获取订阅状态（v7 推荐）
///
/// [bareJid] 好友的 bare JID
/// 返回 ContactSubscriptionState，可以判断是否已订阅
final rosterSubscriptionProvider =
    FutureProvider.family<ContactSubscriptionState, String>((ref, bareJid) async {
  final rosterDao = ref.watch(rosterDaoProvider);
  final roster = await rosterDao.getByBareJid(bareJid);
  return ContactSubscriptionState(roster?.subscription);
});

/// v7 新增：监听好友订阅状态（响应式）
///
/// 从 ImRoster 表监听订阅状态变化
///
/// [bareJid] 好友的 bare JID
/// 当 ImRoster 表发生变化时自动更新
final rosterSubscriptionStreamProvider =
    StreamProvider.family<ContactSubscriptionState, String>((ref, bareJid) async* {
  final rosterDao = ref.watch(rosterDaoProvider);

  // 首先获取当前值
  final initial = await rosterDao.getByBareJid(bareJid);
  yield ContactSubscriptionState(initial?.subscription);

  // 然后监听变化
  await for (final rosters in rosterDao.watchAll()) {
    final roster = rosters.where((r) => JidHelper.equalsBareJid(r.bareJid, bareJid)).firstOrNull;
    yield ContactSubscriptionState(roster?.subscription);
  }
});
