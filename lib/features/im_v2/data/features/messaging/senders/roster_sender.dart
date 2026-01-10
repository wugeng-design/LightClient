/// Roster 发送器
///
/// 职责：处理 Roster（联系人）相关操作
/// - 订阅管理：subscribe, subscribed, unsubscribe, unsubscribed
/// - 联系人管理：addToRoster, removeFromRoster, addContactAndSubscribe
/// - Roster 查询：requestRoster
///
/// XEP-0237: Roster Versioning
/// RFC 6121: Presence and IM (Subscription)
library;

import 'package:whixp/whixp.dart' show RosterManager;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

/// Roster 发送器
///
/// 使用 whixp RosterManager 处理 Roster 操作
class RosterSender {
  final EventBus _eventBus;
  final ImMetricsCollector? _metrics;

  RosterSender({
    required EventBus eventBus,
    ImMetricsCollector? metrics,
  })  : _eventBus = eventBus,
        _metrics = metrics;

  // ===========================================================================
  // Roster 查询
  // ===========================================================================

  /// 请求 Roster（联系人列表）
  ///
  /// XEP-0237: Roster Versioning
  /// 使用 whixp RosterManager.getRosterSafe()，带错误处理
  Future<void> requestRoster() async {
    final watch = _metrics?.startOperation('outbound_roster');

    // 使用 whixp RosterManager 安全方法
    final result = await RosterManager.getRosterSafe();

    if (watch != null) {
      _metrics!.endOperation(
        'outbound_roster',
        watch,
        success: result.success,
        errorType: result.success ? null : 'RosterError',
      );
    }

    if (!result.success) {
      imLogError('Roster 请求失败 - ${result.error}', tag: 'RosterSender');

      _eventBus.emit(SystemError(
        source: 'RosterSender.requestRoster',
        error: result.error ?? 'Unknown error',
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      throw Exception(result.error);
    }

    final itemCount = result.data?.items.length ?? 0;
    imLogSuccess('Roster 请求成功 - $itemCount 个联系人', tag: 'RosterSender');
  }

  // ===========================================================================
  // 订阅管理
  // ===========================================================================

  /// 发送 Roster 订阅请求（添加好友）
  ///
  /// RFC 6121: 向对方发送订阅请求
  /// 用于请求订阅对方的在线状态
  ///
  /// [to] 目标用户的 JID（例如 user@domain）
  void sendSubscribe(String to) {
    try {
      RosterManager.subscribe(to);
      imLog('订阅请求 - $to', tag: 'RosterSender');
    } catch (e) {
      imLogWarn('订阅请求失败 - $to: $e', tag: 'RosterSender');
    }
  }

  /// 接受 Roster 订阅请求（同意添加）
  ///
  /// RFC 6121: 接受对方的订阅请求
  /// 用于允许对方订阅自己的在线状态
  ///
  /// [to] 请求者的 JID
  void sendSubscribed(String to) {
    try {
      RosterManager.subscribed(to);
      imLog('订阅接受 - $to', tag: 'RosterSender');
    } catch (e) {
      imLogWarn('订阅接受失败 - $to: $e', tag: 'RosterSender');
    }
  }

  /// 取消订阅对方状态
  ///
  /// RFC 6121: 取消对目标用户在线状态的订阅
  ///
  /// [to] 目标用户的 JID
  void sendUnsubscribe(String to) {
    try {
      RosterManager.unsubscribe(to);
      imLog('取消订阅 - $to', tag: 'RosterSender');
    } catch (e) {
      imLogWarn('取消订阅失败 - $to: $e', tag: 'RosterSender');
    }
  }

  /// 拒绝对方订阅请求
  ///
  /// RFC 6121: 拒绝对方订阅自己的在线状态
  ///
  /// [to] 请求者的 JID
  void sendUnsubscribed(String to) {
    try {
      RosterManager.unsubscribed(to);
      imLog('拒绝订阅 - $to', tag: 'RosterSender');
    } catch (e) {
      imLogWarn('拒绝订阅失败 - $to: $e', tag: 'RosterSender');
    }
  }

  // ===========================================================================
  // 联系人管理
  // ===========================================================================

  /// 添加联系人到 Roster
  ///
  /// 仅添加到 Roster，不发送订阅请求
  ///
  /// [contactBareJid] 联系人 JID
  /// [name] 显示名称
  /// [groups] 分组列表
  Future<void> addToRoster(
    String contactBareJid, {
    String? name,
    List<String> groups = const [],
  }) async {
    // 使用 whixp RosterManager 安全方法
    final result = await RosterManager.addToRosterSafe(contactBareJid, name: name, groups: groups);

    if (!result.success) {
      imLogWarn('添加联系人失败 - $contactBareJid: ${result.error}', tag: 'RosterSender');
      throw Exception(result.error);
    }

    imLog('添加联系人 - $contactBareJid', tag: 'RosterSender');
  }

  /// 从 Roster 删除联系人
  ///
  /// [contactBareJid] 联系人 JID
  Future<void> removeFromRoster(String contactBareJid) async {
    // 使用 whixp RosterManager 安全方法
    final result = await RosterManager.removeFromRosterSafe(contactBareJid);

    if (!result.success) {
      imLogWarn('删除联系人失败 - $contactBareJid: ${result.error}', tag: 'RosterSender');
      throw Exception(result.error);
    }

    imLog('删除联系人 - $contactBareJid', tag: 'RosterSender');
  }

  /// 添加联系人并发送订阅请求
  ///
  /// 组合操作：先添加到 Roster，成功后发送订阅请求
  ///
  /// [contactBareJid] 联系人 JID
  /// [name] 显示名称
  /// [groups] 分组列表
  Future<void> addContactAndSubscribe(
    String contactBareJid, {
    String? name,
    List<String> groups = const [],
  }) async {
    try {
      await RosterManager.addContactAndSubscribe(contactBareJid, name: name, groups: groups);
      imLogSuccess('添加并订阅联系人 - $contactBareJid', tag: 'RosterSender');
    } catch (e) {
      imLogWarn('添加并订阅联系人失败 - $contactBareJid: $e', tag: 'RosterSender');
      rethrow;
    }
  }
}
