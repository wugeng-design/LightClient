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
    // 主题颜色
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
        borderRadius: BorderRadius.circular(14),
      ),
      elevation: 0,
      backgroundColor: Colors.white,
      child: Container(
        constraints: const BoxConstraints(
          maxWidth: 280,
          minWidth: 260,
        ),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题
            if (title != null) ...[
              Text(
                title!,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 8),
            ],

            // 内容
            Text(
              content,
              style: const TextStyle(
                fontSize: 14,
                color: textSecondary,
                height: 1.4,
              ),
            ),

            const SizedBox(height: 20),

            // 按钮行
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // 取消按钮
                if (showCancelButton) ...[
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pop(AlertResult.cancel),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      cancelText,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: primaryBlue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                ],

                // 确认按钮
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pop(AlertResult.confirm),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    confirmText,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: confirmColor,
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
