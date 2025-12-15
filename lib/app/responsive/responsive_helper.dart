import 'package:flutter/material.dart';

/// 响应式布局助手 - 专注两种布局模式
///
/// 实现AriseEdx响应式设计规格：
/// 1. Tab模式：手机和小屏设备（底部导航）
/// 2. 侧边栏模式：平板PC和折叠屏展开（侧边导航）
///
/// 📋 完整规格文档: docs/RESPONSIVE_DESIGN_SPECIFICATION.md
/// 🎯 设计原则: 极简二分法，折叠屏友好，移动优先
/// 🔧 常量配置: ResponsiveConstants
class ResponsiveHelper {
  // 缓存机制：避免重复计算
  static LayoutMode? _cachedLayoutMode;
  static double? _cachedScreenWidth;
  static bool _layoutCacheValid = false;

  /// 获取当前应该使用的布局模式
  ///
  /// 基于 Flutter 常规实践的标准断点规则
  static LayoutMode getLayoutMode(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;

    // 检查缓存是否有效
    if (_layoutCacheValid && _cachedScreenWidth == screenWidth) {
      return _cachedLayoutMode!;
    }

    // 🎯 标准断点判断 - 基于 Flutter 最佳实践
    final layoutMode = _getLayoutModeByScreenWidth(context, screenWidth);

    _updateLayoutCache(layoutMode, screenWidth);
    return layoutMode;
  }

  /// 更新布局缓存
  static void _updateLayoutCache(LayoutMode layoutMode, double screenWidth) {
    _cachedLayoutMode = layoutMode;
    _cachedScreenWidth = screenWidth;
    _layoutCacheValid = true;
  }

  /// 检查屏幕尺寸变化是否会导致布局模式改变
  ///
  /// 返回 true 表示需要重建 UI，false 表示可以跳过
  static bool checkLayoutModeChanged(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;

    // 如果缓存无效或宽度变化，需要重新计算
    if (!_layoutCacheValid || _cachedScreenWidth != screenWidth) {
      final newLayoutMode = _getLayoutModeByScreenWidth(context, screenWidth);
      final oldLayoutMode = _cachedLayoutMode;

      // 更新缓存
      _updateLayoutCache(newLayoutMode, screenWidth);

      // 只有布局模式真正改变时才返回 true
      return oldLayoutMode != null && oldLayoutMode != newLayoutMode;
    }

    return false;
  }

  /// 根据屏幕宽度判断布局模式
  ///
  /// 📱 < 600px: Tab模式 (手机)
  /// 📱 600-840px: 智能判断 (平板，根据宽高比)
  /// 💻 > 840px: 侧边栏模式 (桌面)
  static LayoutMode _getLayoutModeByScreenWidth(BuildContext context, double screenWidth) {
    if (screenWidth < 600.0) {
      // 📱 移动端: 强制使用Tab导航
      return LayoutMode.tabMode;
    } else if (screenWidth < 840.0) {
      // 📱 平板端: 根据屏幕比例智能判断
      return _getTabletLayoutMode(context, screenWidth);
    } else {
      // 💻 桌面端: 优先使用侧边栏
      return LayoutMode.sidebarMode;
    }
  }

  /// 平板端智能布局判断
  ///
  /// 基于 Flutter 标准实践：
  /// - 横屏 (宽高比 > 1.2) → 侧边栏模式
  /// - 竖屏 (宽高比 ≤ 1.2) → Tab模式
  static LayoutMode _getTabletLayoutMode(BuildContext context, double screenWidth) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final aspectRatio = screenWidth / screenHeight;

    // 横屏设备 (宽高比 > 1.2) 使用侧边栏
    if (aspectRatio > 1.2) {
      return LayoutMode.sidebarMode;
    }

    // 竖屏设备 (宽高比 ≤ 1.2) 使用Tab导航
    return LayoutMode.tabMode;
  }
}

/// 布局模式枚举
enum LayoutMode {
  tabMode, // Tab模式：底部导航，适用于手机和折叠屏收起状态
  sidebarMode, // 侧边栏模式：侧边导航，适用于平板PC和折叠屏展开状态
}

/// 屏幕信息类
class ScreenInfo {
  final double screenWidth;
  final double screenHeight;
  final double devicePixelRatio;
  final Orientation orientation;
  final bool isFoldable;

  const ScreenInfo({
    required this.screenWidth,
    required this.screenHeight,
    required this.devicePixelRatio,
    required this.orientation,
    required this.isFoldable,
  });

  /// 是否为横屏
  bool get isLandscape => orientation == Orientation.landscape;

  /// 是否为竖屏
  bool get isPortrait => orientation == Orientation.portrait;

  /// 获取屏幕比例
  double get aspectRatio => screenWidth / screenHeight;

  @override
  String toString() {
    return 'ScreenInfo(width: $screenWidth, height: $screenHeight, '
        'orientation: $orientation, isFoldable: $isFoldable)';
  }
}
