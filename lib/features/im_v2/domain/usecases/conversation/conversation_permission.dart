import '../../../data/features/conversations/datasources/conversation_dto.dart';

/// 会话权限判断
///
/// **职责：聊天页 UI 渲染控制**
///
/// 基于 [ConversationDto] 已有字段进行同步判断，用于控制聊天页 UI 元素的显示。
///
/// 适用场景：
/// - 输入栏显示/隐藏（系统单聊、公告群所有人只读）
/// - 禁言状态提示（被禁言、全员禁言）
/// - 管理入口显示
///
/// 数据来源：
/// - type: 会话类型（0-单聊 1-普通群 2-公告群）
/// - source: 会话来源（0-普通 1-班级 2-临时 3-社区 4-系统）
/// - myRole: 我的角色（0-成员 1-管理员 2-群主）
/// - myMuted: 我是否被禁言
/// - muteAll: 是否全员禁言
///
/// 与 [PermissionService] 的区别：
/// - 本类：同步读取 DTO 字段，用于 UI 渲染
/// - PermissionService：异步查询数据库，用于业务管理操作（发起单聊、管理成员）
///
/// 使用方式：
/// ```dart
/// final permission = ConversationPermission(conversationDto);
/// if (permission.showInputBar) {
///   // 显示输入框
///   if (!permission.canSpeak) {
///     // 显示禁言提示
///     Text(permission.cannotSpeakReason ?? '无法发言');
///   }
/// }
/// ```
///
/// @see PermissionService 业务管理操作权限（发起单聊、管理成员）
class ConversationPermission {
  const ConversationPermission(this.conversation);

  /// 会话数据
  final ConversationDto conversation;

  // ===========================================================================
  // 发言权限
  // ===========================================================================

  /// 是否可以发言
  ///
  /// 判断规则（按优先级）：
  /// 1. 系统通知单聊（source=4）：只读，不能发言
  /// 2. 公告群（type=2）：只读，所有人不能发言
  /// 3. 我被禁言（myMuted=true）：不能发言
  /// 4. 全员禁言（muteAll=true）：仅管理员可发言
  /// 5. 其他情况：可以发言
  bool get canSpeak {
    // 系统通知：只读
    if (conversation.isSystemChat) return false;

    // 公告群：只读（所有人不能发言）
    if (conversation.isAnnouncementGroup) return false;

    // 我被禁言
    if (conversation.myMuted) return false;

    // 全员禁言：仅管理员可发言
    if (conversation.muteAll) {
      return conversation.isAdmin;
    }

    return true;
  }

  /// 不能发言的原因
  ///
  /// 返回 null 表示可以发言
  String? get cannotSpeakReason {
    // 系统通知：不显示原因（因为不显示输入框）
    if (conversation.isSystemChat) return null;

    // 公告群：不显示原因（因为不显示输入框）
    if (conversation.isAnnouncementGroup) return null;

    // 我被禁言
    if (conversation.myMuted) return '你已被禁言';

    // 全员禁言且非管理员
    if (conversation.muteAll && !conversation.isAdmin) {
      return '全员禁言中';
    }

    return null;
  }

  /// 是否显示输入框
  ///
  /// 判断规则：
  /// 1. 系统单聊（source=4，可能是 XMPP 群聊形式）：不显示输入栏
  /// 2. 公告群（type=2）：不显示输入栏（所有人只读）
  /// 3. 其他情况：显示输入栏（即使被禁言也显示，会有禁言提示）
  bool get showInputBar {
    // 系统单聊：不显示输入栏
    if (conversation.isSystemChat) return false;

    // 公告群：不显示输入栏（所有人只读）
    if (conversation.isAnnouncementGroup) return false;

    return true;
  }

  // ===========================================================================
  // 管理权限
  // ===========================================================================

  /// 是否可以修改群设置
  ///
  /// 仅管理员和群主可修改
  bool get canEditGroupSettings => conversation.isGroup && conversation.isAdmin;

  /// 是否可以邀请成员
  ///
  /// 群聊中的任何成员都可以邀请（具体限制由服务端控制）
  bool get canInviteMembers => conversation.isGroup;

  /// 是否可以移除成员
  ///
  /// 仅管理员可移除
  bool get canRemoveMembers => conversation.isGroup && conversation.isAdmin;

  /// 是否可以设置管理员
  ///
  /// 仅群主可设置（myRole=2）
  bool get canSetAdmin => conversation.isGroup && conversation.isOwner;

  /// 是否可以解散群
  ///
  /// 仅群主可解散
  bool get canDisbandGroup => conversation.isGroup && conversation.isOwner;

  /// 是否可以退出群
  ///
  /// 群主不能直接退出（需要先转让）
  bool get canLeaveGroup => conversation.isGroup && !conversation.isOwner;

  /// 是否可以设置禁言
  ///
  /// 仅管理员可设置
  bool get canMuteMembers => conversation.isGroup && conversation.isAdmin;

  /// 是否可以设置全员禁言
  ///
  /// 仅管理员可设置
  bool get canSetMuteAll => conversation.isGroup && conversation.isAdmin;

  // ===========================================================================
  // 显示相关
  // ===========================================================================

  /// 是否显示管理入口
  bool get showManageEntry => conversation.isGroup;

  /// 是否显示成员列表
  bool get showMemberList => conversation.isGroup;

  /// 是否显示群公告
  bool get showGroupAnnouncement => conversation.isGroup;

  @override
  String toString() =>
      'ConversationPermission(canSpeak: $canSpeak, isAdmin: ${conversation.isAdmin})';
}
