part of 'im_event.dart';

// =============================================================================
// 用户信息事件
// =============================================================================
//
// 使用场景:
// - UserInfoUpdated: 用户信息更新（昵称、头像等）
//   - 懒加载完成后通知 UI 刷新
//   - 批量用户信息 API 返回后通知相关页面
//
// 典型流程:
// 1. 消息列表发现缓存未命中 → 触发懒加载
// 2. ImUserInfoService 调用 batch-jid API
// 3. API 返回后保存到 ApiUsers 表
// 4. 发送 UserInfoUpdated 事件
// 5. 聊天页面接收事件 → 刷新消息列表
// =============================================================================

/// 用户信息更新事件
///
/// 当用户信息（昵称、头像等）更新时发送此事件
/// UI 层可以监听此事件，刷新显示
///
/// 使用场景：
/// - batch-jid API 返回后，通知聊天页面刷新
/// - 用户资料更新后，通知相关页面刷新
class UserInfoUpdated extends IMEvent {
  /// 更新的用户 bareJid 列表
  final List<String> updatedBareJids;

  final DateTime _timestamp;

  UserInfoUpdated(this.updatedBareJids) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'UserInfoUpdated(count: ${updatedBareJids.length})';
}
