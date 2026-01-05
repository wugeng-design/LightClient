/// 群状态枚举
///
/// 用于判断群会话的显示和交互状态
///
/// 状态流转：
/// ```
/// 业务 API 返回群列表
///        ↓
/// ┌─────────────────────────────────┐
/// │ 群在列表中？                     │
/// ├─────────────────────────────────┤
/// │ ✅ 在列表 → active（正常显示）   │
/// │ ❌ 不在列表                      │
/// │    ├─ 有历史消息 → frozen（冻结）│
/// │    └─ 无历史消息 → hidden（隐藏）│
/// └─────────────────────────────────┘
/// ```
library;

/// 群状态
enum GroupStatus {
  /// 正常 - 用户在群内，可正常交互
  ///
  /// 特征：
  /// - 显示在会话列表
  /// - 可发送消息
  /// - 可查看/管理成员
  /// - 接收实时消息更新
  active('active'),

  /// 冻结 - 用户已离开群（解散/被踢），但有历史消息
  ///
  /// 特征：
  /// - 显示在会话列表（可能有特殊标识）
  /// - 不能发送消息
  /// - 可查看历史消息
  /// - 不更新群信息/成员列表
  frozen('frozen'),

  /// 隐藏 - 用户已离开群，且无历史消息
  ///
  /// 特征：
  /// - 不显示在会话列表
  /// - 数据可保留但不展示
  hidden('hidden');

  const GroupStatus(this.value);

  /// 数据库存储值
  final String value;

  /// 从字符串解析
  static GroupStatus fromString(String? value) {
    return GroupStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => GroupStatus.active,
    );
  }

  /// 是否可以发送消息
  bool get canSendMessage => this == GroupStatus.active;

  /// 是否应该显示在会话列表
  bool get isVisible => this != GroupStatus.hidden;

  /// 是否应该接收实时更新
  bool get shouldReceiveUpdates => this == GroupStatus.active;
}
