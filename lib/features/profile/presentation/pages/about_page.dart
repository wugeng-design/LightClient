import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/widgets/debug/debug_trigger_area.dart';
import '../widgets/about/about_contact_section.dart';
import '../widgets/about/about_feature_list.dart';

/// 关于我们页面
///
/// 功能：
/// - 应用信息（名称、Logo、简介）
/// - 版本信息
/// - 隐藏 Debug 入口（点击版本号5次）
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(l10n.aboutUs),
        backgroundColor: theme.surface,
        elevation: 0,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 主要内容区域
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const SizedBox(height: 32),

                    // Logo
                    _buildLogo(theme),
                    const SizedBox(height: 24),

                    // 应用名称
                    Text(
                      AppConfig.appName,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: theme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // 应用简介
                    Text(
                      AppConfig.appSlogan,
                      style: TextStyle(
                        fontSize: 16,
                        color: theme.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),

                    // 文案占位提示
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.warning.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.warning.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        '真实文案待提供', // TODO: 替换为正式文案
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.warning,
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // 功能介绍
                    AboutFeatureList(theme: theme),
                    const SizedBox(height: 32),

                    // 联系方式
                    AboutContactSection(theme: theme),
                  ],
                ),
              ),
            ),

            // 底部版本信息（隐藏 Debug 触发区）
            _buildVersionFooter(theme, l10n),
          ],
        ),
      ),
    );
  }

  /// Logo
  Widget _buildLogo(AppThemeExtension theme) {
    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        color: theme.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Icon(
        Icons.school_rounded,
        size: 60,
        color: theme.primary,
      ),
    );
  }

  /// 版本信息底部（隐藏 Debug 触发区）
  Widget _buildVersionFooter(AppThemeExtension theme, AppLocalizations l10n) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border(
          top: BorderSide(color: theme.border),
        ),
      ),
      child: Column(
        children: [
          // 🔥 版本号 - 包裹在 DebugTriggerArea 中
          DebugTriggerArea(
            child: Column(
              children: [
                Text(
                  'Version ${l10n.appVersion}',
                  style: TextStyle(
                    fontSize: 14,
                    color: theme.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Build 1',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 版权信息
          Text(
            AppConfig.copyright,
            style: TextStyle(
              fontSize: 12,
              color: theme.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}
