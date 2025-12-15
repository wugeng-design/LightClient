/// 统一覆盖层组件（Toast / Alert / ActionSheet）
///
/// 包含三个组件：
/// - AppToast: 轻量级提示（居中悬浮，自动消失）
/// - AppAlert: 确认对话框（居中弹出，需用户操作）
/// - AppActionSheet: 底部操作菜单（iOS 风格）
///
/// 使用示例：
/// ```dart
/// import 'package:arise_edx/shared/widgets/overlay/overlay.dart';
///
/// // Toast
/// AppToast.success(context, '保存成功');
/// AppToast.error(context, '操作失败');
///
/// // Alert
/// final confirmed = await AppAlert.confirm(
///   context,
///   title: '确认删除',
///   content: '此操作不可撤销',
///   isDangerous: true,
/// );
///
/// // ActionSheet
/// final index = await AppActionSheet.show(
///   context,
///   title: '选择操作',
///   actions: [
///     ActionSheetItem(label: '编辑', icon: Icons.edit),
///     ActionSheetItem(label: '删除', icon: Icons.delete, isDangerous: true),
///   ],
/// );
/// ```
library;

export 'app_toast.dart';
export 'app_alert.dart';
export 'app_action_sheet.dart';
