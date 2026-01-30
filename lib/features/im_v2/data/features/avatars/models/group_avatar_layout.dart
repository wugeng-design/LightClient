/// 群头像布局计算
///
/// 微信风格九宫格布局：
/// - 1人: 居中显示
/// - 2人: 左右排列
/// - 3人: 上1下2
/// - 4人: 2x2
/// - 5人: 上2下3
/// - 6人: 2x3
/// - 7人: 上1中3下3
/// - 8人: 上2中3下3
/// - 9人: 3x3
import 'dart:ui' as ui;

/// 单个头像在合成图中的位置和大小
class AvatarSlot {
  const AvatarSlot({
    required this.rect,
    required this.cornerRadius,
  });

  /// 头像在画布中的位置和大小
  final ui.Rect rect;

  /// 圆角半径（用于裁剪）
  final double cornerRadius;

  /// 序列化为 Map（用于传递到 Isolate）
  Map<String, double> toMap() {
    return {
      'left': rect.left,
      'top': rect.top,
      'width': rect.width,
      'height': rect.height,
      'cornerRadius': cornerRadius,
    };
  }

  /// 从 Map 反序列化
  factory AvatarSlot.fromMap(Map<String, dynamic> map) {
    return AvatarSlot(
      rect: ui.Rect.fromLTWH(
        (map['left'] as num).toDouble(),
        (map['top'] as num).toDouble(),
        (map['width'] as num).toDouble(),
        (map['height'] as num).toDouble(),
      ),
      cornerRadius: (map['cornerRadius'] as num).toDouble(),
    );
  }
}

/// 群头像布局配置
class GroupAvatarLayout {
  const GroupAvatarLayout._({
    required this.canvasSize,
    required this.slots,
    required this.backgroundColor,
    required this.gap,
    required this.padding,
  });

  /// 画布大小（正方形）
  final double canvasSize;

  /// 各成员头像位置
  final List<AvatarSlot> slots;

  /// 背景色（用于填充间隙）
  final ui.Color backgroundColor;

  /// 头像间隔
  final double gap;

  /// 边距
  final double padding;

  /// 根据成员数量计算布局
  ///
  /// [memberCount] 成员数量（1-9）
  /// [canvasSize] 画布大小（像素）
  /// [gap] 头像间隔（像素）
  /// [padding] 边距（像素）
  factory GroupAvatarLayout.calculate({
    required int memberCount,
    required double canvasSize,
    double gap = 2.0,
    double padding = 2.0,
    ui.Color backgroundColor = const ui.Color(0xFFE5E5E5),
  }) {
    final count = memberCount.clamp(1, 9);
    final slots = <AvatarSlot>[];

    // 可用区域（去掉边距）
    final availableSize = canvasSize - padding * 2;

    switch (count) {
      case 1:
        // 单人：居中，占满可用区域的 60%
        final size = availableSize * 0.6;
        final offset = (canvasSize - size) / 2;
        slots.add(AvatarSlot(
          rect: ui.Rect.fromLTWH(offset, offset, size, size),
          cornerRadius: size * 0.1,
        ));

      case 2:
        // 两人：左右排列，垂直居中
        final size = (availableSize - gap) / 2;
        final y = (canvasSize - size) / 2;
        slots.add(AvatarSlot(
          rect: ui.Rect.fromLTWH(padding, y, size, size),
          cornerRadius: size * 0.1,
        ));
        slots.add(AvatarSlot(
          rect: ui.Rect.fromLTWH(padding + size + gap, y, size, size),
          cornerRadius: size * 0.1,
        ));

      case 3:
        // 三人：上1下2（倒三角）
        final size = (availableSize - gap) / 2;
        // 上方居中
        final topX = (canvasSize - size) / 2;
        slots.add(AvatarSlot(
          rect: ui.Rect.fromLTWH(topX, padding, size, size),
          cornerRadius: size * 0.1,
        ));
        // 下方两个
        final bottomY = padding + size + gap;
        slots.add(AvatarSlot(
          rect: ui.Rect.fromLTWH(padding, bottomY, size, size),
          cornerRadius: size * 0.1,
        ));
        slots.add(AvatarSlot(
          rect: ui.Rect.fromLTWH(padding + size + gap, bottomY, size, size),
          cornerRadius: size * 0.1,
        ));

      case 4:
        // 四人：2x2
        final size = (availableSize - gap) / 2;
        for (int row = 0; row < 2; row++) {
          for (int col = 0; col < 2; col++) {
            slots.add(AvatarSlot(
              rect: ui.Rect.fromLTWH(
                padding + col * (size + gap),
                padding + row * (size + gap),
                size,
                size,
              ),
              cornerRadius: size * 0.1,
            ));
          }
        }

      case 5:
        // 五人：上2下3
        final smallSize = (availableSize - gap * 2) / 3;
        final largeSize = (availableSize - gap) / 2;
        // 上方两个（居中）
        final topOffset = (availableSize - 2 * largeSize - gap) / 2;
        for (int i = 0; i < 2; i++) {
          slots.add(AvatarSlot(
            rect: ui.Rect.fromLTWH(
              padding + topOffset + i * (largeSize + gap),
              padding,
              largeSize,
              largeSize,
            ),
            cornerRadius: largeSize * 0.1,
          ));
        }
        // 下方三个
        final bottomY = padding + largeSize + gap;
        for (int i = 0; i < 3; i++) {
          slots.add(AvatarSlot(
            rect: ui.Rect.fromLTWH(
              padding + i * (smallSize + gap),
              bottomY,
              smallSize,
              smallSize,
            ),
            cornerRadius: smallSize * 0.1,
          ));
        }

      case 6:
        // 六人：2x3（两行三列），显式居中
        final size6 = (availableSize - gap * 2) / 3;
        final gridWidth6 = 3 * size6 + 2 * gap;
        final gridHeight6 = 2 * size6 + gap;
        final offsetX6 = (canvasSize - gridWidth6) / 2;
        final offsetY6 = (canvasSize - gridHeight6) / 2;
        for (int row = 0; row < 2; row++) {
          for (int col = 0; col < 3; col++) {
            slots.add(AvatarSlot(
              rect: ui.Rect.fromLTWH(
                offsetX6 + col * (size6 + gap),
                offsetY6 + row * (size6 + gap),
                size6,
                size6,
              ),
              cornerRadius: size6 * 0.1,
            ));
          }
        }

      case 7:
        // 七人：上1中3下3，显式居中
        final size7 = (availableSize - gap * 2) / 3;
        final gridWidth7 = 3 * size7 + 2 * gap;
        final gridHeight7 = 3 * size7 + 2 * gap;
        final offsetX7 = (canvasSize - gridWidth7) / 2;
        final offsetY7 = (canvasSize - gridHeight7) / 2;
        // 第一行1个（水平居中）
        final topX7 = (canvasSize - size7) / 2;
        slots.add(AvatarSlot(
          rect: ui.Rect.fromLTWH(topX7, offsetY7, size7, size7),
          cornerRadius: size7 * 0.1,
        ));
        // 第二、三行各3个
        for (int row = 1; row < 3; row++) {
          for (int col = 0; col < 3; col++) {
            slots.add(AvatarSlot(
              rect: ui.Rect.fromLTWH(
                offsetX7 + col * (size7 + gap),
                offsetY7 + row * (size7 + gap),
                size7,
                size7,
              ),
              cornerRadius: size7 * 0.1,
            ));
          }
        }

      case 8:
        // 八人：上2中3下3，显式居中
        final size8 = (availableSize - gap * 2) / 3;
        final gridWidth8 = 3 * size8 + 2 * gap;
        final gridHeight8 = 3 * size8 + 2 * gap;
        final offsetX8 = (canvasSize - gridWidth8) / 2;
        final offsetY8 = (canvasSize - gridHeight8) / 2;
        // 第一行2个（水平居中）
        final topOffset8 = (canvasSize - 2 * size8 - gap) / 2;
        for (int i = 0; i < 2; i++) {
          slots.add(AvatarSlot(
            rect: ui.Rect.fromLTWH(
              topOffset8 + i * (size8 + gap),
              offsetY8,
              size8,
              size8,
            ),
            cornerRadius: size8 * 0.1,
          ));
        }
        // 第二、三行各3个
        for (int row = 1; row < 3; row++) {
          for (int col = 0; col < 3; col++) {
            slots.add(AvatarSlot(
              rect: ui.Rect.fromLTWH(
                offsetX8 + col * (size8 + gap),
                offsetY8 + row * (size8 + gap),
                size8,
                size8,
              ),
              cornerRadius: size8 * 0.1,
            ));
          }
        }

      default: // 9人
        // 九人：3x3，显式居中
        final size = (availableSize - gap * 2) / 3;
        final gridWidth = 3 * size + 2 * gap;
        final offsetX = (canvasSize - gridWidth) / 2;
        final offsetY = (canvasSize - gridWidth) / 2;
        for (int row = 0; row < 3; row++) {
          for (int col = 0; col < 3; col++) {
            slots.add(AvatarSlot(
              rect: ui.Rect.fromLTWH(
                offsetX + col * (size + gap),
                offsetY + row * (size + gap),
                size,
                size,
              ),
              cornerRadius: size * 0.1,
            ));
          }
        }
    }

    return GroupAvatarLayout._(
      canvasSize: canvasSize,
      slots: slots,
      backgroundColor: backgroundColor,
      gap: gap,
      padding: padding,
    );
  }

  /// 序列化为 Map（用于传递到 Isolate）
  Map<String, dynamic> toMap() {
    return {
      'canvasSize': canvasSize,
      'backgroundColor': backgroundColor.toARGB32(),
      'gap': gap,
      'padding': padding,
      'slots': slots.map((s) => s.toMap()).toList(),
    };
  }
}
