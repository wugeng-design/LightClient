/// 群成员角色标签 Widget
///
/// Phase 优化: 从 GroupMemberTile 和 GroupMemberActionsSheet 提取 (2025-12-07)
///
/// 职责：
/// - 渲染群成员角色标签（群主、管理员）
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../domain/entities/group.dart' show GroupRole;
import '../../theme/im_design_tokens.dart';

/// 群成员角色标签
class GroupRoleTag extends StatelessWidget {
  const GroupRoleTag({
    super.key,
    required this.role,
    this.margin,
  });

  /// 角色类型
  final GroupRole role;

  /// 外边距（可选）
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);

    // member 角色不显示标签
    if (role == GroupRole.member) {
      return const SizedBox.shrink();
    }

    final (bgColor, label) = switch (role) {
      GroupRole.owner => (colors.warning, l10n.groupOwner),
      GroupRole.admin => (colors.info, l10n.groupAdmin),
      GroupRole.visitor => (colors.textTertiary, '访客'), // TODO: i18n
      GroupRole.unknown => (colors.error.withValues(alpha: 0.7), '?'),
      GroupRole.member => (colors.textTertiary, ''), // 不会到达这里
    };

    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
