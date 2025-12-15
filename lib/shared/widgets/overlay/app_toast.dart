/// App Toast - 统一的轻量级提示组件
///
/// 特点：
/// - 居中悬浮显示
/// - 自动消失
/// - 支持 success/error/warning/info 四种类型
/// - 支持自定义图标和消息
///
/// 使用方式：
/// ```dart
/// AppToast.show(context, message: '操作成功', type: ToastType.success);
/// AppToast.success(context, '保存成功');
/// AppToast.error(context, '网络错误');
/// ```
import 'package:flutter/material.dart';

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
    final overlay = Overlay.of(context);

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
          backgroundColor: Color(0xFFE53935),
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
