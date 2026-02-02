/// 附件面板网格布局计算
///
/// Phase 19: 媒体消息支持
///
/// 职责：
/// - 计算移动端自适应布局
/// - 管理布局缓存
/// - 提供布局常量
import 'dart:io';

/// 网格布局结果
typedef GridLayout = ({int itemsPerRow, double spacing});

/// 附件面板网格布局计算器
///
/// 负责计算移动端/桌面端的网格布局参数
class AttachmentGridLayout {
  AttachmentGridLayout._();

  // ===========================================================================
  // 布局常量
  // ===========================================================================

  /// 单个选项宽度（Figma 设计稿：60x60）
  static const double itemWidth = 60.0;

  /// 水平内边距（Figma 设计稿：20px）
  static const double horizontalPadding = 20.0;

  /// 最小间距比例（相对于 itemWidth）
  static const double minSpacingRatio = 0.25;

  /// 最大间距比例（相对于 itemWidth）
  static const double maxSpacingRatio = 0.75;

  /// 桌面端固定间距（Figma 设计稿：32px）
  static const double desktopSpacing = 32.0;

  /// 每页行数
  static const int rowsPerPage = 2;

  // ===========================================================================
  // 平台检测
  // ===========================================================================

  /// 是否为移动平台
  static final bool isMobilePlatform = Platform.isIOS || Platform.isAndroid;

  // ===========================================================================
  // 布局缓存
  // ===========================================================================

  static double? _cachedWidth;
  static GridLayout? _cachedLayout;

  /// 清除布局缓存
  static void clearCache() {
    _cachedWidth = null;
    _cachedLayout = null;
  }

  // ===========================================================================
  // 布局计算
  // ===========================================================================

  /// 计算移动端网格布局
  ///
  /// [availableWidth] 可用宽度（已减去水平内边距）
  ///
  /// 返回每行项目数和间距
  static GridLayout calculateMobileLayout(double availableWidth) {
    // 无效宽度，使用默认值
    if (availableWidth <= 0 || !availableWidth.isFinite) {
      return (itemsPerRow: 4, spacing: itemWidth * 0.5);
    }

    // 检查缓存
    if (_cachedWidth != null &&
        _cachedLayout != null &&
        (availableWidth - _cachedWidth!).abs() < 1) {
      return _cachedLayout!;
    }

    final minSpacing = itemWidth * minSpacingRatio;
    final maxSpacing = itemWidth * maxSpacingRatio;

    // 宽度不足以放置一个项目
    if (availableWidth < itemWidth) {
      return _cacheLayout(availableWidth, 1, 0.0);
    }

    // 计算最多能放多少个项目
    final maxPossible =
        ((availableWidth + minSpacing) / (itemWidth + minSpacing)).floor();

    // 从最多开始尝试，找到合适的间距
    for (int n = maxPossible; n >= 1; n--) {
      if (n == 1) {
        return _cacheLayout(availableWidth, 1, 0.0);
      }
      final spacing = (availableWidth - n * itemWidth) / (n - 1);
      if (spacing >= minSpacing && spacing <= maxSpacing) {
        return _cacheLayout(availableWidth, n, spacing);
      }
    }

    // 兜底：4 个一行，使用最小间距
    return _cacheLayout(availableWidth, 4, minSpacing);
  }

  /// 缓存布局结果
  static GridLayout _cacheLayout(double width, int items, double spacing) {
    _cachedWidth = width;
    _cachedLayout = (itemsPerRow: items, spacing: spacing);
    return _cachedLayout!;
  }

  // ===========================================================================
  // 分页计算
  // ===========================================================================

  /// 计算总页数
  ///
  /// [totalItems] 总项目数
  /// [itemsPerRow] 每行项目数
  static int calculatePageCount(int totalItems, int itemsPerRow) {
    final itemsPerPage = itemsPerRow * rowsPerPage;
    return (totalItems / itemsPerPage).ceil().clamp(1, 10);
  }

  /// 获取指定页的项目范围
  ///
  /// [pageIndex] 页码（从 0 开始）
  /// [totalItems] 总项目数
  /// [itemsPerRow] 每行项目数
  ///
  /// 返回 (startIndex, endIndex)
  static (int, int) getPageRange(
    int pageIndex,
    int totalItems,
    int itemsPerRow,
  ) {
    final itemsPerPage = itemsPerRow * rowsPerPage;
    final startIndex = pageIndex * itemsPerPage;
    final endIndex = (startIndex + itemsPerPage).clamp(0, totalItems);
    return (startIndex, endIndex);
  }
}
