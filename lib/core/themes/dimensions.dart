/// 尺寸主题
///
/// 功能职责：
/// - 定义应用统一的尺寸规范
/// - 管理间距、圆角、边框等尺寸
/// - 提供响应式尺寸适配
/// - 支持不同设备的尺寸适配
/// - 提供尺寸相关的工具方法
///
/// 依赖关系：
/// - 被 AppTheme 使用
/// - 被各个UI组件使用
///
/// 第三方库依赖：
/// - flutter/material: Material Design组件系统
class AppDimensions {
  // 间距
  static double get spacing4 => 4;
  static double get spacing8 => 8;
  static double get spacing12 => 12;
  static double get spacing16 => 16;
  static double get spacing20 => 20;
  static double get spacing24 => 24;
  static double get spacing32 => 32;
  static double get spacing40 => 40;
  static double get spacing48 => 48;
  static double get spacing64 => 64;

  // 垂直间距
  static double get verticalSpacing4 => 4;
  static double get verticalSpacing8 => 8;
  static double get verticalSpacing12 => 12;
  static double get verticalSpacing16 => 16;
  static double get verticalSpacing20 => 20;
  static double get verticalSpacing24 => 24;
  static double get verticalSpacing32 => 32;
  static double get verticalSpacing40 => 40;
  static double get verticalSpacing48 => 48;
  static double get verticalSpacing64 => 64;

  // 圆角
  static double get radius4 => 4;
  static double get radius8 => 8;
  static double get radius12 => 12;
  static double get radius16 => 16;
  static double get radius20 => 20;
  static double get radius24 => 24;
  static double get radius32 => 32;

  // 按钮相关
  static double get buttonHeight => 48;
  static double get buttonHeightSmall => 36;
  static double get buttonHeightLarge => 56;
  static double get buttonRadius => 8;
  static double get buttonPaddingHorizontal => 24;
  static double get buttonPaddingVertical => 12;
  static double get textButtonPaddingHorizontal => 16;
  static double get textButtonPaddingVertical => 8;

  // 卡片相关
  static double get cardRadius => 8;
  static double get cardElevation => 2.0;
  static double get cardPadding => 16;

  // 输入框相关
  static double get inputHeight => 48;
  static double get inputRadius => 8;
  static double get inputPaddingHorizontal => 16;
  static double get inputPaddingVertical => 12;

  // 分割线
  static double get dividerThickness => 1;

  // 图标尺寸
  static double get iconSize16 => 16;
  static double get iconSize20 => 20;
  static double get iconSize24 => 24;
  static double get iconSize32 => 32;
  static double get iconSize40 => 40;
  static double get iconSize48 => 48;

  // 头像尺寸
  static double get avatarSize32 => 32;
  static double get avatarSize40 => 40;
  static double get avatarSize48 => 48;
  static double get avatarSize50 => 50;
  static double get avatarSize56 => 56;
  static double get avatarSize60 => 60;
  static double get avatarSize64 => 64;
  static double get avatarSize80 => 80;

  // 应用栏
  static double get appBarHeight => 56;
  static double get appBarHeightLarge => 64;

  // 底部导航
  static double get bottomNavHeight => 60;
  static double get bottomNavIconSize => 24;

  // 侧边栏
  static double get sidebarWidth => 240;
  static double get sidebarWidthCollapsed => 64;

  // 列表项
  static double get listItemHeight => 56;
  static double get listItemHeightLarge => 72;
  static double get listItemPadding => 16;

  // 对话框
  static double get dialogRadius => 16;
  static double get dialogPadding => 24;
  static double get dialogMaxWidth => 400;

  // 底部表单
  static double get bottomSheetRadius => 20;
  static double get bottomSheetPadding => 24;

  // 标签
  static double get tagHeight => 28;
  static double get tagRadius => 14;
  static double get tagPaddingHorizontal => 12;
  static double get tagPaddingVertical => 6;

  // 徽章
  static double get badgeSize => 18;
  static double get badgeRadius => 9;
  static double get badgePadding => 4;
}
