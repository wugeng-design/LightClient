import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/config/app_config.dart';
import '../../../core/logging/talker_logger_adapter.dart';
import '../overlay/overlay.dart';

/// 日志导出底部弹窗
///
/// 功能职责:
/// - 显示设备基本信息
/// - 提供日志导出按钮
/// - 导出后使用系统分享
///
/// 使用场景:
/// - Release 模式下的用户日志导出
/// - 客服要求用户提供日志时使用
class LogExportBottomSheet extends StatefulWidget {
  const LogExportBottomSheet({super.key});

  @override
  State<LogExportBottomSheet> createState() => _LogExportBottomSheetState();

  /// 显示底部弹窗
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => const LogExportBottomSheet(),
    );
  }
}

class _LogExportBottomSheetState extends State<LogExportBottomSheet> {
  bool _isExporting = false;
  String? _deviceInfo;
  String? _appVersion;

  @override
  void initState() {
    super.initState();
    _loadDeviceInfo();
  }

  /// 加载设备信息
  Future<void> _loadDeviceInfo() async {
    try {
      final deviceInfo = DeviceInfoPlugin();
      final packageInfo = await PackageInfo.fromPlatform();

      String deviceInfoText;
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        deviceInfoText = '${androidInfo.brand} ${androidInfo.model} (Android ${androidInfo.version.release})';
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        deviceInfoText = '${iosInfo.name} (iOS ${iosInfo.systemVersion})';
      } else {
        deviceInfoText = 'Unknown Device';
      }

      setState(() {
        _deviceInfo = deviceInfoText;
        _appVersion = '${packageInfo.version} (${packageInfo.buildNumber})';
      });
    } catch (e) {
      if (kDebugMode) {
        print('Failed to load device info: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 标题
            Row(
              children: [
                Icon(
                  Icons.description_outlined,
                  color: theme.primaryColor,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Text(
                  '导出日志',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: theme.textTheme.bodyLarge?.color,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // 设备信息
            _buildInfoCard(
              theme,
              icon: Icons.phone_android,
              label: '设备信息',
              value: _deviceInfo ?? '加载中...',
            ),
            const SizedBox(height: 12),

            _buildInfoCard(
              theme,
              icon: Icons.info_outline,
              label: '应用版本',
              value: _appVersion ?? '加载中...',
            ),
            const SizedBox(height: 24),

            // 说明文字
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.primaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    size: 20,
                    color: theme.primaryColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '导出日志可以帮助技术支持快速诊断问题',
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.textTheme.bodyMedium?.color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 导出按钮
            FilledButton.icon(
              onPressed: _isExporting ? null : _exportLogs,
              icon: _isExporting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.share),
              label: Text(_isExporting ? '导出中...' : '导出日志'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// 信息卡片
  Widget _buildInfoCard(
    ThemeData theme, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.textTheme.bodyMedium?.color),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: theme.textTheme.bodyLarge?.color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 导出日志
  Future<void> _exportLogs() async {
    setState(() {
      _isExporting = true;
    });

    try {
      // 导出日志文件
      final zipPath = await TalkerLoggerAdapter.exportLogs();

      if (zipPath == null) {
        if (mounted) {
          _showErrorSnackBar('日志导出失败，请稍后重试');
        }
        return;
      }

      // 分享日志文件
      // ignore: deprecated_member_use
      final result = await Share.shareXFiles(
        [XFile(zipPath)],
        subject: '${AppConfig.appName} 日志文件',
        text: '设备: $_deviceInfo\n版本: $_appVersion',
      );

      if (mounted) {
        if (result.status == ShareResultStatus.success) {
          Navigator.pop(context);
          _showSuccessSnackBar('日志已导出');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Export logs failed: $e');
      }
      if (mounted) {
        _showErrorSnackBar('导出失败: ${e.toString()}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
        });
      }
    }
  }

  /// 显示成功提示
  void _showSuccessSnackBar(String message) {
    AppToast.success(context, message);
  }

  /// 显示错误提示
  void _showErrorSnackBar(String message) {
    AppToast.error(context, message);
  }
}
