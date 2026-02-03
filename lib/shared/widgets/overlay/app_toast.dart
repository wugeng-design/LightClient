/// App Toast - 统一的轻量级提示组件
///
/// 特点：
/// - 居中悬浮显示
/// - 自动消失
/// - 支持 success/error/warning/info 四种类型
/// - 支持自定义图标和消息
/// - 支持全局显示（不依赖局部 context，适用于第三方库回调）
///
/// 使用方式：
/// ```dart
/// // 常规使用（有 context 时）
/// AppToast.show(context, message: '操作成功', type: ToastType.success);
/// AppToast.success(context, '保存成功');
/// AppToast.error(context, '网络错误');
///
/// // 全局使用（第三方库回调后，context 可能失效）
/// AppToast.globalError('文件选择失败');
/// AppToast.globalSuccess('上传成功');
/// ```
import 'package:flutter/material.dart';

import '../../../app/router/app_router.dart';

/// Toast 类型
enum ToastType {
  success,
  error,
  warning,
  info,
}

/// Toast 配置
class _ToastConfig {
  final Color backgroundColor;
  final Color iconColor;
  final IconData icon;

  const _ToastConfig({
    required this.backgroundColor,
    required this.iconColor,
    required this.icon,
  });
}

/// App Toast 组件
class AppToast {
  static OverlayEntry? _currentEntry;
  static bool _isShowing = false;

  /// 显示 Toast
  static void show(
    BuildContext context, {
    required String message,
    ToastType type = ToastType.info,
    Duration duration = const Duration(seconds: 2),
    IconData? customIcon,
  }) {
    // 如果已有 Toast，先移除
    _dismiss();

    final config = _getConfig(type);
    // 使用根 Navigator 的 Overlay，确保 Toast 覆盖整个屏幕并居中显示
    final overlay = Navigator.of(context, rootNavigator: true).overlay;
    if (overlay == null) {
      debugPrint('⚠️ AppToast.show: Overlay not available');
      return;
    }

    _currentEntry = OverlayEntry(
      builder: (context) => _ToastWidget(
        message: message,
        config: config,
        customIcon: customIcon,
        onDismiss: _dismiss,
      ),
    );

    _isShowing = true;
    overlay.insert(_currentEntry!);

    // 自动消失
    Future.delayed(duration, _dismiss);
  }

  /// 显示成功 Toast
  static void success(BuildContext context, String message) {
    show(context, message: message, type: ToastType.success);
  }

  /// 显示错误 Toast
  static void error(BuildContext context, String message) {
    show(context, message: message, type: ToastType.error);
  }

  /// 显示警告 Toast
  static void warning(BuildContext context, String message) {
    show(context, message: message, type: ToastType.warning);
  }

  /// 显示信息 Toast
  static void info(BuildContext context, String message) {
    show(context, message: message, type: ToastType.info);
  }

  // ============================================================================
  // 全局方法（不依赖局部 context，使用 ScaffoldMessengerKey）
  // 适用于第三方库（image_picker、file_picker）回调后显示提示
  // ============================================================================

  /// 全局显示 Toast（使用 SnackBar）
  ///
  /// 不依赖局部 context，通过全局 ScaffoldMessengerKey 显示
  /// 适用于第三方库回调后 context 可能失效的场景
  static void showGlobal({
    required String message,
    ToastType type = ToastType.info,
    Duration duration = const Duration(seconds: 2),
  }) {
    final messenger = AppRouter.scaffoldMessengerKey.currentState;
    if (messenger == null) {
      debugPrint('⚠️ AppToast.showGlobal: ScaffoldMessenger not available');
      return;
    }

    final config = _getConfig(type);

    // 先清除之前的 SnackBar
    messenger.clearSnackBars();

    messenger.showSnackBar(
      SnackBar(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(config.icon, color: config.iconColor, size: 20),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: config.backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        duration: duration,
      ),
    );
  }

  /// 全局显示成功 Toast
  static void globalSuccess(String message) {
    showGlobal(message: message, type: ToastType.success);
  }

  /// 全局显示错误 Toast
  static void globalError(String message) {
    showGlobal(message: message, type: ToastType.error);
  }

  /// 全局显示警告 Toast
  static void globalWarning(String message) {
    showGlobal(message: message, type: ToastType.warning);
  }

  /// 全局显示信息 Toast
  static void globalInfo(String message) {
    showGlobal(message: message, type: ToastType.info);
  }

  /// 全局显示校验错误 Toast（灰色背景，居中，无图标）
  ///
  /// 用于文件大小超限等校验失败场景
  static void globalValidationError(String message) {
    final messenger = AppRouter.scaffoldMessengerKey.currentState;
    if (messenger == null) {
      debugPrint('⚠️ AppToast.globalValidationError: ScaffoldMessenger not available');
      return;
    }

    // 先清除之前的 SnackBar
    messenger.clearSnackBars();

    messenger.showSnackBar(
      SnackBar(
        content: Center(
          child: Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        backgroundColor: const Color(0xFF666666), // 灰色背景
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// 手动关闭 Toast
  static void _dismiss() {
    if (_isShowing && _currentEntry != null) {
      _currentEntry?.remove();
      _currentEntry = null;
      _isShowing = false;
    }
  }

  static _ToastConfig _getConfig(ToastType type) {
    switch (type) {
      case ToastType.success:
        return const _ToastConfig(
          backgroundColor: Color(0xFF4CAF50),
          iconColor: Colors.white,
          icon: Icons.check_circle_outline,
        );
      case ToastType.error:
        return const _ToastConfig(
          backgroundColor: Color(0xFF616161),  // 灰色
          iconColor: Colors.white,
          icon: Icons.error_outline,
        );
      case ToastType.warning:
        return const _ToastConfig(
          backgroundColor: Color(0xFFFF9800),
          iconColor: Colors.white,
          icon: Icons.warning_amber_outlined,
        );
      case ToastType.info:
        return const _ToastConfig(
          backgroundColor: Color(0xFF2196F3),
          iconColor: Colors.white,
          icon: Icons.info_outline,
        );
    }
  }
}

/// Toast Widget
class _ToastWidget extends StatefulWidget {
  final String message;
  final _ToastConfig config;
  final IconData? customIcon;
  final VoidCallback onDismiss;

  const _ToastWidget({
    required this.message,
    required this.config,
    required this.onDismiss,
    this.customIcon,
  });

  @override
  State<_ToastWidget> createState() => _ToastWidgetState();
}

class _ToastWidgetState extends State<_ToastWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: ScaleTransition(
              scale: _scaleAnimation,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  constraints: const BoxConstraints(
                    maxWidth: 280,
                    minWidth: 120,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: widget.config.backgroundColor,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        widget.customIcon ?? widget.config.icon,
                        color: widget.config.iconColor,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          widget.message,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
