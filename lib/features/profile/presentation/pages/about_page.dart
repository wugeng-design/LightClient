import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/app_constants.dart';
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
                      AppBrand.name,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: theme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // 应用简介
                    Text(
                      AppBrand.slogan,
                      style: TextStyle(
                        fontSize: 16,
                        color: theme.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),

                    // 应用描述
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: theme.border),
                      ),
                      child: Text(
                        AppBrand.description,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.6,
                          color: theme.textPrimary,
                        ),
                        textAlign: TextAlign.justify,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // 核心优势
                    _buildCoreAdvantages(context, theme),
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
            _buildVersionFooter(ref, theme, l10n),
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

  /// 核心优势列表
  Widget _buildCoreAdvantages(BuildContext context, AppThemeExtension theme) {
    final l10n = AppLocalizations.of(context);
    final advantages = [
      l10n.coreAdvantage1,
      l10n.coreAdvantage2,
      l10n.coreAdvantage3,
      l10n.coreAdvantage4,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            l10n.coreAdvantages,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: theme.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...advantages.asMap().entries.map((entry) {
          final index = entry.key;
          final text = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    color: theme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.6,
                      color: theme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  /// 版本信息底部（隐藏 Debug 触发区）
  Widget _buildVersionFooter(WidgetRef ref, AppThemeExtension theme, AppLocalizations l10n) {
    // 获取构建信息（统一从 dart-define 读取，由 arise 脚本注入）
    const buildNumber = String.fromEnvironment('BUILD_NUMBER', defaultValue: '0');
    const gitCommit = String.fromEnvironment('GIT_COMMIT', defaultValue: '');
    const gitBranch = String.fromEnvironment('GIT_BRANCH', defaultValue: '');

    // 根据 Build 号位数判断环境（3位=Production, 4位=Staging, 5位=Dev）
    final isProduction = buildNumber.length == 3;
    final isStaging = buildNumber.length == 4;
    final isDev = buildNumber.length == 5;

    // 版本号文本：Release 模式显示 commit，其他模式不显示
    final versionText = isProduction && gitCommit.isNotEmpty
        ? 'Version ${l10n.appVersion} ($buildNumber-$gitCommit)'
        : 'Version ${l10n.appVersion} ($buildNumber)';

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
                // 版本号（Release 模式包含 commit）
                Text(
                  versionText,
                  style: TextStyle(
                    fontSize: 14,
                    color: theme.textSecondary,
                  ),
                ),

                // 非 Release 模式显示额外信息
                if (!isProduction) ...[
                  const SizedBox(height: 8),

                  // 环境信息
                  Text(
                    isStaging ? 'Staging' : (isDev ? 'Dev' : ''),
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.textTertiary,
                    ),
                  ),

                  // Git 信息
                  if (gitCommit.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      gitCommit,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textTertiary,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],

                  if (gitBranch.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      gitBranch,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textTertiary,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 版权信息
          Text(
            AppBrand.copyright,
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
