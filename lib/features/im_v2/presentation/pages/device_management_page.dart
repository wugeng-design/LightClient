/// 设备管理页 - Phase 21
///
/// 显示所有登录设备，支持远程登出
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_localizations.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../domain/entities/device_info.dart';
import '../providers/device_management_provider.dart';
import '../theme/im_design_tokens.dart';
import '../utils/time_formatter.dart';

/// 设备管理页
class DeviceManagementPage extends ConsumerStatefulWidget {
  const DeviceManagementPage({super.key});

  @override
  ConsumerState<DeviceManagementPage> createState() =>
      _DeviceManagementPageState();
}

class _DeviceManagementPageState extends ConsumerState<DeviceManagementPage> {
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final devicesAsync = ref.watch(devicesProvider);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          l10n.deviceManagement,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: colors.textPrimary),
            onPressed: () => ref.invalidate(devicesProvider),
            tooltip: l10n.refresh,
          ),
        ],
      ),
      body: devicesAsync.when(
        data: (devices) => _buildDeviceList(context, devices, colors),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _buildErrorState(context, error, colors),
      ),
    );
  }

  /// 构建设备列表
  Widget _buildDeviceList(
    BuildContext context,
    List<DeviceInfo> devices,
    ImColorScheme colors,
  ) {
    if (devices.isEmpty) {
      return _buildEmptyState(context, colors);
    }

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(devicesProvider),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: devices.length,
        separatorBuilder: (_, index) =>
            Divider(height: 1, indent: 72, color: colors.divider),
        itemBuilder: (context, index) {
          final device = devices[index];
          return _buildDeviceTile(context, device, colors);
        },
      ),
    );
  }

  /// 构建设备项
  Widget _buildDeviceTile(
    BuildContext context,
    DeviceInfo device,
    ImColorScheme colors,
  ) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      leading: Icon(
        _getDeviceIcon(device.deviceType),
        size: 32,
        color: device.isCurrentDevice ? colors.primary : colors.textSecondary,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              device.deviceName,
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (device.isCurrentDevice) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                l10n.currentDevice,
                style: TextStyle(
                  fontSize: 10,
                  color: colors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Text(
            '${l10n.loginTime}: ${TimeFormatter.formatMessageTime(device.loginTime)}',
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12,
            ),
          ),
          if (device.lastActiveTime != null)
            Text(
              '${l10n.loginTime}: ${TimeFormatter.formatMessageTime(device.lastActiveTime!)}',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12,
              ),
            ),
        ],
      ),
      trailing: device.isCurrentDevice
          ? null
          : _isLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : IconButton(
                  icon: Icon(Icons.logout, color: colors.error),
                  onPressed: () => _showLogoutDialog(context, device, colors),
                  tooltip: l10n.logoutDevice,
                ),
      isThreeLine: device.lastActiveTime != null,
    );
  }

  /// 构建空状态
  Widget _buildEmptyState(BuildContext context, ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.devices,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.noOtherDevices,
            style: TextStyle(
              fontSize: 16,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建错误状态
  Widget _buildErrorState(
    BuildContext context,
    Object error,
    ImColorScheme colors,
  ) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.loadFailed,
            style: TextStyle(
              fontSize: 16,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error.toString(),
            style: TextStyle(
              fontSize: 14,
              color: colors.textTertiary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => ref.invalidate(devicesProvider),
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }

  /// 显示登出确认对话框
  Future<void> _showLogoutDialog(
    BuildContext context,
    DeviceInfo device,
    ImColorScheme colors,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.logoutDevice),
        content: Text(l10n.logoutDeviceConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: colors.error),
            child: Text(l10n.logoutDevice),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      setState(() => _isLoading = true);
      try {
        await ref
            .read(deviceManagementActionsProvider)
            .logoutDevice(device.resource);

        if (context.mounted) {
          AppToast.success(context, l10n.logoutDeviceSuccess);
          ref.invalidate(devicesProvider);
        }
      } catch (e) {
        if (context.mounted) {
          AppToast.error(context, '${l10n.logoutDeviceFailed}: $e');
        }
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  /// 获取设备图标
  IconData _getDeviceIcon(DeviceType type) {
    switch (type) {
      case DeviceType.iPhone:
        return Icons.phone_iphone;
      case DeviceType.android:
        return Icons.phone_android;
      case DeviceType.tablet:
        return Icons.tablet;
      case DeviceType.mac:
        return Icons.desktop_mac;
      case DeviceType.windows:
        return Icons.desktop_windows;
      case DeviceType.web:
        return Icons.web;
      case DeviceType.linux:
        return Icons.computer;
      case DeviceType.unknown:
        return Icons.devices;
    }
  }
}
