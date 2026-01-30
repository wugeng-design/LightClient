/// 群头像合成服务
///
/// 职责：
/// - 下载成员头像
/// - 使用 Canvas 合成九宫格图像
/// - 在 Isolate 中执行合成（避免阻塞 UI）
/// - 缓存合成结果
///
/// 缓存策略：
/// - 目录结构：im_group_avatars/{groupJid}/{hash}_{size}.png
/// - hash = 成员JID列表的MD5（排序后）
/// - 成员变化时，hash变化，自动生成新缓存
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/group_avatar_layout.dart';

/// 成员头像信息
class MemberAvatarInfo {
  const MemberAvatarInfo({
    required this.memberJid,
    required this.avatarUrl,
    required this.nickname,
  });

  final String memberJid;
  final String? avatarUrl;
  final String nickname;
}

/// 合成参数（传递给 Isolate）
class _ComposeParams {
  const _ComposeParams({
    required this.memberImages,
    required this.placeholderColors,
    required this.placeholderTexts,
    required this.canvasSize,
    required this.layout,
  });

  /// 成员头像图片数据（null 表示使用占位符）
  final List<Uint8List?> memberImages;

  /// 占位符背景色
  final List<int> placeholderColors;

  /// 占位符文字
  final List<String> placeholderTexts;

  /// 画布大小
  final double canvasSize;

  /// 布局信息（序列化后传递）
  final Map<String, dynamic> layout;
}

/// 群头像合成服务
class GroupAvatarComposer {
  GroupAvatarComposer._();

  static final GroupAvatarComposer instance = GroupAvatarComposer._();

  /// 缓存根目录名
  static const String _cacheDir = 'im_group_avatars';

  /// 正在合成的任务（避免重复合成）
  final Map<String, Future<String?>> _composingTasks = {};

  /// 预定义的占位符颜色
  static const List<ui.Color> _placeholderColors = [
    ui.Color(0xFF5B8FF9), // 蓝色
    ui.Color(0xFF5AD8A6), // 青色
    ui.Color(0xFF5D7092), // 灰蓝
    ui.Color(0xFFF6BD16), // 黄色
    ui.Color(0xFFE86452), // 红色
    ui.Color(0xFF6DC8EC), // 浅蓝
    ui.Color(0xFF945FB9), // 紫色
    ui.Color(0xFFFF9845), // 橙色
    ui.Color(0xFF1E9493), // 深青
    ui.Color(0xFF6F5EF9), // 深紫
  ];

  /// 合成群头像
  ///
  /// [groupBareJid] 群组 JID
  /// [members] 成员头像信息列表（最多取前9个）
  /// [size] 输出图片尺寸（像素）
  ///
  /// 返回合成后的图片文件路径，失败返回 null
  Future<String?> compose({
    required String groupBareJid,
    required List<MemberAvatarInfo> members,
    required int size,
  }) async {
    // 最多取9个成员
    final effectiveMembers = members.take(9).toList();
    if (effectiveMembers.isEmpty) return null;

    // 计算缓存键（基于成员JID列表的hash）
    final cacheKey = _computeCacheKey(effectiveMembers);

    // 1. 检查缓存
    final cachedPath = await _getCachedPath(groupBareJid, cacheKey, size);
    if (cachedPath != null && await File(cachedPath).exists()) {
      return cachedPath;
    }

    // 2. 检查是否正在合成
    final taskKey = '${groupBareJid}_${cacheKey}_$size';
    if (_composingTasks.containsKey(taskKey)) {
      return _composingTasks[taskKey];
    }

    // 3. 创建合成任务
    final task = _doCompose(
      groupBareJid: groupBareJid,
      members: effectiveMembers,
      size: size,
      cacheKey: cacheKey,
    );
    _composingTasks[taskKey] = task;

    try {
      return await task;
    } finally {
      _composingTasks.remove(taskKey);
    }
  }

  /// 执行合成
  Future<String?> _doCompose({
    required String groupBareJid,
    required List<MemberAvatarInfo> members,
    required int size,
    required String cacheKey,
  }) async {
    try {
      // 1. 并行下载所有成员头像
      final imageDataList = await Future.wait(
        members.map((m) => _downloadAvatar(m.avatarUrl)),
      );

      // 2. 准备占位符数据
      final placeholderColors =
          members.map((m) => _getPlaceholderColor(m.memberJid).toARGB32()).toList();

      final placeholderTexts = members.map((m) {
        if (m.nickname.isEmpty) return '?';
        // 使用 runes 安全获取第一个 Unicode 字符
        final firstRune = m.nickname.runes.first;
        return String.fromCharCode(firstRune).toUpperCase();
      }).toList();

      // 3. 计算布局
      final layout = GroupAvatarLayout.calculate(
        memberCount: members.length,
        canvasSize: size.toDouble(),
      );

      // 4. 在主线程合成图像（ui.Canvas 不支持 Isolate）
      final composedData = await _composeImage(
        _ComposeParams(
          memberImages: imageDataList,
          placeholderColors: placeholderColors,
          placeholderTexts: placeholderTexts,
          canvasSize: size.toDouble(),
          layout: layout.toMap(),
        ),
      );

      if (composedData == null) return null;

      // 5. 保存到缓存
      final filePath = await _saveToCacheFile(groupBareJid, cacheKey, size, composedData);
      return filePath;
    } catch (e) {
      debugPrint('GroupAvatarComposer: Compose failed: $e');
      return null;
    }
  }

  /// 合成图像（主线程执行）
  Future<Uint8List?> _composeImage(_ComposeParams params) async {
    try {
      final canvasSize = params.canvasSize;
      final slots = (params.layout['slots'] as List).map((s) {
        return AvatarSlot.fromMap(Map<String, dynamic>.from(s as Map));
      }).toList();

      final backgroundColor = ui.Color(params.layout['backgroundColor'] as int);

      // 创建画布
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);

      // 绘制背景
      final bgPaint = ui.Paint()..color = backgroundColor;
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, canvasSize, canvasSize),
        bgPaint,
      );

      // 绘制每个头像槽位
      for (int i = 0; i < slots.length && i < params.memberImages.length; i++) {
        final slot = slots[i];
        final imageData = params.memberImages[i];

        // 保存画布状态
        canvas.save();

        // 裁剪为正圆形（与外层 ClipOval 保持一致）
        final center = slot.rect.center;
        final radius = slot.rect.width / 2;
        canvas.clipPath(ui.Path()..addOval(
          ui.Rect.fromCircle(center: center, radius: radius),
        ));

        if (imageData != null) {
          // 绘制头像图片
          try {
            final codec = await ui.instantiateImageCodec(imageData);
            final frame = await codec.getNextFrame();
            final image = frame.image;

            // 缩放绘制
            canvas.drawImageRect(
              image,
              ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
              slot.rect,
              ui.Paint()..filterQuality = ui.FilterQuality.medium,
            );

            image.dispose();
          } catch (e) {
            // 图片解码失败，绘制占位符
            _drawPlaceholder(
              canvas,
              slot,
              ui.Color(params.placeholderColors[i]),
              params.placeholderTexts[i],
            );
          }
        } else {
          // 绘制占位符
          _drawPlaceholder(
            canvas,
            slot,
            ui.Color(params.placeholderColors[i]),
            params.placeholderTexts[i],
          );
        }

        // 恢复画布状态
        canvas.restore();
      }

      // 生成图像
      final picture = recorder.endRecording();
      final image = await picture.toImage(canvasSize.toInt(), canvasSize.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

      image.dispose();

      return byteData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('GroupAvatarComposer._composeImage error: $e');
      return null;
    }
  }

  /// 绘制占位符
  void _drawPlaceholder(
    ui.Canvas canvas,
    AvatarSlot slot,
    ui.Color backgroundColor,
    String text,
  ) {
    // 背景
    canvas.drawRect(slot.rect, ui.Paint()..color = backgroundColor);

    // 文字
    final textStyle = ui.TextStyle(
      color: const ui.Color(0xFFFFFFFF),
      fontSize: slot.rect.width * 0.4,
      fontWeight: ui.FontWeight.w500,
    );
    final paragraphBuilder = ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: ui.TextAlign.center,
    ))
      ..pushStyle(textStyle)
      ..addText(text);

    final paragraph = paragraphBuilder.build()
      ..layout(ui.ParagraphConstraints(width: slot.rect.width));

    final textX = slot.rect.left;
    final textY = slot.rect.top + (slot.rect.height - paragraph.height) / 2;
    canvas.drawParagraph(paragraph, ui.Offset(textX, textY));
  }

  /// 下载单个头像
  Future<Uint8List?> _downloadAvatar(String? url) async {
    if (url == null || url.isEmpty) return null;

    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return response.bodyBytes;
      }
    } catch (e) {
      debugPrint('GroupAvatarComposer: Download avatar failed: $e');
    }
    return null;
  }

  /// 计算缓存键
  String _computeCacheKey(List<MemberAvatarInfo> members) {
    // 使用成员JID排序后的列表生成hash
    // 这样成员顺序变化不会导致重新合成
    final jids = members.map((m) => m.memberJid).toList()..sort();
    final content = jids.join(',');
    final hash = md5.convert(utf8.encode(content)).toString().substring(0, 8);
    return hash;
  }

  /// 获取缓存文件路径
  Future<String?> _getCachedPath(String groupBareJid, String cacheKey, int size) async {
    final dir = await _ensureGroupDir(groupBareJid);
    final path = '${dir.path}/${cacheKey}_$size.png';
    if (await File(path).exists()) {
      return path;
    }
    return null;
  }

  /// 保存到缓存文件
  Future<String> _saveToCacheFile(
    String groupBareJid,
    String cacheKey,
    int size,
    Uint8List data,
  ) async {
    final dir = await _ensureGroupDir(groupBareJid);
    final path = '${dir.path}/${cacheKey}_$size.png';
    final file = File(path);
    await file.writeAsBytes(data);
    debugPrint('GroupAvatarComposer: Saved group avatar at $path');
    return path;
  }

  /// 确保群组缓存目录存在
  Future<Directory> _ensureGroupDir(String groupBareJid) async {
    final appDir = await getApplicationDocumentsDirectory();
    final safeName = _sanitizeFileName(groupBareJid);
    final dir = Directory('${appDir.path}/$_cacheDir/$safeName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 获取最近缓存的群头像（用于 loading 时快速显示）
  ///
  /// 当成员列表还在加载时，可以先显示上一次缓存的头像避免闪烁
  /// 优先返回指定 size 的缓存，找不到时返回任意尺寸的最新缓存
  Future<String?> getLatestCachedAvatar(String groupBareJid, int size) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final safeName = _sanitizeFileName(groupBareJid);
      final dir = Directory('${appDir.path}/$_cacheDir/$safeName');

      if (!await dir.exists()) return null;

      // 获取所有 png 缓存文件
      final allFiles = await dir
          .list()
          .where((f) => f is File && f.path.endsWith('.png'))
          .cast<File>()
          .toList();

      if (allFiles.isEmpty) return null;

      // 1. 优先查找指定 size 的缓存
      final exactSizeFiles = allFiles
          .where((f) => f.path.endsWith('_$size.png'))
          .toList();

      if (exactSizeFiles.isNotEmpty) {
        // 按修改时间排序，取最新的
        exactSizeFiles.sort((a, b) {
          final aStat = a.statSync();
          final bStat = b.statSync();
          return bStat.modified.compareTo(aStat.modified);
        });
        return exactSizeFiles.first.path;
      }

      // 2. 找不到指定 size，返回任意尺寸的最新缓存（会被 Image.file 缩放）
      allFiles.sort((a, b) {
        final aStat = a.statSync();
        final bStat = b.statSync();
        return bStat.modified.compareTo(aStat.modified);
      });

      return allFiles.first.path;
    } catch (e) {
      debugPrint('GroupAvatarComposer: getLatestCachedAvatar failed: $e');
      return null;
    }
  }

  /// 清除群组头像缓存
  Future<void> clearGroupCache(String groupBareJid) async {
    try {
      final dir = await _ensureGroupDir(groupBareJid);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('GroupAvatarComposer: Clear cache failed: $e');
    }
  }

  /// 清除所有群头像缓存
  Future<void> clearAllCache() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final rootDir = Directory('${appDir.path}/$_cacheDir');
      if (await rootDir.exists()) {
        await rootDir.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('GroupAvatarComposer: Clear all cache failed: $e');
    }
  }

  /// 文件名安全转换
  String _sanitizeFileName(String bareJid) {
    return bareJid
        .replaceAll('@', '_at_')
        .replaceAll('/', '_')
        .replaceAll(':', '_')
        .replaceAll('.', '_');
  }

  /// 根据JID生成固定的占位符颜色
  ui.Color _getPlaceholderColor(String jid) {
    final hash = jid.hashCode.abs();
    return _placeholderColors[hash % _placeholderColors.length];
  }
}
