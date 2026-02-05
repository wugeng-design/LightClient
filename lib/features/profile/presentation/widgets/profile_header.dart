import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';

/// 个人中心头部组件
///
/// 显示：
/// - 用户头像
/// - 昵称
/// - 邮箱
/// - 角色标签
class ProfileHeader extends ConsumerWidget {
  const ProfileHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        children: [
          // 头像
          AvatarWidget(
            imageUrl: user?.avatar,
            name: user?.nickname ?? '',
            size: 80,
          ),
          const SizedBox(height: 16),

          // 昵称
          Text(
            user?.nickname ?? l10n.notLoggedIn,
            style: AppTypography.titleLarge.copyWith(
              color: theme.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),

          // 邮箱
          if (user?.email != null && user!.email.isNotEmpty)
            Text(
              user.email,
              style: AppTypography.bodyMedium.copyWith(
                color: theme.textSecondary,
              ),
            ),
          const SizedBox(height: 12),

          // 角色标签
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: theme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              RoleUtils.getRoleDisplayName(user),
              style: AppTypography.labelSmall.copyWith(
                color: theme.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
