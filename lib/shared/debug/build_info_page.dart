/// 编译信息调试页面
///
/// 功能职责：
/// - 显示 Flutter 编译参数（Debug/Profile/Release）
/// - 显示包信息（版本号、Build 号等）
/// - 显示 Dart 定义参数（ENV、DIST、GIT_COMMIT）
/// - 显示分发模式状态
/// - 显示服务器环境配置
///
/// 显示条件：
/// - 仅内部测试模式可见（DIST=internal）
/// - App Store 模式下隐藏

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/config/app_review_config.dart';
import '../../core/config/environment_config.dart';
import '../../core/core.dart';

/// 是否显示编译信息入口
///
/// 条件：内部测试模式（DIST=internal）
bool get shouldShowBuildInfo => AppReviewConfig.isInternalDist;

/// 编译信息页面
class BuildInfoPage extends ConsumerWidget {
  const BuildInfoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final packageInfoAsync = ref.watch(packageInfoProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        backgroundColor: theme.surface,
        elevation: 0,
        title: Text(
          '编译信息',
          style: AppTypography.titleMedium.copyWith(color: theme.textPrimary),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.copy, size: 20, color: theme.textPrimary),
            onPressed: () => _copyAllInfo(context, packageInfoAsync),
            tooltip: '复制全部',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Flutter 编译模式
          _buildSection(
            theme: theme,
            title: 'Flutter 编译模式',
            icon: Icons.build,
            children: [
              _InfoRow('kDebugMode', kDebugMode.toString()),
              _InfoRow('kProfileMode', kProfileMode.toString()),
              _InfoRow('kReleaseMode', kReleaseMode.toString()),
              _InfoRow('编译模式', _buildModeName),
            ],
          ),
          const SizedBox(height: 16),

          // 包信息
          packageInfoAsync.when(
            data: (info) => _buildSection(
              theme: theme,
              title: '包信息',
              icon: Icons.inventory_2,
              children: [
                _InfoRow('appName', info.appName),
                _InfoRow('packageName', info.packageName),
                _InfoRow('version', info.version),
                _InfoRow('buildNumber', info.buildNumber),
                _InfoRow('buildSignature', info.buildSignature.isEmpty ? '(空)' : info.buildSignature),
                _InfoRow('installerStore', info.installerStore ?? '(未知)'),
              ],
            ),
            loading: () => _buildSection(
              theme: theme,
              title: '包信息',
              icon: Icons.inventory_2,
              children: [
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: CircularProgressIndicator(color: theme.primary),
                  ),
                ),
              ],
            ),
            error: (e, _) => _buildSection(
              theme: theme,
              title: '包信息',
              icon: Icons.inventory_2,
              children: [
                _InfoRow('错误', e.toString()),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 平台信息
          _buildSection(
            theme: theme,
            title: '平台信息',
            icon: Icons.phone_android,
            children: [
              _InfoRow('Platform', _platformName),
              _InfoRow('operatingSystem', Platform.operatingSystem),
              _InfoRow('operatingSystemVersion', Platform.operatingSystemVersion),
              _InfoRow('localHostname', Platform.localHostname),
              _InfoRow('numberOfProcessors', Platform.numberOfProcessors.toString()),
              _InfoRow('localeName', Platform.localeName),
            ],
          ),
          const SizedBox(height: 16),

          // Dart 定义参数
          _buildSection(
            theme: theme,
            title: 'Dart 定义参数',
            icon: Icons.code,
            children: [
              _InfoRow('ENV', const String.fromEnvironment('ENV', defaultValue: '(未设置)')),
              _InfoRow('DIST', const String.fromEnvironment('DIST', defaultValue: 'appstore')),
              _InfoRow('GIT_COMMIT', const String.fromEnvironment('GIT_COMMIT', defaultValue: '(未设置)')),
            ],
          ),
          const SizedBox(height: 16),

          // 分发模式状态
          _buildSection(
            theme: theme,
            title: '分发模式状态',
            icon: Icons.verified_user,
            children: [
              _InfoRow('isInternalDist', AppReviewConfig.isInternalDist.toString()),
              _InfoRow('isAppStoreDist', AppReviewConfig.isAppStoreDist.toString()),
              _InfoRow('canSwitchEnvironment', EnvironmentConfig.canSwitchEnvironment.toString()),
              _InfoRow('enableFloatingButton', AppReviewConfig.enableFloatingButton.toString()),
            ],
          ),
          const SizedBox(height: 16),

          // 服务器环境
          _buildSection(
            theme: theme,
            title: '服务器环境',
            icon: Icons.cloud,
            children: [
              _InfoRow('当前环境', EnvironmentConfig.envName),
              _InfoRow('环境标签', EnvironmentConfig.envTag),
              _InfoRow('编译时环境', EnvironmentConfig.compiledEnvironment.name),
              _InfoRow('已切换环境', EnvironmentConfig.isStoredEnvironment.toString()),
              _InfoRow('API Base URL', EnvironmentConfig.apiBaseUrl),
              _InfoRow('XMPP Domain', EnvironmentConfig.xmppDomain),
              _InfoRow('XMPP TCP Port', EnvironmentConfig.xmppTcpPort.toString()),
              _InfoRow('允许自签名证书', EnvironmentConfig.allowSelfSignedCert.toString()),
            ],
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  String get _buildModeName {
    if (kDebugMode) return 'Debug';
    if (kProfileMode) return 'Profile';
    if (kReleaseMode) return 'Release';
    return 'Unknown';
  }

  String get _platformName {
    if (kIsWeb) return 'Web';
    if (Platform.isIOS) return 'iOS';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isLinux) return 'Linux';
    return 'Unknown';
  }

  Widget _buildSection({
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

  void _copyAllInfo(BuildContext context, AsyncValue<PackageInfo> packageInfoAsync) {
    final buffer = StringBuffer();

    buffer.writeln('=== Flutter 编译模式 ===');
    buffer.writeln('kDebugMode: $kDebugMode');
    buffer.writeln('kProfileMode: $kProfileMode');
    buffer.writeln('kReleaseMode: $kReleaseMode');
    buffer.writeln('编译模式: $_buildModeName');
    buffer.writeln();

    packageInfoAsync.whenData((info) {
      buffer.writeln('=== 包信息 ===');
      buffer.writeln('appName: ${info.appName}');
      buffer.writeln('packageName: ${info.packageName}');
      buffer.writeln('version: ${info.version}');
      buffer.writeln('buildNumber: ${info.buildNumber}');
      buffer.writeln('installerStore: ${info.installerStore ?? "(未知)"}');
      buffer.writeln();
    });

    buffer.writeln('=== 平台信息 ===');
    buffer.writeln('Platform: $_platformName');
    buffer.writeln('operatingSystem: ${Platform.operatingSystem}');
    buffer.writeln('operatingSystemVersion: ${Platform.operatingSystemVersion}');
    buffer.writeln();

    buffer.writeln('=== Dart 定义参数 ===');
    buffer.writeln('ENV: ${const String.fromEnvironment('ENV', defaultValue: '(未设置)')}');
    buffer.writeln('DIST: ${const String.fromEnvironment('DIST', defaultValue: 'appstore')}');
    buffer.writeln('GIT_COMMIT: ${const String.fromEnvironment('GIT_COMMIT', defaultValue: '(未设置)')}');
    buffer.writeln();

    buffer.writeln('=== 分发模式状态 ===');
    buffer.writeln('isInternalDist: ${AppReviewConfig.isInternalDist}');
    buffer.writeln('isAppStoreDist: ${AppReviewConfig.isAppStoreDist}');
    buffer.writeln('canSwitchEnvironment: ${EnvironmentConfig.canSwitchEnvironment}');
    buffer.writeln();

    buffer.writeln('=== 服务器环境 ===');
    buffer.writeln('当前环境: ${EnvironmentConfig.envName}');
    buffer.writeln('API Base URL: ${EnvironmentConfig.apiBaseUrl}');
    buffer.writeln('XMPP Domain: ${EnvironmentConfig.xmppDomain}');

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制到剪贴板')),
    );
  }
}

/// 信息行组件
class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: AppTypography.bodySmall.copyWith(
                color: Colors.grey[600],
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: AppTypography.bodySmall.copyWith(
                color: Colors.black87,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
