/// App Alert - 统一的确认对话框组件
///
/// 特点：
/// - 居中弹出
/// - 支持单按钮/双按钮
/// - 支持自定义标题、内容、按钮文字
/// - 支持危险操作样式
///
/// 使用方式：
/// ```dart
/// // 确认对话框
/// final confirmed = await AppAlert.confirm(
///   context,
///   title: '确认删除',
///   content: '删除后无法恢复，是否继续？',
///   confirmText: '删除',
///   isDangerous: true,
/// );
///
/// // 提示对话框
/// await AppAlert.show(
///   context,
///   title: '提示',
///   content: '操作已完成',
/// );
/// ```
import 'package:flutter/material.dart';

/// Alert 结果
enum AlertResult {
  confirm,
  cancel,
}

/// App Alert 组件
class AppAlert {
  /// 显示确认对话框（双按钮）
  static Future<bool> confirm(
    BuildContext context, {
    String? title,
    required String content,
    String confirmText = '确认',
    String cancelText = '取消',
    bool isDangerous = false,
    bool barrierDismissible = true,
  }) async {
    final result = await showDialog<AlertResult>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (context) => _AlertDialog(
        title: title,
        content: content,
        confirmText: confirmText,
        cancelText: cancelText,
        isDangerous: isDangerous,
        showCancelButton: true,
      ),
    );
    return result == AlertResult.confirm;
  }

  /// 显示提示对话框（单按钮）
  static Future<void> show(
    BuildContext context, {
    String? title,
    required String content,
    String confirmText = '知道了',
    bool barrierDismissible = true,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (context) => _AlertDialog(
        title: title,
        content: content,
        confirmText: confirmText,
        showCancelButton: false,
      ),
    );
  }

  /// 显示错误对话框
  static Future<void> error(
    BuildContext context, {
    String title = '错误',
    required String content,
    String confirmText = '知道了',
  }) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _AlertDialog(
        title: title,
        content: content,
        confirmText: confirmText,
        showCancelButton: false,
        isError: true,
      ),
    );
  }

  /// 显示成功对话框
  static Future<void> success(
    BuildContext context, {
    String title = '成功',
    required String content,
    String confirmText = '知道了',
  }) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _AlertDialog(
        title: title,
        content: content,
        confirmText: confirmText,
        showCancelButton: false,
        isSuccess: true,
      ),
    );
  }
}

/// Alert Dialog Widget
class _AlertDialog extends StatelessWidget {
  final String? title;
  final String content;
  final String confirmText;
  final String cancelText;
  final bool isDangerous;
  final bool showCancelButton;
  final bool isError;
  final bool isSuccess;

  const _AlertDialog({
    this.title,
    required this.content,
    required this.confirmText,
    this.cancelText = '取消',
    this.isDangerous = false,
    this.showCancelButton = true,
    this.isError = false,
    this.isSuccess = false,
  });

  @override
  Widget build(BuildContext context) {
    // 主题颜色（基于 Figma 设计 4823:23660）
    const primaryBlue = Color(0xFF166FFF);
    const dangerRed = Color(0xFFE53935);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    Color confirmColor = primaryBlue;
    if (isDangerous || isError) {
      confirmColor = dangerRed;
    }

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      elevation: 0,
      backgroundColor: Colors.white,
      child: Container(
        constraints: const BoxConstraints(
          maxWidth: 284,
          minWidth: 260,
        ),
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题和内容区域
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 标题
                  if (title != null) ...[
                    Text(
                      title!,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: textDark,
                        height: 1.375,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // 内容
                  Text(
                    content,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: textSecondary,
                      height: 1.57,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 按钮行
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  // 取消按钮
                  if (showCancelButton) ...[
                    Expanded(
                      child: GestureDetector(
                        onTap: () =>
                            Navigator.of(context).pop(AlertResult.cancel),
                        behavior: HitTestBehavior.opaque,
                        child: Text(
                          cancelText,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: primaryBlue,
                            height: 1.375,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                  ],

                  // 确认按钮
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          Navigator.of(context).pop(AlertResult.confirm),
                      behavior: HitTestBehavior.opaque,
                      child: Text(
                        confirmText,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: confirmColor,
                          height: 1.375,
                        ),
                        textAlign: TextAlign.center,
                      ),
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
}
