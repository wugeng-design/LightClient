/// 群成员列表项 Widget
///
/// Phase 优化: 从 GroupMembersPage 拆分 (2025-12-07)
/// v8 修复: 使用 cachedUserCacheProvider 获取成员头像
///
/// 职责：
/// - 渲染单个群成员的列表项
/// - 角色标签显示
/// - 在线状态指示
/// - 头像显示（从 ImUserCache 获取）
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../core/jid_helper.dart';
import '../../../domain/entities/group.dart' show GroupRole;
import '../../../domain/entities/group_member.dart';
import '../../pages/debug/group_member_debug_page.dart';
import '../../providers/group_members_provider.dart' show cachedSmartUserCacheProvider;
import '../../theme/im_design_tokens.dart';
import '../base/im_avatar.dart';
import 'group_role_tag.dart';

/// 群成员列表项
class GroupMemberTile extends ConsumerWidget {
  const GroupMemberTile({
    super.key,
    required this.member,
    required this.showManageButton,
    this.groupBareJid,
    this.onTap,
    this.onManagePressed,
    this.onLongPressAvatar,
  });

  /// 群成员信息
  final ImGroupMember member;

  /// 是否显示管理按钮
  final bool showManageButton;

  /// 群组 bareJid（用于 Debug 页面）
  final String? groupBareJid;

  /// 点击成员回调
  final VoidCallback? onTap;

  /// 点击管理按钮回调
  final VoidCallback? onManagePressed;

  /// 长按头像回调（用于进入 Debug 页面）
  final VoidCallback? onLongPressAvatar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);

    // 智能获取成员信息（支持 occupant JID → bareJid 映射）
    final smartCache = ref.watch(cachedSmartUserCacheProvider(member.memberXmppJid));
    final userCache = smartCache?.userCache;
    final avatarUrl = userCache?.avatar ?? member.avatar;
    // 优先使用 ImUserCache 中的业务昵称，fallback 到 GroupMembers 表的 nickname
    final displayNickname = (userCache?.nickname?.isNotEmpty ?? false)
        ? userCache!.nickname!
        : member.nickname;

    return ListTile(
      leading: _buildAvatar(context, colors, avatarUrl, displayNickname),
      title: _buildTitle(colors, l10n, displayNickname),
      subtitle: _buildSubtitle(colors, l10n),
      trailing: showManageButton
          ? IconButton(
              icon: Icon(Icons.more_vert, color: colors.textSecondary),
              onPressed: onManagePressed,
            )
          : null,
      onTap: member.isAnonymous ? null : onTap,
    );
  }

  /// 头像（带在线状态 + 长按进入 Debug）
  Widget _buildAvatar(
    BuildContext context,
    ImColorScheme colors,
    String? avatarUrl,
    String displayNickname,
  ) {
    return GestureDetector(
      onLongPress: () => _handleLongPress(context),
      child: Stack(
        children: [
          ImAvatar(
            bareJid: member.memberXmppJid,
            name: displayNickname.isNotEmpty ? displayNickname : member.nickname,
            avatarUrl: avatarUrl,
            size: 44,
          ),
          if (member.isOnline)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: colors.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.surface, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 处理长按事件
  void _handleLongPress(BuildContext context) {
    if (onLongPressAvatar != null) {
      onLongPressAvatar!();
      return;
    }

    // 默认行为：如果有 groupBareJid，导航到 Debug 页面
    if (groupBareJid != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GroupMemberDebugPage(
            member: member,
            groupBareJid: groupBareJid!,
          ),
        ),
      );
    }
  }

  /// 标题行（名称 + 角色标签）
  Widget _buildTitle(ImColorScheme colors, AppLocalizations l10n, String displayNickname) {
    return Row(
      children: [
        Flexible(
          child: Text(
            displayNickname.isNotEmpty
                ? displayNickname
                : _extractName(member.memberXmppJid),
            style: TextStyle(
              fontSize: 16,
              color: member.isAnonymous ? colors.textSecondary : colors.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        // 角色标签
        if (member.role != GroupRole.member) ...[
          const SizedBox(width: 8),
          GroupRoleTag(role: member.role),
        ],
        // 匿名标签
        if (member.isAnonymous) ...[
          const SizedBox(width: 8),
          _buildAnonymousTag(colors, l10n),
        ],
      ],
    );
  }

  /// 副标题
  Widget _buildSubtitle(ImColorScheme colors, AppLocalizations l10n) {
    return Text(
      member.isAnonymous ? l10n.anonymousMember : _extractName(member.memberXmppJid),
      style: TextStyle(
        fontSize: 13,
        color: colors.textTertiary,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// 匿名标签
  Widget _buildAnonymousTag(ImColorScheme colors, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.textTertiary.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        l10n.anonymous,
        style: TextStyle(
          fontSize: 10,
          color: colors.textSecondary,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  /// 从 JID 提取显示名
  String _extractName(String memberBareJid) => JidHelper.getJidLocalpart(memberBareJid) ?? memberBareJid;
}
