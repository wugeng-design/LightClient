import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/core.dart';
import '../widgets/profile/profile_dialogs.dart';
import '../widgets/profile/profile_settings_section.dart';

/// 更多页面
///
/// 功能：
/// - 隐私政策
/// - 用户协议
/// - 关于我们
/// - 注销账号
class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(l10n.more),
        backgroundColor: theme.surface,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // 信息
              ProfileSettingsSection(
                theme: theme,
                title: l10n.information,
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
                    icon: Icons.info_outline,
                    title: l10n.aboutUs,
                    onTap: () => context.push('/about'),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 账号
              ProfileSettingsSection(
                theme: theme,
                title: l10n.account,
                items: [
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
            ],
          ),
        ),
      ),
    );
  }
}
