/// 环境切换调试页面
///
/// 功能职责：
/// - 显示当前服务器状态（编译时/运行时）
/// - 提供三个服务器选项（开发/预发/正式）
/// - 🔧 v2.8: 支持热切换，无需重启
///
/// 限制条件：
/// - 仅在 Debug/Profile 模式下可用
/// - Release 模式自动隐藏

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/core.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/im_v2/core/config/im_config.dart' show imConfigProvider;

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

          // XMPP 传输类型选择卡片
          _buildTransportSelector(theme),
          const SizedBox(height: 16),

          // IM 认证方式选择卡片
          _buildImAuthMethodSelector(theme),
          const SizedBox(height: 16),

          // IM 数据源模式选择卡片
          _buildDataSourceModeSelector(theme),
          const SizedBox(height: 16),

          // 数据清理卡片
          _buildClearDataCard(theme),
          const SizedBox(height: 16),

          // 说明卡片
          _buildInfoCard(theme),
        ],
      ),
    );
  }

  Widget _buildCurrentStatusCard(AppThemeExtension theme) {
    final current = AppSettings.current;
    final compiled = AppSettings.compiledServer;
    final isStoredEnv = AppSettings.isServerOverridden;

    return _buildCard(
      theme: theme,
      title: '当前状态',
      icon: Icons.info_outline,
      children: [
        _buildInfoRow(theme, '当前服务器', _getServerDisplayName(current)),
        _buildInfoRow(theme, '编译时服务器', _getServerDisplayName(compiled)),
        _buildInfoRow(theme, '已切换服务器', isStoredEnv ? '是' : '否'),
        _buildInfoRow(theme, 'API 地址', AppSettings.apiBaseUrl),
        _buildInfoRow(theme, 'XMPP 传输', AppSettings.currentTransport.displayName),
        _buildInfoRow(
          theme,
          'XMPP URL',
          AppSettings.currentTransport == XmppTransport.websocket
              ? AppSettings.xmppWebsocketUrl
              : AppSettings.xmppTcpUrl,
        ),
        _buildInfoRow(theme, 'IM 认证', AppSettings.currentImAuthMethod.displayName),
        _buildInfoRow(theme, 'IM 数据源', AppSettings.currentDataSourceMode.displayName),
      ],
    );
  }

  Widget _buildEnvironmentSelector(AppThemeExtension theme) {
    final current = AppSettings.current;

    return _buildCard(
      theme: theme,
      title: '选择服务器',
      icon: Icons.swap_horiz,
      children: [
        _buildEnvOption(
          theme: theme,
          env: ServerEnv.dev,
          name: '开发服务器',
          subtitle: 'DEV - 114.55.60.47:7799',
          isSelected: current == ServerEnv.dev,
        ),
        const Divider(height: 1),
        _buildEnvOption(
          theme: theme,
          env: ServerEnv.staging,
          name: '预发服务器',
          subtitle: 'STAGING - 114.55.60.47:9933',
          isSelected: current == ServerEnv.staging,
        ),
        const Divider(height: 1),
        _buildEnvOption(
          theme: theme,
          env: ServerEnv.prod,
          name: '正式服务器',
          subtitle: 'PROD - light.walkinlight.ai',
          isSelected: current == ServerEnv.prod,
        ),
      ],
    );
  }

  Widget _buildTransportSelector(AppThemeExtension theme) {
    final current = AppSettings.currentTransport;

    return _buildCard(
      theme: theme,
      title: 'XMPP 传输协议',
      icon: Icons.swap_vert,
      children: [
        _buildTransportOption(
          theme: theme,
          transport: XmppTransport.tcp,
          isSelected: current == XmppTransport.tcp,
        ),
        const Divider(height: 1),
        _buildTransportOption(
          theme: theme,
          transport: XmppTransport.websocket,
          isSelected: current == XmppTransport.websocket,
        ),
      ],
    );
  }

  Widget _buildTransportOption({
    required AppThemeExtension theme,
    required XmppTransport transport,
    required bool isSelected,
  }) {
    return InkWell(
      onTap: _isSwitching ? null : () => _onTransportSelected(transport),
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
                color: isSelected ? theme.primary : Colors.transparent,
                border: Border.all(
                  color: isSelected ? theme.primary : theme.border,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            // 名称和描述
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transport.displayName,
                    style: AppTypography.bodyMedium.copyWith(
                      color: theme.textPrimary,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    transport.description,
                    style: AppTypography.bodySmall.copyWith(
                      color: theme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImAuthMethodSelector(AppThemeExtension theme) {
    final current = AppSettings.currentImAuthMethod;

    return _buildCard(
      theme: theme,
      title: 'IM 认证方式',
      icon: Icons.key,
      children: [
        _buildImAuthMethodOption(
          theme: theme,
          method: ImAuthMethod.password,
          isSelected: current == ImAuthMethod.password,
        ),
        const Divider(height: 1),
        _buildImAuthMethodOption(
          theme: theme,
          method: ImAuthMethod.token,
          isSelected: current == ImAuthMethod.token,
        ),
      ],
    );
  }

  Widget _buildImAuthMethodOption({
    required AppThemeExtension theme,
    required ImAuthMethod method,
    required bool isSelected,
  }) {
    return InkWell(
      onTap: _isSwitching ? null : () => _onImAuthMethodSelected(method),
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
                color: isSelected ? theme.primary : Colors.transparent,
                border: Border.all(
                  color: isSelected ? theme.primary : theme.border,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            // 名称和描述
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    method.displayName,
                    style: AppTypography.bodyMedium.copyWith(
                      color: theme.textPrimary,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    method.description,
                    style: AppTypography.bodySmall.copyWith(
                      color: theme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataSourceModeSelector(AppThemeExtension theme) {
    final current = AppSettings.currentDataSourceMode;

    return _buildCard(
      theme: theme,
      title: 'IM 数据源模式',
      icon: Icons.storage,
      children: [
        _buildDataSourceModeOption(
          theme: theme,
          mode: DataSourceMode.xmpp,
          isSelected: current == DataSourceMode.xmpp,
        ),
        const Divider(height: 1),
        _buildDataSourceModeOption(
          theme: theme,
          mode: DataSourceMode.hybridClassId,
          isSelected: current == DataSourceMode.hybridClassId,
        ),
        const Divider(height: 1),
        _buildDataSourceModeOption(
          theme: theme,
          mode: DataSourceMode.apiIncremental,
          isSelected: current == DataSourceMode.apiIncremental,
        ),
      ],
    );
  }

  Widget _buildDataSourceModeOption({
    required AppThemeExtension theme,
    required DataSourceMode mode,
    required bool isSelected,
  }) {
    return InkWell(
      onTap: _isSwitching ? null : () => _onDataSourceModeSelected(mode),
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
                color: isSelected ? theme.primary : Colors.transparent,
                border: Border.all(
                  color: isSelected ? theme.primary : theme.border,
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            // 名称和描述
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mode.displayName,
                    style: AppTypography.bodyMedium.copyWith(
                      color: theme.textPrimary,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    mode.description,
                    style: AppTypography.bodySmall.copyWith(
                      color: theme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onDataSourceModeSelected(DataSourceMode mode) async {
    final current = AppSettings.currentDataSourceMode;
    if (mode == current) return;

    setState(() => _isSwitching = true);

    try {
      // 保存新数据源模式到持久化存储并更新内存
      await AppSettings.imDataSourceMode.save(mode);
      Logger.info('🔧 IM 数据源模式已保存: ${mode.key}');
      Logger.info('🔧 内存数据源模式已更新: ${AppSettings.currentDataSourceMode.displayName}');

      // Invalidate imConfigProvider，强制重建
      ref.invalidate(imConfigProvider);
      Logger.info('🔧 imConfigProvider 已 invalidate');

      // 显示成功提示
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已切换到 ${mode.displayName}，重新进入 IM 后生效'),
            duration: const Duration(seconds: 2),
          ),
        );
        setState(() {}); // 刷新 UI
      }
    } catch (e) {
      Logger.error('IM 数据源模式切换失败: $e');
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

  Future<void> _onImAuthMethodSelected(ImAuthMethod method) async {
    final current = AppSettings.currentImAuthMethod;
    if (method == current) return;

    setState(() => _isSwitching = true);

    try {
      // 保存新认证方式到持久化存储并更新内存
      await AppSettings.imAuthMethod.save(method);
      Logger.info('🔧 IM 认证方式已保存: ${method.key}');
      Logger.info('🔧 内存认证方式已更新: ${AppSettings.currentImAuthMethod.displayName}');

      // 显示成功提示
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已切换到 ${method.displayName}，下次 IM 登录时生效'),
            duration: const Duration(seconds: 2),
          ),
        );
        setState(() {}); // 刷新 UI
      }
    } catch (e) {
      Logger.error('IM 认证方式切换失败: $e');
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

  Future<void> _onTransportSelected(XmppTransport transport) async {
    final current = AppSettings.currentTransport;
    if (transport == current) return;

    setState(() => _isSwitching = true);

    try {
      // 1. 保存新传输类型到持久化存储并更新内存
      await AppSettings.xmppTransport.save(transport);
      Logger.info('🔧 XMPP 传输已保存: ${transport.key}');
      Logger.info('🔧 内存传输已更新: ${AppSettings.currentTransport.displayName}');

      // 3. Invalidate imConfigProvider，强制重建
      ref.invalidate(imConfigProvider);
      Logger.info('🔧 imConfigProvider 已 invalidate');

      // 4. 显示成功提示
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已切换到 ${transport.displayName}'),
            duration: const Duration(seconds: 2),
          ),
        );
        setState(() {}); // 刷新 UI
      }
    } catch (e) {
      Logger.error('传输类型切换失败: $e');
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

  Widget _buildEnvOption({
    required AppThemeExtension theme,
    required ServerEnv env,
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

  Widget _buildClearDataCard(AppThemeExtension theme) {
    return _buildCard(
      theme: theme,
      title: '数据清理',
      icon: Icons.delete_sweep,
      iconColor: Colors.red,
      children: [
        Text(
          '清理所有本地数据，包括用户数据、IM 消息、缓存和设置。',
          style: AppTypography.bodySmall.copyWith(
            color: theme.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _showClearAllDataDialog(context),
            icon: const Icon(Icons.delete_forever, size: 18),
            label: const Text('清理所有数据'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showClearAllDataDialog(BuildContext context) async {
    // 先加载存储使用情况
    StorageUsage? usage;
    try {
      final storageManager = StorageManager();
      usage = await storageManager.getTotalStorageUsage();
    } catch (e) {
      // 忽略错误
    }

    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning, color: Colors.red),
            SizedBox(width: 8),
            Text('清理所有数据'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '此操作将删除所有本地数据，包括：\n'
              '• 所有用户数据\n'
              '• IM 消息和会话\n'
              '• 缓存文件\n'
              '• 本地设置\n\n'
              '删除后需要重启应用！',
            ),
            if (usage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    _buildStorageRow('用户数据', usage.formatSize(usage.usersSize)),
                    const SizedBox(height: 4),
                    _buildStorageRow('其他存储', usage.formatSize(usage.hiveSize)),
                    const Divider(height: 12),
                    _buildStorageRow('总计', usage.formatSize(usage.totalSize), isBold: true),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('确定清理'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final storageManager = StorageManager();
      await storageManager.clearAllData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('所有数据已清理，请重启应用'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('清理失败: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildStorageRow(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }

  Widget _buildInfoCard(AppThemeExtension theme) {
    return _buildCard(
      theme: theme,
      title: '说明',
      icon: Icons.help_outline,
      children: [
        Text(
          '• 切换服务器后需要重启应用才能生效\n'
          '• 切换服务器会自动登出当前账号\n'
          '• 此功能仅在 Debug/Profile 模式可用\n'
          '• Release 包只能使用正式服务器',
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
    Color? iconColor,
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
                Icon(icon, color: iconColor ?? theme.primary, size: 20),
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

  String _getServerDisplayName(ServerEnv env) {
    switch (env) {
      case ServerEnv.dev:
        return '开发服务器 (DEV)';
      case ServerEnv.staging:
        return '预发服务器 (STAGING)';
      case ServerEnv.prod:
        return '正式服务器 (PROD)';
    }
  }

  Future<void> _onEnvSelected(ServerEnv env) async {
    final current = AppSettings.current;
    if (env == current) return;

    // 确认切换
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('切换服务器'),
        content: Text(
          '确定要切换到 ${_getServerDisplayName(env)} 吗？\n\n'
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
      // 1. 保存新服务器到持久化存储并更新内存
      await AppSettings.server.save(env);
      Logger.info('🔧 服务器已保存并更新: ${AppSettings.serverTag}');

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
            title: const Text('服务器已切换'),
            content: Text(
              '已切换到 ${_getServerDisplayName(env)}\n\n'
              'API: ${AppSettings.apiBaseUrl}\n'
              'XMPP (${AppSettings.currentTransport.displayName}): '
              '${AppSettings.currentTransport == XmppTransport.websocket ? AppSettings.xmppWebsocketUrl : AppSettings.xmppTcpUrl}',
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
      Logger.error('🔧 服务器切换失败', error: e);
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
