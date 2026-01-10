/// 群头像服务
///
/// 负责生成和缓存群聊九宫格头像
///
/// 功能：
/// - 懒加载：首次显示时生成
/// - 本地缓存：避免重复生成
/// - 两种尺寸：60px 和 120px
///
/// 使用场景：
/// - 会话列表群头像
/// - 聊天页标题栏群头像
/// - 群详情页群头像
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../../presentation/widgets/base/im_group_avatar.dart';

/// 群头像尺寸枚举
enum GroupAvatarSize {
  /// 60px - 用于小尺寸显示
  small(60),

  /// 120px - 用于大尺寸显示（Retina）
  large(120);

  const GroupAvatarSize(this.pixels);
  final int pixels;
}

/// 群头像服务
class GroupAvatarService {
  GroupAvatarService._();

  static final GroupAvatarService instance = GroupAvatarService._();

  /// 缓存目录名
  static const String _cacheDir = 'group_avatars';

  /// 获取群头像路径（如果不存在则生成）
  ///
  /// [groupBareJid] 群组 bareJid
  /// [members] 群成员列表（最多取前 9 个）
  /// [size] 目标尺寸
  ///
  /// 返回本地文件路径，如果生成失败返回 null
  Future<String?> getOrGenerate({
    required String groupBareJid,
    required List<GroupAvatarMember> members,
    required GroupAvatarSize size,
  }) async {
    // 1. 检查缓存是否存在
    final cachePath = await _getCachePath(groupBareJid, size);
    if (await File(cachePath).exists()) {
      return cachePath;
    }

    // 2. 不存在则生成
    return _generate(
      groupBareJid: groupBareJid,
      members: members,
      size: size,
      outputPath: cachePath,
    );
  }

  /// 选择最佳尺寸
  ///
  /// [targetSize] 目标显示尺寸（像素）
  /// [devicePixelRatio] 设备像素比
  ///
  /// 返回建议使用的缓存尺寸
  static GroupAvatarSize selectSize(double targetSize, double devicePixelRatio) {
    final actualPixels = targetSize * devicePixelRatio;
    // 60px 可以覆盖到 60 * 1.5 = 90px 的显示需求
    // 超过 90px 使用 120px
    return actualPixels > 90 ? GroupAvatarSize.large : GroupAvatarSize.small;
  }

  /// 获取缓存文件路径
  Future<String> _getCachePath(String groupBareJid, GroupAvatarSize size) async {
    final cacheDir = await _ensureCacheDir();
    // 规范化 groupBareJid 作为文件名（替换特殊字符）
    final safeFileName = _sanitizeFileName(groupBareJid);
    return '${cacheDir.path}/${safeFileName}_${size.pixels}.png';
  }

  /// 确保缓存目录存在
  Future<Directory> _ensureCacheDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${appDir.path}/$_cacheDir');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  /// 将 groupBareJid 转换为安全的文件名
  String _sanitizeFileName(String groupBareJid) {
    // 替换 @ 和其他特殊字符
    return groupBareJid
        .replaceAll('@', '_at_')
        .replaceAll('/', '_')
        .replaceAll(':', '_')
        .replaceAll('.', '_');
  }

  /// 生成九宫格头像
  Future<String?> _generate({
    required String groupBareJid,
    required List<GroupAvatarMember> members,
    required GroupAvatarSize size,
    required String outputPath,
  }) async {
    try {
      final pixels = size.pixels.toDouble();

      // 创建画布
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      // 绘制背景（圆形裁剪）
      final paint = Paint()..color = const Color(0xFFE0E0E0);
      canvas.drawCircle(
        Offset(pixels / 2, pixels / 2),
        pixels / 2,
        paint,
      );

      // 绘制成员头像
      await _drawMemberAvatars(
        canvas: canvas,
        members: members.take(9).toList(),
        totalSize: pixels,
        groupBareJid: groupBareJid,
      );

      // 应用圆形裁剪
      final picture = recorder.endRecording();
      final image = await picture.toImage(size.pixels, size.pixels);

      // 编码为 PNG
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;

      // 保存到文件
      final file = File(outputPath);
      await file.writeAsBytes(byteData.buffer.asUint8List());

      return outputPath;
    } catch (e) {
      debugPrint('GroupAvatarService: Failed to generate avatar: $e');
      return null;
    }
  }

  /// 绘制成员头像网格
  Future<void> _drawMemberAvatars({
    required Canvas canvas,
    required List<GroupAvatarMember> members,
    required double totalSize,
    required String groupBareJid,
  }) async {
    if (members.isEmpty) {
      // 没有成员，绘制默认图标
      await _drawDefaultIcon(canvas, totalSize);
      return;
    }

    final memberCount = members.length;
    final config = _getGridConfig(memberCount);
    final gap = totalSize * 0.02; // 2% 间隙
    final itemSize = (totalSize - gap * (config.columns + 1)) / config.columns;

    // 计算起始偏移（居中）
    final totalWidth = itemSize * config.columns + gap * (config.columns - 1);
    final totalHeight = itemSize * config.rows + gap * (config.rows - 1);
    final startX = (totalSize - totalWidth) / 2;
    final startY = (totalSize - totalHeight) / 2;

    // 绘制每个成员头像
    for (int i = 0; i < memberCount && i < 9; i++) {
      final member = members[i];
      final row = i ~/ config.columns;
      final col = i % config.columns;

      // 特殊处理：3 人时下排居中
      double x;
      if (memberCount == 3 && row == 1) {
        x = (totalSize - itemSize) / 2;
      } else {
        x = startX + col * (itemSize + gap);
      }
      final y = startY + row * (itemSize + gap);

      await _drawSingleAvatar(
        canvas: canvas,
        member: member,
        x: x,
        y: y,
        size: itemSize,
      );
    }
  }

  /// 获取网格配置
  _GridConfig _getGridConfig(int memberCount) {
    if (memberCount == 1) {
      return const _GridConfig(columns: 1, rows: 1);
    } else if (memberCount == 2) {
      return const _GridConfig(columns: 2, rows: 1);
    } else if (memberCount <= 4) {
      return const _GridConfig(columns: 2, rows: 2);
    } else {
      return const _GridConfig(columns: 3, rows: 3);
    }
  }

  /// 绘制单个头像
  Future<void> _drawSingleAvatar({
    required Canvas canvas,
    required GroupAvatarMember member,
    required double x,
    required double y,
    required double size,
  }) async {
    final rect = Rect.fromLTWH(x, y, size, size);

    // 尝试加载网络头像
    ui.Image? avatarImage;
    if (member.avatarUrl != null && member.avatarUrl!.isNotEmpty) {
      avatarImage = await _loadNetworkImage(member.avatarUrl!);
    }

    if (avatarImage != null) {
      // 绘制圆形头像
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(size / 2)));
      canvas.drawImageRect(
        avatarImage,
        Rect.fromLTWH(0, 0, avatarImage.width.toDouble(), avatarImage.height.toDouble()),
        rect,
        Paint(),
      );
      canvas.restore();
    } else {
      // 绘制占位符
      _drawPlaceholder(
        canvas: canvas,
        rect: rect,
        name: member.name,
        jidLocalpart: member.jidLocalpart,
      );
    }
  }

  /// 绘制占位符（首字母 + 背景色）
  void _drawPlaceholder({
    required Canvas canvas,
    required Rect rect,
    String? name,
    required String jidLocalpart,
  }) {
    final backgroundColor = _getPlaceholderColor(jidLocalpart);
    final text = _getPlaceholderText(name);

    // 绘制圆形背景
    final paint = Paint()..color = backgroundColor;
    canvas.drawCircle(
      rect.center,
      rect.width / 2,
      paint,
    );

    // 绘制文字
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.white,
          fontSize: rect.width * 0.4,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        rect.center.dx - textPainter.width / 2,
        rect.center.dy - textPainter.height / 2,
      ),
    );
  }

  /// 绘制默认群图标
  Future<void> _drawDefaultIcon(Canvas canvas, double totalSize) async {
    final center = Offset(totalSize / 2, totalSize / 2);
    final iconSize = totalSize * 0.5;

    // 背景
    final bgPaint = Paint()..color = const Color(0x2607C160); // 15% opacity
    canvas.drawCircle(center, totalSize / 2, bgPaint);

    // 简单的群图标（两个重叠的圆表示多人）
    final iconPaint = Paint()
      ..color = const Color(0xFF07C160)
      ..style = PaintingStyle.fill;

    // 左边的人
    canvas.drawCircle(
      Offset(center.dx - iconSize * 0.15, center.dy - iconSize * 0.1),
      iconSize * 0.25,
      iconPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx - iconSize * 0.15, center.dy + iconSize * 0.2),
        width: iconSize * 0.35,
        height: iconSize * 0.25,
      ),
      iconPaint,
    );

    // 右边的人
    canvas.drawCircle(
      Offset(center.dx + iconSize * 0.15, center.dy - iconSize * 0.1),
      iconSize * 0.25,
      iconPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx + iconSize * 0.15, center.dy + iconSize * 0.2),
        width: iconSize * 0.35,
        height: iconSize * 0.25,
      ),
      iconPaint,
    );
  }

  /// 加载网络图片
  Future<ui.Image?> _loadNetworkImage(String url) async {
    try {
      final response = await http.get(Uri.parse(url)).timeout(
        const Duration(seconds: 5),
      );
      if (response.statusCode == 200) {
        final codec = await ui.instantiateImageCodec(response.bodyBytes);
        final frame = await codec.getNextFrame();
        return frame.image;
      }
    } catch (e) {
      debugPrint('GroupAvatarService: Failed to load image: $url, error: $e');
    }
    return null;
  }

  /// 获取占位符文本
  String _getPlaceholderText(String? name) {
    if (name == null || name.isEmpty) return '?';
    return name.characters.first.toUpperCase();
  }

  /// 获取占位符背景色（基于 jidLocalpart 哈希）
  Color _getPlaceholderColor(String jidLocalpart) {
    const colors = [
      Color(0xFF5B8FF9),
      Color(0xFF5AD8A6),
      Color(0xFF5D7092),
      Color(0xFFF6BD16),
      Color(0xFFE86452),
      Color(0xFF6DC8EC),
      Color(0xFF945FB9),
      Color(0xFFFF9845),
      Color(0xFF1E9493),
      Color(0xFF6F5EF9),
    ];
    final hash = jidLocalpart.hashCode.abs();
    return colors[hash % colors.length];
  }

  /// 清除指定群的缓存
  Future<void> clearCache(String groupBareJid) async {
    try {
      final cacheDir = await _ensureCacheDir();
      final safeFileName = _sanitizeFileName(groupBareJid);

      for (final size in GroupAvatarSize.values) {
        final file = File('${cacheDir.path}/${safeFileName}_${size.pixels}.png');
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (e) {
      debugPrint('GroupAvatarService: Failed to clear cache: $e');
    }
  }

  /// 清除所有缓存
  Future<void> clearAllCache() async {
    try {
      final cacheDir = await _ensureCacheDir();
      await cacheDir.delete(recursive: true);
      await cacheDir.create();
    } catch (e) {
      debugPrint('GroupAvatarService: Failed to clear all cache: $e');
    }
  }
}

/// 网格配置
class _GridConfig {
  const _GridConfig({required this.columns, required this.rows});
  final int columns;
  final int rows;
}
