/// 环境切换调试页面
///
/// 功能职责：
/// - 显示当前环境状态（编译时/运行时）
/// - 提供三个环境选项（开发/预发/正式）
/// - 🔧 v2.8: 支持热切换，无需重启
///
/// 限制条件：
/// - 仅在 Debug/Profile 模式下可用
/// - Release 模式自动隐藏

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/environment_config.dart';
import '../../core/core.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/im_v2/core/im_config.dart';
import '../providers/shared_providers.dart' show baseDioProvider;

/// 环境切换页面
class EnvSwitchPage extends ConsumerStatefulWidget {
  const EnvSwitchPage({super.key});

  @override
  ConsumerState<EnvSwitchPage> createState() => _EnvSwitchPageState();
}

class _EnvSwitchPageState extends ConsumerState<EnvSwitchPage> {
  bool _isSwitching = false;

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        backgroundColor: theme.surface,
        elevation: 0,
        title: Text(
          '环境切换',
          style: AppTypography.titleMedium.copyWith(color: theme.textPrimary),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 当前状态卡片
          _buildCurrentStatusCard(theme),
          const SizedBox(height: 16),

          // 环境选择卡片
          _buildEnvironmentSelector(theme),
          const SizedBox(height: 16),

          // 说明卡片
          _buildInfoCard(theme),
        ],
      ),
    );
  }

  Widget _buildCurrentStatusCard(AppThemeExtension theme) {
    final current = EnvironmentConfig.current;
    final compiled = EnvironmentConfig.compiledEnvironment;
    final isStoredEnv = EnvironmentConfig.isStoredEnvironment;

    return _buildCard(
      theme: theme,
      title: '当前状态',
      icon: Icons.info_outline,
      children: [
        _buildInfoRow(theme, '当前环境', _getEnvDisplayName(current)),
        _buildInfoRow(theme, '编译时环境', _getEnvDisplayName(compiled)),
        _buildInfoRow(theme, '已切换环境', isStoredEnv ? '是' : '否'),
        _buildInfoRow(theme, 'API 地址', EnvironmentConfig.apiBaseUrl),
        _buildInfoRow(theme, 'XMPP 域名', EnvironmentConfig.xmppDomain),
      ],
    );
  }

  Widget _buildEnvironmentSelector(AppThemeExtension theme) {
    final current = EnvironmentConfig.current;

    return _buildCard(
      theme: theme,
      title: '选择环境',
      icon: Icons.swap_horiz,
      children: [
        _buildEnvOption(
          theme: theme,
          env: Environment.development,
          name: '开发环境',
          subtitle: 'DEV - 114.55.60.47:7799',
          isSelected: current == Environment.development,
        ),
        const Divider(height: 1),
        _buildEnvOption(
          theme: theme,
          env: Environment.staging,
          name: '预发环境',
          subtitle: 'STAGING - 114.55.60.47:9933',
          isSelected: current == Environment.staging,
        ),
        const Divider(height: 1),
        _buildEnvOption(
          theme: theme,
          env: Environment.production,
          name: '正式环境',
          subtitle: 'PROD - light.walkinlight.ai',
          isSelected: current == Environment.production,
        ),
      ],
    );
  }

  Widget _buildEnvOption({
    required AppThemeExtension theme,
    required Environment env,
    required String name,
    required String subtitle,
    required bool isSelected,
  }) {
    return InkWell(
      onTap: _isSwitching ? null : () => _onEnvSelected(env),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            // 选中指示器
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? theme.primary : theme.textSecondary,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? Center(
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.primary,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            // 环境信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: AppTypography.titleSmall.copyWith(
                      color: theme.textPrimary,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.bodySmall.copyWith(
                      color: theme.textSecondary,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
            // 当前标识
            if (isSelected)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '当前',
                  style: AppTypography.labelSmall.copyWith(color: theme.primary),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(AppThemeExtension theme) {
    return _buildCard(
      theme: theme,
      title: '说明',
      icon: Icons.help_outline,
      children: [
        Text(
          '• 切换环境后需要重启应用才能生效\n'
          '• 切换环境会自动登出当前账号\n'
          '• 此功能仅在 Debug/Profile 模式可用\n'
          '• Release 包只能使用正式环境',
          style: AppTypography.bodySmall.copyWith(
            color: theme.textSecondary,
            height: 1.6,
          ),
        ),
      ],
    );
  }

  Widget _buildCard({
    required AppThemeExtension theme,
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: theme.shadow.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, color: theme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: AppTypography.titleSmall.copyWith(
                    color: theme.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Content
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(AppThemeExtension theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: AppTypography.bodySmall.copyWith(
                color: theme.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.bodySmall.copyWith(
                color: theme.textPrimary,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getEnvDisplayName(Environment env) {
    switch (env) {
      case Environment.development:
        return '开发环境 (DEV)';
      case Environment.staging:
        return '预发环境 (STAGING)';
      case Environment.production:
        return '正式环境 (PROD)';
    }
  }

  String _getEnvKey(Environment env) {
    switch (env) {
      case Environment.development:
        return 'dev';
      case Environment.staging:
        return 'staging';
      case Environment.production:
        return 'production';
    }
  }

  Future<void> _onEnvSelected(Environment env) async {
    final current = EnvironmentConfig.current;
    if (env == current) return;

    // 确认切换
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('切换环境'),
        content: Text(
          '确定要切换到 ${_getEnvDisplayName(env)} 吗？\n\n'
          '切换后将自动登出当前账号。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认切换'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSwitching = true);

    try {
      // 1. 保存新环境到持久化存储
      await AppConfigStorage.saveRuntimeEnvironment(_getEnvKey(env));
      Logger.info('🔧 环境已保存: ${_getEnvKey(env)}');

      // 2. 🔥 更新内存中的环境配置（立即生效）
      EnvironmentConfig.setEnvironment(env);
      Logger.info('🔧 内存环境已更新: ${EnvironmentConfig.envTag}');

      // 3. 🔥 Invalidate 相关 Provider，强制重建
      ref.invalidate(baseDioProvider);  // Dio 会使用新的 baseUrl 重建
      ref.invalidate(imConfigProvider); // IM 配置也会重建
      Logger.info('🔧 Provider 已 invalidate');

      // 4. 登出当前用户
      await ref.read(authProvider.notifier).logout();
      Logger.info('🔧 用户已登出');

      // 5. macOS 直接退出，其他平台显示提示
      if (Platform.isMacOS) {
        Logger.info('🔧 macOS: 自动退出应用');
        exit(0);
      } else if (mounted) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('环境已切换'),
            content: Text(
              '已切换到 ${_getEnvDisplayName(env)}\n\n'
              'API: ${EnvironmentConfig.apiBaseUrl}\n'
              'XMPP: ${EnvironmentConfig.xmppDomain}',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).pop(); // 返回上一页
                },
                child: const Text('继续使用'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (Platform.isIOS) {
                    // iOS 禁止应用自己退出，只能返回
                    Navigator.of(context).pop();
                    Navigator.of(context).pop();
                  } else {
                    SystemNavigator.pop();
                  }
                },
                child: Text(Platform.isIOS ? '请手动重启应用' : '退出应用'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      Logger.error('🔧 环境切换失败', error: e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('切换失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSwitching = false);
      }
    }
  }
}
