/// Presence Repository Interface
///
/// 在线状态管理的领域层抽象接口
///
/// 职责：
/// - 定义在线状态操作契约
/// - 隐藏底层 XMPP Presence 协议细节
/// - 为 UseCase 提供统一的状态管理接口
///
/// 架构位置：
/// ```
/// UseCase → PresenceRepository (interface) ← PresenceRepositoryImpl
///                                                      ↓
///                                    SendCoordinator + ReceiveCoordinator
/// ```
///
/// 设计原则：
/// - 依赖倒置：UseCase 依赖抽象接口
/// - 单一职责：只处理在线状态相关操作
/// - 关注点分离：状态管理与消息处理分离
library;

import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';

/// 在线状态枚举
///
/// 对应 XMPP 的 `<show>` 元素值。
enum PresenceStatus {
  /// 在线（默认状态，无 show 元素）
  available,

  /// 离开（暂时离开）
  away,

  /// 忙碌（请勿打扰）
  dnd,

  /// 长时间离开（扩展离开）
  xa,

  /// 离线（不可用）
  unavailable,
}

/// 在线状态仓库接口
///
/// 提供用户在线状态的管理和订阅功能。
///
/// 使用示例：
/// ```dart
/// class SetPresenceUseCase {
///   final PresenceRepository _repository;
///
///   Future<void> execute(PresenceStatus status, {String? statusText}) async {
///     await _repository.setMyPresence(status, statusText: statusText);
///   }
/// }
/// ```
abstract class PresenceRepository {
  // ===========================================================================
  // 自身状态管理
  // ===========================================================================

  /// 设置自己的在线状态
  ///
  /// [status] 状态类型
  /// [statusText] 可选的状态文本（如"开会中"、"午休"）
  /// [priority] 可选的优先级（-128 到 127，默认 0）
  ///
  /// 此方法会立即发送 Presence stanza 到服务器。
  Future<void> setMyPresence(
    PresenceStatus status, {
    String? statusText,
    int? priority,
  });

  /// 获取自己当前的在线状态
  PresenceStatus get myPresence;

  /// 获取自己当前的状态文本
  String? get myStatusText;

  // ===========================================================================
  // 订阅管理
  // ===========================================================================

  /// 订阅某人的在线状态
  ///
  /// 发送订阅请求，对方同意后可以收到其状态更新。
  /// 这是 XMPP Roster 订阅机制的一部分。
  ///
  /// [jid] 目标用户 JID
  Future<void> subscribePresence(String userBareJid);

  /// 取消订阅某人的在线状态
  ///
  /// [jid] 目标用户 JID
  Future<void> unsubscribePresence(String userBareJid);

  /// 批准他人的订阅请求
  ///
  /// [jid] 请求订阅的用户 JID
  Future<void> approveSubscription(String userBareJid);

  /// 拒绝他人的订阅请求
  ///
  /// [jid] 请求订阅的用户 JID
  Future<void> denySubscription(String userBareJid);

  // ===========================================================================
  // 状态查询
  // ===========================================================================

  /// 监听某人的在线状态变化
  ///
  /// [jid] 目标用户 JID
  ///
  /// 返回状态变化流，对方状态变化时自动推送。
  /// 需要先订阅对方的状态（或对方在你的 Roster 中）。
  Stream<ImPresence> watchPresence(String userBareJid);

  /// 监听所有联系人的在线状态
  ///
  /// 返回所有订阅用户的状态变化流。
  Stream<ImPresence> watchAllPresences();

  /// 获取某人当前的在线状态（缓存值）
  ///
  /// [jid] 目标用户 JID
  ///
  /// 返回最后一次收到的状态，如果没有记录返回 null。
  Future<ImPresence?> getPresence(String userBareJid);

  /// 批量获取多人的在线状态（缓存值）
  ///
  /// [jids] 目标用户 JID 列表
  ///
  /// 返回 JID 到状态的映射。
  Future<Map<String, ImPresence>> getPresences(List<String> jids);

  /// 获取所有已知的在线用户
  ///
  /// 返回当前所有状态为在线的用户 JID 列表。
  Future<List<String>> getOnlineUsers();

  // ===========================================================================
  // 待处理请求
  // ===========================================================================

  /// 获取待处理的订阅请求
  ///
  /// 返回等待当前用户批准的订阅请求列表。
  Future<List<ImPresence>> getPendingSubscriptionRequests();

  /// 监听新的订阅请求
  ///
  /// 当有人请求订阅当前用户的状态时推送通知。
  Stream<ImPresence> watchSubscriptionRequests();
}
