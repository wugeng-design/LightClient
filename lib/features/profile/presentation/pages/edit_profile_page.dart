import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_review_config.dart';
import '../../../../core/core.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/presentation/pages/auth_debug_page.dart';

/// 个人中心编辑页面
///
/// Figma: node-id=1282-10283
/// 功能：显示和编辑用户头像、邮箱等基本信息
class EditProfilePage extends ConsumerWidget {
  const EditProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        backgroundColor: theme.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
          onPressed: () => context.pop(),
        ),
        centerTitle: true,
        title: Text(
          l10n.editProfileTitle,
          style: AppTypography.titleMedium.copyWith(
            color: theme.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
        actions: [
          // Debug 工具入口（非审核非 Release 模式显示）
          if (AppReviewConfig.shouldShowDebugFeatures)
            IconButton(
              icon: Icon(Icons.build_outlined, color: theme.textPrimary),
              tooltip: 'Auth Debug',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AuthDebugPage()),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // 头像行
          _buildInfoRow(
            theme: theme,
            title: l10n.avatar,
            trailing: AvatarWidget(
              imageUrl: user?.avatar,
              name: user?.nickname ?? '',
              size: 40,
              borderRadius: 8,
            ),
            onTap: () => _showComingSoon(context, l10n),
          ),

          // 邮箱行
          _buildInfoRow(
            theme: theme,
            title: l10n.email,
            value: user?.email ?? '',
            showDivider: false,
          ),

          const Spacer(),

          // 退出登录按钮
          Container(
            color: theme.surface,
            child: InkWell(
              onTap: () => _showLogoutDialog(context, ref, l10n),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                alignment: Alignment.center,
                child: Text(
                  l10n.profileLogout,
                  style: AppTypography.bodyMedium.copyWith(
                    color: theme.error,
                  ),
                ),
              ),
            ),
          ),

          // 底部安全区域
          SizedBox(height: MediaQuery.of(context).viewPadding.bottom + 20),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required AppThemeExtension theme,
    required String title,
    String? value,
    Widget? trailing,
    VoidCallback? onTap,
    bool showDivider = true,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        border: showDivider
            ? Border(bottom: BorderSide(color: theme.border, width: 1))
            : null,
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: AppTypography.bodyMedium.copyWith(
                  color: theme.textPrimary,
                ),
              ),
              if (trailing != null) trailing,
              if (value != null)
                Text(
                  value,
                  style: AppTypography.bodyMedium.copyWith(
                    color: theme.textPrimary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showComingSoon(BuildContext context, AppLocalizations l10n) {
    AppToast.info(context, l10n.featureInDevelopment);
  }

  void _showLogoutDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.logoutTitle),
        content: Text(l10n.logoutMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              ref.read(authProvider.notifier).logout();
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
  }
}
