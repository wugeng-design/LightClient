/// 消息组件样式常量和缓存
///
/// 性能优化核心组件，避免在 build 中创建临时对象
///
/// 设计原则：
/// 1. 所有 const 可用的值定义为 static const
/// 2. 动态值（依赖颜色等）使用 Map 缓存
/// 3. 主题切换/退出页面时调用 clearAllCaches()
///
/// 使用示例：
/// ```dart
/// Container(
///   constraints: MessageStyles.bubbleConstraints,  // const
///   padding: MessageStyles.bubblePadding,          // const
///   decoration: MessageStyles.bubble(colors.messageBubbleSent),  // 缓存
///   child: Text(
///     message.text,
///     style: MessageStyles.bodyText(colors.textPrimary),  // 缓存
///   ),
/// )
/// ```
///
/// 参考文档：docs/knowledge/guides/FLUTTER_LIST_PERFORMANCE_GUIDE.md
library;

import 'package:flutter/material.dart';

import 'im_design_tokens.dart';

/// 消息样式常量
///
/// 包含三部分：
/// 1. 静态常量：BorderRadius、EdgeInsets、BoxConstraints 等
/// 2. 动态缓存：TextStyle、BoxDecoration 等需要颜色参数的样式
/// 3. 缓存管理：清除缓存、统计信息
class MessageStyles {
  MessageStyles._();

  // ===========================================================================
  // 1. 尺寸常量
  // ===========================================================================

  /// 消息气泡最大宽度
  static const double bubbleMaxWidth = 280.0;

  /// 消息气泡最大宽度比例（相对于屏幕宽度）
  static const double bubbleMaxWidthRatio = 0.75;

  /// 头像尺寸
  static const double avatarSize = 40.0;

  /// 头像与消息间距
  static const double avatarSpacing = 8.0;

  /// 图片消息最大宽度比例
  static const double imageMaxWidthRatio = 0.55;

  /// 图片消息最大高度
  static const double imageMaxHeight = 280.0;

  /// 图片消息最小尺寸
  static const double imageMinSize = 100.0;

  /// 引用缩略图尺寸
  static const double quoteThumbnailSize = 40.0;

  // ===========================================================================
  // 2. BorderRadius 常量
  // ===========================================================================

  /// 消息气泡圆角 (12px)
  static const bubbleRadius = BorderRadius.all(Radius.circular(12));

  /// 发送消息气泡圆角 (右上角尖锐，指向发送者头像)
  static const bubbleRadiusSent = BorderRadius.only(
    topLeft: Radius.circular(12),
    topRight: Radius.zero,
    bottomLeft: Radius.circular(12),
    bottomRight: Radius.circular(12),
  );

  /// 接收消息气泡圆角 (左上角尖锐，指向发送者头像)
  static const bubbleRadiusReceived = BorderRadius.only(
    topLeft: Radius.zero,
    topRight: Radius.circular(12),
    bottomLeft: Radius.circular(12),
    bottomRight: Radius.circular(12),
  );

  /// 大圆角 (16px) - 用于回复消息等
  static const bubbleRadiusLarge = BorderRadius.all(Radius.circular(16));

  /// 引用区域圆角 (8px)
  static const quoteRadius = BorderRadius.all(Radius.circular(8));

  /// 小圆角 (4px) - 用于状态指示器等
  static const smallRadius = BorderRadius.all(Radius.circular(4));

  /// 系统消息圆角 (12px)
  static const systemMessageRadius = BorderRadius.all(Radius.circular(12));

  /// 头像圆角 (圆形)
  static const avatarRadius = BorderRadius.all(Radius.circular(20));

  // ===========================================================================
  // 3. EdgeInsets 常量
  // ===========================================================================

  /// 消息气泡内边距
  static const bubblePadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

  /// 纯 Emoji 消息内边距（更紧凑）
  static const bubblePaddingEmoji = EdgeInsets.symmetric(horizontal: 8, vertical: 4);

  /// 引用区域内边距
  static const quotePadding = EdgeInsets.all(8);

  /// 引用区域外边距
  static const quoteMargin = EdgeInsets.only(left: 8, right: 8, top: 8);

  /// 回复内容区域内边距
  static const replyContentPadding = EdgeInsets.only(
    left: 12,
    right: 12,
    top: 4,
    bottom: 4,
  );

  /// 时间戳区域内边距
  static const timePadding = EdgeInsets.only(left: 12, right: 12, bottom: 8);

  /// 系统消息外边距
  static const systemMessagePadding = EdgeInsets.symmetric(vertical: 8);

  /// 系统消息内边距
  static const systemMessageInnerPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 4,
  );

  /// 头像右边距（接收消息用, Figma: padding 0px 16px 8px 0px）
  static const avatarPaddingRight = EdgeInsets.only(right: 16, bottom: 8);

  /// 头像左边距（自己发送的消息用, Figma: padding 0px 0px 8px 8px）
  static const avatarPaddingLeft = EdgeInsets.only(left: 8, bottom: 8);

  /// 状态指示器内边距
  static const statusIndicatorPadding = EdgeInsets.all(2);

  // ===========================================================================
  // 4. BoxConstraints 常量
  // ===========================================================================

  /// 消息气泡约束
  static const bubbleConstraints = BoxConstraints(maxWidth: bubbleMaxWidth);

  // ===========================================================================
  // 5. 动态样式缓存
  // ===========================================================================

  // -------------------------------------------------------------------------
  // TextStyle 缓存
  // -------------------------------------------------------------------------

  /// 消息正文样式缓存
  static final Map<int, TextStyle> _bodyTextCache = {};

  /// 时间戳样式缓存
  static final Map<int, TextStyle> _timeTextCache = {};

  /// 已编辑标记样式缓存
  static final Map<int, TextStyle> _editedTextCache = {};

  /// 发送者名称样式缓存
  static final Map<int, TextStyle> _senderNameCache = {};

  /// 引用正文样式缓存 (key: color.toARGB32() | isSpecial << 31)
  static final Map<int, TextStyle> _quoteBodyCache = {};

  /// 系统消息样式缓存
  static final Map<int, TextStyle> _systemTextCache = {};

  // -------------------------------------------------------------------------
  // BoxDecoration 缓存
  // -------------------------------------------------------------------------

  /// 消息气泡装饰缓存 (key: 'colorValue_radiusHashCode')
  static final Map<String, BoxDecoration> _bubbleDecorationCache = {};

  /// 引用区域装饰缓存 (key: 'bgColorValue_borderColorValue')
  static final Map<String, BoxDecoration> _quoteDecorationCache = {};

  /// 系统消息装饰缓存
  static final Map<int, BoxDecoration> _systemDecorationCache = {};

  /// 状态指示器装饰缓存
  static final Map<int, BoxDecoration> _statusIndicatorDecorationCache = {};

  // ===========================================================================
  // 6. TextStyle 获取方法
  // ===========================================================================

  /// 消息正文样式
  ///
  /// [color] 文本颜色
  static TextStyle bodyText(Color color) {
    return _bodyTextCache.putIfAbsent(
      color.toARGB32(),
      () => TextStyle(
        fontSize: 16,
        color: color,
        height: 1.5,
      ),
    );
  }

  /// 纯 Emoji 消息样式
  static const emojiText = TextStyle(fontSize: 48);

  /// 时间戳样式
  ///
  /// [color] 文本颜色
  static TextStyle timeText(Color color) {
    return _timeTextCache.putIfAbsent(
      color.toARGB32(),
      () => TextStyle(
        fontSize: 11,
        color: color,
      ),
    );
  }

  /// 已编辑标记样式
  ///
  /// [color] 文本颜色
  static TextStyle editedText(Color color) {
    return _editedTextCache.putIfAbsent(
      color.toARGB32(),
      () => TextStyle(
        fontSize: 11,
        fontStyle: FontStyle.italic,
        color: color,
      ),
    );
  }

  /// 发送者名称样式（群聊头像上方）
  ///
  /// [color] 文本颜色
  static TextStyle senderName(Color color) {
    return _senderNameCache.putIfAbsent(
      color.toARGB32(),
      () => TextStyle(
        fontSize: 12,
        color: color,
        fontWeight: FontWeight.w500,
      ),
    );
  }

  /// 引用正文样式
  ///
  /// [color] 文本颜色
  /// [isSpecial] 是否为特殊状态（已删除/已撤回），使用斜体
  static TextStyle quoteBody(Color color, {bool isSpecial = false}) {
    final key = isSpecial ? (color.toARGB32() | 0x80000000) : color.toARGB32();
    return _quoteBodyCache.putIfAbsent(
      key,
      () => TextStyle(
        fontSize: 13,
        color: color,
        fontStyle: isSpecial ? FontStyle.italic : FontStyle.normal,
      ),
    );
  }

  /// 系统消息样式
  ///
  /// [color] 文本颜色
  static TextStyle systemText(Color color) {
    return _systemTextCache.putIfAbsent(
      color.toARGB32(),
      () => TextStyle(
        fontSize: 12,
        color: color,
      ),
    );
  }

  // ===========================================================================
  // 7. BoxDecoration 获取方法
  // ===========================================================================

  /// 消息气泡装饰
  ///
  /// [color] 气泡背景色
  /// [radius] 圆角，默认使用 [bubbleRadius]
  static BoxDecoration bubble(Color color, {BorderRadius? radius}) {
    final r = radius ?? bubbleRadius;
    final key = '${color.toARGB32()}_${identityHashCode(r)}';
    return _bubbleDecorationCache.putIfAbsent(
      key,
      () => BoxDecoration(
        color: color,
        borderRadius: r,
      ),
    );
  }

  /// 引用区域装饰（带左边框）
  ///
  /// [bgColor] 背景色
  /// [borderColor] 左边框颜色
  static BoxDecoration quote(Color bgColor, Color borderColor) {
    final key = '${bgColor.toARGB32()}_${borderColor.toARGB32()}';
    return _quoteDecorationCache.putIfAbsent(
      key,
      () => BoxDecoration(
        color: bgColor,
        borderRadius: quoteRadius,
        border: Border(
          left: BorderSide(color: borderColor, width: 3),
        ),
      ),
    );
  }

  /// 系统消息装饰
  ///
  /// [color] 背景色（通常带透明度）
  static BoxDecoration systemMessage(Color color) {
    return _systemDecorationCache.putIfAbsent(
      color.toARGB32(),
      () => BoxDecoration(
        color: color,
        borderRadius: systemMessageRadius,
      ),
    );
  }

  /// 状态指示器装饰（图片消息右下角）
  ///
  /// [color] 背景色
  static BoxDecoration statusIndicator(Color color) {
    return _statusIndicatorDecorationCache.putIfAbsent(
      color.toARGB32(),
      () => BoxDecoration(
        color: color,
        borderRadius: smallRadius,
      ),
    );
  }

  // ===========================================================================
  // 8. 辅助方法
  // ===========================================================================

  /// 获取群聊昵称上方的 padding
  ///
  /// 需要根据头像尺寸动态计算，但每次调用返回相同对象
  static final EdgeInsets avatarNamePadding = EdgeInsets.only(
    left: avatarSize + avatarSpacing,
    bottom: 4,
  );

  /// 获取头像占位符宽度（不显示头像时保持对齐）
  static double get avatarPlaceholderWidth => avatarSize + avatarSpacing;

  // ===========================================================================
  // 9. 缓存管理
  // ===========================================================================

  /// 是否已预热（避免重复调用）
  static bool _isPrewarmed = false;

  /// 预热样式缓存
  ///
  /// 在进入聊天页面前调用，避免首次滑动卡顿
  /// 预创建所有常用颜色组合的样式对象
  ///
  /// [colors] 当前主题的颜色方案
  /// [force] 强制重新预热（主题切换时使用）
  static void prewarm(ImColorScheme colors, {bool force = false}) {
    if (_isPrewarmed && !force) return;
    _isPrewarmed = true;
    // 预热消息正文样式（发送/接收）
    bodyText(colors.onPrimary);
    bodyText(colors.textPrimary);

    // 预热时间戳样式
    final sentSecondary = colors.onPrimary.withValues(alpha: 0.7);
    timeText(sentSecondary);
    timeText(colors.textSecondary);

    // 预热已编辑标记样式
    editedText(sentSecondary);
    editedText(colors.textSecondary);

    // 预热发送者名称样式
    senderName(colors.primary);
    senderName(const Color(0xFF999999));

    // 预热引用正文样式
    quoteBody(colors.textSecondary);
    quoteBody(colors.textTertiary, isSpecial: true);

    // 预热系统消息样式
    systemText(colors.textSecondary);
    systemText(colors.textTertiary);
    systemText(colors.primary);

    // 预热消息气泡装饰
    bubble(colors.messageBubbleSent);
    bubble(colors.messageBubbleReceived);
    bubble(colors.messageBubbleSent, radius: bubbleRadiusSent);
    bubble(colors.messageBubbleReceived, radius: bubbleRadiusReceived);
    bubble(colors.messageBubbleSent, radius: bubbleRadiusLarge);
    bubble(colors.messageBubbleReceived, radius: bubbleRadiusLarge);
    bubble(colors.surfaceVariant);

    // 预热引用区域装饰
    quote(colors.messageBubbleSent.withValues(alpha: 0.7), colors.primary);
    quote(colors.surfaceVariant, colors.primary);

    // 预热系统消息装饰
    systemMessage(colors.surfaceVariant.withValues(alpha: 0.5));

    // 预热状态指示器装饰
    statusIndicator(Colors.black26);
  }

  /// 清除所有样式缓存
  ///
  /// 在以下情况调用：
  /// - 主题切换时
  /// - 退出聊天页面时
  /// - 收到内存警告时
  static void clearAllCaches() {
    // 重置预热标记
    _isPrewarmed = false;

    // TextStyle 缓存
    _bodyTextCache.clear();
    _timeTextCache.clear();
    _editedTextCache.clear();
    _senderNameCache.clear();
    _quoteBodyCache.clear();
    _systemTextCache.clear();

    // BoxDecoration 缓存
    _bubbleDecorationCache.clear();
    _quoteDecorationCache.clear();
    _systemDecorationCache.clear();
    _statusIndicatorDecorationCache.clear();
  }

  /// 获取缓存统计信息（调试用）
  static Map<String, int> get cacheStats => {
        'bodyText': _bodyTextCache.length,
        'timeText': _timeTextCache.length,
        'editedText': _editedTextCache.length,
        'senderName': _senderNameCache.length,
        'quoteBody': _quoteBodyCache.length,
        'systemText': _systemTextCache.length,
        'bubbleDecoration': _bubbleDecorationCache.length,
        'quoteDecoration': _quoteDecorationCache.length,
        'systemDecoration': _systemDecorationCache.length,
        'statusIndicator': _statusIndicatorDecorationCache.length,
      };

  /// 获取缓存总数
  static int get totalCacheSize => cacheStats.values.fold(0, (a, b) => a + b);
}
