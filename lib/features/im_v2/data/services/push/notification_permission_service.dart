/// 通知权限服务
///
/// 负责检查和请求通知权限，提供统一的权限管理接口。
///
/// 功能：
/// - 检查当前通知权限状态
/// - 请求通知权限
/// - 显示权限引导弹窗
/// - 跳转系统设置页面

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../../core/logging/logger.dart';
import 'apns_push_service.dart';

/// 通知权限状态
enum NotificationPermissionStatus {
  /// 已授权
  granted,

  /// 已拒绝
  denied,

  /// 永久拒绝（需要用户手动去设置页面开启）
  permanentlyDenied,

  /// 受限（iOS 特有，家长控制等）
  restricted,

  /// 未确定（首次请求前）
  notDetermined,
}

/// 通知权限服务
class NotificationPermissionService {
  NotificationPermissionService._();

  /// 检查通知权限状态
  ///
  /// iOS/macOS: 使用原生层检测，更准确
  /// Android: 使用 permission_handler
  static Future<NotificationPermissionStatus> checkStatus() async {
    Logger.debug('🔔 [权限检查] 开始检查通知权限, 平台: ${Platform.operatingSystem}');

    // iOS/macOS 使用原生层检测（permission_handler 在 iOS 上不准确）
    if (Platform.isIOS || Platform.isMacOS) {
      Logger.debug('🔔 [权限检查] iOS/macOS 使用原生层检测');
      final nativeStatus = await ApnsPushService.checkPermissionStatus();
      Logger.debug('🔔 [权限检查] 原生层返回: $nativeStatus');
      if (nativeStatus != null) {
        final mappedStatus = _mapNativeStatus(nativeStatus);
        Logger.debug('🔔 [权限检查] 映射后状态: $mappedStatus');
        return mappedStatus;
      }
      Logger.debug('🔔 [权限检查] 原生层调用失败，回退到 permission_handler');
    }

    final status = await Permission.notification.status;
    Logger.debug('🔔 [权限检查] permission_handler 返回: $status');
    final mappedStatus = _mapPermissionStatus(status);
    Logger.debug('🔔 [权限检查] 最终状态: $mappedStatus');
    return mappedStatus;
  }

  /// 映射原生层权限状态
  static NotificationPermissionStatus _mapNativeStatus(String status) {
    switch (status) {
      case 'granted':
        return NotificationPermissionStatus.granted;
      case 'denied':
        return NotificationPermissionStatus.permanentlyDenied;
      case 'notDetermined':
        return NotificationPermissionStatus.notDetermined;
      default:
        return NotificationPermissionStatus.denied;
    }
  }

  /// 请求通知权限
  ///
  /// 返回请求后的权限状态
  /// 注意：macOS 不支持 permission_handler，权限由原生层处理
  static Future<NotificationPermissionStatus> requestPermission() async {
    // macOS 不支持 permission_handler，默认返回已授权
    // 实际权限请求由原生层 APNs 初始化时处理
    if (Platform.isMacOS) {
      return NotificationPermissionStatus.granted;
    }

    final status = await Permission.notification.request();
    return _mapPermissionStatus(status);
  }

  /// 是否已授权通知权限
  static Future<bool> isGranted() async {
    // macOS 由原生层处理，这里默认返回 true
    if (Platform.isMacOS) {
      return true;
    }

    final status = await checkStatus();
    return status == NotificationPermissionStatus.granted;
  }

  /// 是否需要显示权限引导（永久拒绝或受限）
  static Future<bool> shouldShowPermissionGuide() async {
    // macOS 由原生层处理
    if (Platform.isMacOS) {
      return false;
    }

    final status = await checkStatus();
    return status == NotificationPermissionStatus.permanentlyDenied ||
        status == NotificationPermissionStatus.restricted;
  }

  /// 跳转到系统设置页面
  static Future<bool> openSettings() async {
    return await openAppSettings();
  }

  /// 映射权限状态
  static NotificationPermissionStatus _mapPermissionStatus(
    PermissionStatus status,
  ) {
    switch (status) {
      case PermissionStatus.granted:
      case PermissionStatus.limited: // iOS 14+ 有限访问也视为授权
        return NotificationPermissionStatus.granted;
      case PermissionStatus.denied:
        return NotificationPermissionStatus.denied;
      case PermissionStatus.permanentlyDenied:
        return NotificationPermissionStatus.permanentlyDenied;
      case PermissionStatus.restricted:
        return NotificationPermissionStatus.restricted;
      case PermissionStatus.provisional:
        // iOS 临时授权也视为授权
        return NotificationPermissionStatus.granted;
    }
  }

  /// 显示权限请求弹窗
  ///
  /// 首次请求权限时显示引导弹窗，让用户了解为什么需要通知权限。
  /// 返回用户是否同意请求权限。
  static Future<bool> showPermissionRequestDialog(BuildContext context) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _NotificationPermissionDialog(
        title: isZh ? '开启通知' : 'Enable Notifications',
        content: isZh
            ? '为了及时接收课程通知、作业提醒和消息推送，请允许 Light 发送通知。'
            : 'To receive course updates, homework reminders, and messages in time, please allow Light to send notifications.',
        confirmText: isZh ? '去开启' : 'Enable',
        cancelText: isZh ? '稍后再说' : 'Later',
      ),
    );

    return result ?? false;
  }

  /// 显示权限引导弹窗（已被永久拒绝时）
  ///
  /// 引导用户前往系统设置页面手动开启权限。
  /// 返回用户是否同意前往设置。
  static Future<bool> showPermissionGuideDialog(BuildContext context) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) => _NotificationPermissionDialog(
        title: isZh ? '通知权限已关闭' : 'Notifications Disabled',
        content: isZh
            ? '您之前拒绝了通知权限，将无法收到课程通知和消息提醒。\n\n请前往设置 > Light > 通知，手动开启通知权限。'
            : 'You previously denied notification permission. You won\'t receive course updates or message alerts.\n\nPlease go to Settings > Light > Notifications to enable notifications.',
        confirmText: isZh ? '前往设置' : 'Go to Settings',
        cancelText: isZh ? '暂不开启' : 'Not Now',
        showIcon: true,
      ),
    );

    if (result == true) {
      await openAppSettings();
    }

    return result ?? false;
  }

  /// 请求权限的完整流程
  ///
  /// 1. 检查当前权限状态
  /// 2. 如果已授权，直接返回 true
  /// 3. 如果未确定或已拒绝，显示引导弹窗后请求权限
  /// 4. 如果永久拒绝，显示引导弹窗引导用户去设置
  ///
  /// [context] BuildContext 用于显示弹窗
  /// [showGuideIfDenied] 如果已被永久拒绝，是否显示引导弹窗
  ///
  /// 返回最终权限是否已授权
  /// 注意：macOS 权限由原生层处理，这里直接返回 true
  static Future<bool> requestPermissionWithGuide(
    BuildContext context, {
    bool showGuideIfDenied = true,
  }) async {
    // macOS 权限由原生层 APNs 初始化时处理
    if (Platform.isMacOS) {
      return true;
    }

    // 1. 检查当前状态
    final currentStatus = await checkStatus();

    // 2. 已授权直接返回
    if (currentStatus == NotificationPermissionStatus.granted) {
      return true;
    }

    // 3. 永久拒绝 - 显示引导弹窗
    if (currentStatus == NotificationPermissionStatus.permanentlyDenied ||
        currentStatus == NotificationPermissionStatus.restricted) {
      if (showGuideIfDenied) {
        // ignore: use_build_context_synchronously
        await showPermissionGuideDialog(context);
      }
      return false;
    }

    // 4. 未确定或已拒绝 - 显示引导弹窗后请求权限
    // ignore: use_build_context_synchronously
    final shouldRequest = await showPermissionRequestDialog(context);
    if (!shouldRequest) {
      return false;
    }

    // 5. 请求权限
    final newStatus = await requestPermission();
    return newStatus == NotificationPermissionStatus.granted;
  }

  /// 静默检查并请求权限（不显示自定义弹窗）
  ///
  /// 适用于应用启动时的静默检查
  /// 注意：macOS 权限由原生层处理，这里直接返回 true
  static Future<bool> silentRequestPermission() async {
    // macOS 权限由原生层 APNs 初始化时处理
    if (Platform.isMacOS) {
      return true;
    }

    final currentStatus = await checkStatus();

    if (currentStatus == NotificationPermissionStatus.granted) {
      return true;
    }

    // 如果是首次或已拒绝（非永久），尝试请求
    if (currentStatus == NotificationPermissionStatus.notDetermined ||
        currentStatus == NotificationPermissionStatus.denied) {
      // Android 13+ 和 iOS 需要显式请求
      if (Platform.isAndroid || Platform.isIOS) {
        final newStatus = await requestPermission();
        return newStatus == NotificationPermissionStatus.granted;
      }
    }

    return false;
  }

  /// 显示 macOS 专用的权限引导弹窗
  ///
  /// macOS 的设置路径与 iOS 不同，需要单独处理
  static Future<bool> showMacOSPermissionGuideDialog(BuildContext context) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) => _NotificationPermissionDialog(
        title: isZh ? '通知权限已关闭' : 'Notifications Disabled',
        content: isZh
            ? '您之前拒绝了通知权限，将无法收到课程通知和消息提醒。\n\n请前往 系统偏好设置 > 通知与专注 > 找到本应用 > 开启"允许通知"。'
            : 'You previously denied notification permission. You won\'t receive course updates or message alerts.\n\nPlease go to System Preferences > Notifications & Focus > Find this app > Enable "Allow Notifications".',
        confirmText: isZh ? '前往设置' : 'Go to Settings',
        cancelText: isZh ? '暂不开启' : 'Not Now',
        showIcon: true,
      ),
    );

    if (result == true) {
      await openAppSettings();
    }

    return result ?? false;
  }
}

/// 通知权限弹窗组件
class _NotificationPermissionDialog extends StatelessWidget {
  final String title;
  final String content;
  final String confirmText;
  final String cancelText;
  final bool showIcon;

  const _NotificationPermissionDialog({
    required this.title,
    required this.content,
    required this.confirmText,
    required this.cancelText,
    this.showIcon = false,
  });

  @override
  Widget build(BuildContext context) {
    // 主题颜色
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);
    const warningOrange = Color(0xFFF5A623);

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      elevation: 8,
      child: Container(
        constraints: const BoxConstraints(
          maxWidth: 320,
          minWidth: 280,
        ),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 图标（可选）
            if (showIcon) ...[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: warningOrange.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_off_outlined,
                  color: warningOrange,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
            ],

            // 标题
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: textDark,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),

            // 内容
            Text(
              content,
              style: const TextStyle(
                fontSize: 14,
                color: textSecondary,
                height: 1.6,
              ),
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 24),

            // 按钮
            Row(
              children: [
                // 取消按钮
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                    child: Text(
                      cancelText,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // 确认按钮
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      confirmText,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
