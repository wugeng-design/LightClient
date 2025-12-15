/// 错误显示工具类
///
/// 功能职责：
/// - 提供统一的错误显示接口
/// - 支持不同类型的错误反馈
/// - 保持UI层的简洁性
/// - 避免重复的错误显示逻辑
///
/// 注意：此类已废弃，推荐直接使用 AppToast
/// ```dart
/// import 'package:arise_edx/shared/widgets/overlay/overlay.dart';
/// AppToast.error(context, message);
/// AppToast.success(context, message);
/// AppToast.warning(context, message);
/// AppToast.info(context, message);
/// ```

import 'package:flutter/material.dart';
import 'overlay/overlay.dart';

/// 错误显示工具类
@Deprecated('使用 AppToast 代替。例如: AppToast.error(context, message)')
class ErrorDisplayUtils {
  /// 显示错误SnackBar
  static void showErrorSnackBar(
    BuildContext context, {
    required String message,
    Color backgroundColor = Colors.red,
    IconData icon = Icons.error,
    Duration duration = const Duration(seconds: 3),
  }) {
    AppToast.error(context, message);
  }

  /// 显示成功SnackBar
  static void showSuccessSnackBar(
    BuildContext context, {
    required String message,
    Color backgroundColor = Colors.green,
    IconData icon = Icons.check_circle,
    Duration duration = const Duration(seconds: 3),
  }) {
    AppToast.success(context, message);
  }

  /// 显示警告SnackBar
  static void showWarningSnackBar(
    BuildContext context, {
    required String message,
    Color backgroundColor = Colors.orange,
    IconData icon = Icons.warning,
    Duration duration = const Duration(seconds: 3),
  }) {
    AppToast.warning(context, message);
  }

  /// 显示信息SnackBar
  static void showInfoSnackBar(
    BuildContext context, {
    required String message,
    Color backgroundColor = Colors.blue,
    IconData icon = Icons.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    AppToast.info(context, message);
  }

  /// 显示网络错误
  static void showNetworkError(BuildContext context, String message) {
    AppToast.error(context, message);
  }

  /// 显示服务器错误
  static void showServerError(BuildContext context, String message) {
    AppToast.error(context, message);
  }

  /// 显示权限错误
  static void showPermissionError(BuildContext context, String message) {
    AppToast.warning(context, message);
  }

  /// 显示频率限制错误
  static void showRateLimitError(BuildContext context, String message) {
    AppToast.info(context, message);
  }
}

