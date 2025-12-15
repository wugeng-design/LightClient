/// App ActionSheet - 统一的底部操作菜单组件
///
/// 特点：
/// - 底部弹出
/// - 支持多个操作选项
/// - 支持危险操作样式
/// - 支持取消按钮
/// - iOS 风格设计
///
/// 使用方式：
/// ```dart
/// final result = await AppActionSheet.show(
///   context,
///   title: '选择操作',
///   actions: [
///     ActionSheetItem(
///       label: '拍照',
///       icon: Icons.camera_alt,
///       onTap: () => print('拍照'),
///     ),
///     ActionSheetItem(
///       label: '从相册选择',
///       icon: Icons.photo_library,
///       onTap: () => print('相册'),
///     ),
///     ActionSheetItem(
///       label: '删除',
///       icon: Icons.delete,
///       isDangerous: true,
///       onTap: () => print('删除'),
///     ),
///   ],
/// );
/// ```
import 'package:flutter/material.dart';

/// ActionSheet 选项
class ActionSheetItem {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool isDangerous;
  final bool isDisabled;

  const ActionSheetItem({
    required this.label,
    this.icon,
    this.onTap,
    this.isDangerous = false,
    this.isDisabled = false,
  });
}

/// App ActionSheet 组件
class AppActionSheet {
  /// 显示 ActionSheet
  static Future<int?> show(
    BuildContext context, {
    String? title,
    String? message,
    required List<ActionSheetItem> actions,
    String cancelText = '取消',
    bool showCancelButton = true,
  }) async {
    return showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _ActionSheetWidget(
        title: title,
        message: message,
        actions: actions,
        cancelText: cancelText,
        showCancelButton: showCancelButton,
      ),
    );
  }

  /// 显示简单的选择菜单（只有文字列表）
  static Future<int?> showSimple(
    BuildContext context, {
    String? title,
    required List<String> options,
    int? selectedIndex,
    String cancelText = '取消',
  }) async {
    final actions = options
        .asMap()
        .entries
        .map((e) => ActionSheetItem(
              label: e.value,
              icon: selectedIndex == e.key ? Icons.check : null,
            ))
        .toList();

    return show(
      context,
      title: title,
      actions: actions,
      cancelText: cancelText,
    );
  }
}

/// ActionSheet Widget
class _ActionSheetWidget extends StatelessWidget {
  final String? title;
  final String? message;
  final List<ActionSheetItem> actions;
  final String cancelText;
  final bool showCancelButton;

  const _ActionSheetWidget({
    this.title,
    this.message,
    required this.actions,
    required this.cancelText,
    required this.showCancelButton,
  });

  @override
  Widget build(BuildContext context) {
    const primaryBlue = Color(0xFF166FFF);
    const dangerRed = Color(0xFFE53935);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);
    const textDisabled = Color(0xFFBBBBBB);
    const dividerColor = Color(0xFFEEEEEE);

    // 获取底部安全区域高度，确保不被导航栏遮挡
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, 10 + bottomPadding),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 主体容器
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 标题和描述
                  if (title != null || message != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Column(
                        children: [
                          if (title != null)
                            Text(
                              title!,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          if (title != null && message != null)
                            const SizedBox(height: 4),
                          if (message != null)
                            Text(
                              message!,
                              style: const TextStyle(
                                fontSize: 13,
                                color: textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                        ],
                      ),
                    ),

                  // 分割线
                  if (title != null || message != null)
                    const Divider(height: 1, color: dividerColor),

                  // 操作列表
                  ...actions.asMap().entries.map((entry) {
                    final index = entry.key;
                    final action = entry.value;
                    final isLast = index == actions.length - 1;

                    Color textColor = primaryBlue;
                    if (action.isDisabled) {
                      textColor = textDisabled;
                    } else if (action.isDangerous) {
                      textColor = dangerRed;
                    }

                    return Column(
                      children: [
                        InkWell(
                          onTap: action.isDisabled
                              ? null
                              : () {
                                  Navigator.of(context).pop(index);
                                  action.onTap?.call();
                                },
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (action.icon != null) ...[
                                  Icon(
                                    action.icon,
                                    size: 20,
                                    color: textColor,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Text(
                                  action.label,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w400,
                                    color: textColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!isLast)
                          const Divider(height: 1, color: dividerColor),
                      ],
                    );
                  }),
                ],
              ),
            ),

            // 取消按钮
            if (showCancelButton) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(null),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      cancelText,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: textDark,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
    );
  }
}
