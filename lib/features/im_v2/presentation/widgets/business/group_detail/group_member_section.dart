/// 群成员区域（图标样式）
///
/// 显示群成员头像网格，最多显示 10 个
/// - Owner/Admin 显示 + 按钮（邀请成员）
/// - Owner/Admin 显示 - 按钮（移除成员）
/// - 超过限制显示"查看全部"
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../domain/entities/group.dart' show GroupRole;
import '../../../../domain/entities/group_member.dart';
import '../../../providers/group_members_provider.dart' show cachedSmartUserCacheProvider;
import '../../../theme/im_design_tokens.dart';
import '../../base/im_avatar.dart';

/// 群成员区域（图标样式）
class GroupMemberSection extends StatelessWidget {
  const GroupMemberSection({
    super.key,
    required this.members,
    required this.colors,
    required this.sectionTitle,
    required this.viewAllText,
    required this.ownerLabel,
    required this.adminLabel,
    required this.anonymousLabel,
    this.myRole = GroupRole.member,
    this.onViewAllTap,
    this.onMemberTap,
    this.onAddMemberTap,
    this.onRemoveMemberTap,
  });

  final List<ImGroupMember> members;
  final ImColorScheme colors;

  /// 区域标题（i18n）
  final String sectionTitle;

  /// 查看全部文本（带人数参数）
  final String viewAllText;

  /// 群主标签
  final String ownerLabel;

  /// 管理员标签
  final String adminLabel;

  /// 匿名标签（半匿名群成员）
  final String anonymousLabel;

  /// 当前用户角色
  final GroupRole myRole;

  /// 查看全部点击回调
  final VoidCallback? onViewAllTap;

  /// 成员点击回调
  final void Function(ImGroupMember member)? onMemberTap;

  /// 添加成员点击回调（仅 admin/owner）
  final VoidCallback? onAddMemberTap;

  /// 移除成员点击回调（仅 admin/owner）
  final VoidCallback? onRemoveMemberTap;

  /// 最大显示数量（不含操作按钮）
  static const int _maxDisplayCount = 10;

  @override
  Widget build(BuildContext context) {
    // 排序：正式成员在前（按角色排序），匿名成员在后
    final sortedMembers = List<ImGroupMember>.from(members)
      ..sort((a, b) {
        // 1. 匿名成员排后面
        if (a.isAnonymous != b.isAnonymous) {
          return a.isAnonymous ? 1 : -1;
        }
        // 2. 按角色排序：owner > admin > member
        return a.role.index.compareTo(b.role.index);
      });

    // 截取显示的成员
    final displayMembers = sortedMembers.take(_maxDisplayCount).toList();

    // 计算是否需要显示操作按钮
    final canInvite = myRole.canInviteMember && onAddMemberTap != null;
    final canRemove = myRole.canRemoveMember && onRemoveMemberTap != null;

    return Container(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题行
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  sectionTitle,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: colors.textSecondary,
                  ),
                ),
                // 查看全部按钮
                GestureDetector(
                  onTap: onViewAllTap,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        viewAllText,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.textTertiary,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: colors.textTertiary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 头像网格
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                // 成员头像
                ...displayMembers.map((m) => _MemberAvatar(
                      member: m,
                      colors: colors,
                      ownerLabel: ownerLabel,
                      adminLabel: adminLabel,
                      anonymousLabel: anonymousLabel,
                      onTap: onMemberTap != null ? () => onMemberTap!(m) : null,
                    )),
                // + 添加成员按钮
                if (canInvite)
                  _ActionButton(
                    icon: Icons.add,
                    colors: colors,
                    onTap: onAddMemberTap,
                  ),
                // - 移除成员按钮
                if (canRemove)
                  _ActionButton(
                    icon: Icons.remove,
                    colors: colors,
                    onTap: onRemoveMemberTap,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 成员头像组件
class _MemberAvatar extends ConsumerWidget {
  const _MemberAvatar({
    required this.member,
    required this.colors,
    required this.ownerLabel,
    required this.adminLabel,
    required this.anonymousLabel,
    this.onTap,
  });

  final ImGroupMember member;
  final ImColorScheme colors;
  final String ownerLabel;
  final String adminLabel;
  final String anonymousLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 智能获取成员信息（支持 occupant JID → bareJid 映射）
    final smartCache = ref.watch(cachedSmartUserCacheProvider(member.memberXmppJid));
    final userCache = smartCache?.userCache;
    final avatarUrl = userCache?.avatar ?? member.avatar;
    // 优先使用 ImUserCache 中的业务昵称，fallback 到 GroupMembers 表的 nickname
    final displayNickname = (userCache?.nickname?.isNotEmpty ?? false)
        ? userCache!.nickname!
        : member.nickname;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 56,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 头像
            Stack(
              clipBehavior: Clip.none,
              children: [
                // 匿名成员显示灰色遮罩效果
                if (member.isAnonymous)
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.textTertiary.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Icon(
                      Icons.person_outline,
                      size: 28,
                      color: colors.textSecondary,
                    ),
                  )
                else
                  ImAvatar(
                    bareJid: member.memberXmppJid,
                    name: displayNickname.isNotEmpty ? displayNickname : member.nickname,
                    avatarUrl: avatarUrl,
                    size: 48,
                  ),
                // 在线状态指示器（右下角绿点）
                if (member.isOnline)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: colors.success,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.surface, width: 1.5),
                      ),
                    ),
                  ),
                // 角色标识（群主/管理员/访客/未知）- 右上角
                // 只有普通 member 不显示标识
                if (member.role != GroupRole.member)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: _getRoleColor(member.role),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: colors.surface, width: 1),
                      ),
                      child: Icon(
                        _getRoleIcon(member.role),
                        size: 10,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            // 昵称 + 角色文本
            Text(
              _getDisplayName(displayNickname),
              style: TextStyle(
                fontSize: 11,
                color: member.isAnonymous ? colors.textTertiary : colors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  /// 获取显示名称
  ///
  /// [businessNickname] 从 ImUserCache 获取的业务昵称（已经 fallback 过 member.nickname）
  String _getDisplayName(String businessNickname) {
    if (member.isAnonymous) {
      // 匿名成员：优先使用 XMPP nickname，fallback 到匿名标签
      return member.nickname.isNotEmpty ? member.nickname : anonymousLabel;
    }
    // 非匿名成员：优先使用业务昵称
    return businessNickname.isNotEmpty ? businessNickname : '成员';
  }

  Color _getRoleColor(GroupRole role) {
    switch (role) {
      case GroupRole.owner:
        return colors.warning; // 橙色
      case GroupRole.admin:
        return colors.info; // 蓝色
      case GroupRole.visitor:
        return colors.textTertiary; // 灰色
      case GroupRole.unknown:
        return colors.error.withValues(alpha: 0.7); // 红色（异常状态）
      case GroupRole.member:
        return colors.textTertiary;
    }
  }

  IconData _getRoleIcon(GroupRole role) {
    switch (role) {
      case GroupRole.owner:
        return Icons.star; // ⭐ 群主
      case GroupRole.admin:
        return Icons.shield; // 🛡️ 管理员
      case GroupRole.visitor:
        return Icons.visibility; // 👁️ 访客
      case GroupRole.unknown:
        return Icons.help_outline; // ❓ 未知
      case GroupRole.member:
        return Icons.person;
    }
  }
}

/// 操作按钮（+ / -）
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.colors,
    this.onTap,
  });

  final IconData icon;
  final ImColorScheme colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 56,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colors.divider,
                  width: 1,
                ),
              ),
              child: Icon(
                icon,
                size: 24,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            // 空白占位，保持与头像对齐
            const SizedBox(height: 11),
          ],
        ),
      ),
    );
  }
}
