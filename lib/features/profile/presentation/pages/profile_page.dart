import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_review_config.dart';
import '../../../../core/core.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../widgets/profile/profile_dialogs.dart';
import '../widgets/profile/profile_settings_section.dart';
import '../widgets/profile/profile_user_card.dart';

/// 个人中心页面
///
/// 功能：
/// - 用户信息卡片（头像、昵称、位置）
/// - 账号安全（修改密码）
/// - 更多功能（问题反馈）
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  @override
  void initState() {
    super.initState();
    // 进入页面时刷新用户信息
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authProvider.notifier).refreshUserInfo();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: theme.background,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              // 渐变背景 + 用户信息卡片
              ProfileUserCard(theme: theme, l10n: l10n),
              const SizedBox(height: 16),

              // 设置列表
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    // 账号安全
                    ProfileSettingsSection(
                      theme: theme,
                      title: l10n.accountSecurity,
                      items: [
                        ProfileSettingItem(
                          icon: Icons.lock_outline,
                          title: l10n.changePassword,
                          onTap: () => context.push('/change-password'),
                        ),
                        ProfileSettingItem(
                          icon: Icons.delete_forever_outlined,
                          title: l10n.deleteAccount,
                          iconColor: Colors.red,
                          onTap: () => ProfileDialogs.showDeleteAccountDialog(
                            context,
                            ref,
                            l10n,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 设置
                    ProfileSettingsSection(
                      theme: theme,
                      title: l10n.profileSettings,
                      items: [
                        ProfileSettingItem(
                          icon: Icons.language,
                          title: l10n.languageSettings,
                          onTap: () => ProfileDialogs.showLanguageDialog(
                            context,
                            ref,
                            l10n,
                          ),
                        ),
                        ProfileSettingItem(
                          icon: Icons.dark_mode_outlined,
                          title: l10n.themeSettings,
                          onTap: () => ProfileDialogs.showThemeDialog(
                            context,
                            ref,
                            l10n,
                          ),
                        ),
                        ProfileSettingItem(
                          icon: Icons.cleaning_services_outlined,
                          title: l10n.clearCache,
                          onTap: () => ProfileDialogs.showClearCacheDialog(
                            context,
                            ref,
                            l10n,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 更多功能
                    ProfileSettingsSection(
                      theme: theme,
                      title: l10n.more,
                      items: [
                        ProfileSettingItem(
                          icon: Icons.privacy_tip_outlined,
                          title: l10n.privacyPolicy,
                          onTap: () => context.push('/privacy-policy'),
                        ),
                        ProfileSettingItem(
                          icon: Icons.description_outlined,
                          title: l10n.userAgreement,
                          onTap: () => context.push('/user-agreement'),
                        ),
                        ProfileSettingItem(
                          icon: Icons.help_outline,
                          title: l10n.feedbackTitle,
                          onTap: () => context.push('/feedback'),
                        ),
                        ProfileSettingItem(
                          icon: Icons.info_outline,
                          title: l10n.aboutUs,
                          onTap: () => context.push('/about'),
                        ),
                      ],
                    ),

                    // 调试选项（非 Release 且非审核模式显示）
                    if (AppReviewConfig.shouldShowDebugFeatures) ...[
                      const SizedBox(height: 16),
                      ProfileSettingsSection(
                        theme: theme,
                        title: l10n.debugOptions,
                        items: [
                          ProfileSettingItem(
                            icon: Icons.delete_forever,
                            title: l10n.clearAllData,
                            iconColor: Colors.red,
                            onTap: () => ProfileDialogs.showClearAllDataDialog(
                              context,
                              ref,
                              l10n,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
