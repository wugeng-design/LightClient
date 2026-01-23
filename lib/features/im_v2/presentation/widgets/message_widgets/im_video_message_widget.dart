/// 视频消息渲染组件
///
/// Phase 19: 媒体消息支持
///
/// 功能：
/// - 视频封面预览（从 metadata.thumbnailUrl 读取）
/// - 播放按钮覆盖
/// - 时长显示（优先 metadata，其次从本地缓存获取）
/// - 点击跳转 AttachmentViewerPage 播放
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/logging/im_logger.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';

import 'package:arise_edx/shared/widgets/media/attachment_viewer_page.dart';
import '../../../data/features/media/processing/video_processor.dart';
import '../../theme/im_design_tokens.dart';
import '../../theme/message_styles.dart';

/// 视频消息 Widget
///
/// 用于替代 flutter_chat_ui 的默认 VideoMessage 渲染
///
/// 功能:
/// - 视频封面占位图
/// - 播放按钮覆盖
/// - 时长显示（优先 SIMS metadata，其次从本地缓存获取）
/// - 点击跳转 AttachmentViewerPage 播放
class ImVideoMessageWidget extends StatefulWidget {
  const ImVideoMessageWidget({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.conversationBareJid,
  });

  final chat_core.VideoMessage message;
  final bool isSentByMe;

  /// 会话 bareJid（用于按会话聚合元数据缓存）
  final String? conversationBareJid;

  @override
  State<ImVideoMessageWidget> createState() => _ImVideoMessageWidgetState();
}

class _ImVideoMessageWidgetState extends State<ImVideoMessageWidget> {
  /// 从本地缓存获取的时长（毫秒）
  int? _cachedDurationMs;
  bool _checkedCache = false;

  /// 从 metadata 获取缩略图 URL
  String? get _thumbnailUrl => widget.message.metadata?['thumbnailUrl'] as String?;

  /// 从 metadata 获取视频时长（毫秒）
  int? get _metadataDurationMs => widget.message.metadata?['duration'] as int?;

  /// 最终使用的时长（优先 metadata，其次缓存）
  int? get _durationMs => _metadataDurationMs ?? _cachedDurationMs;

  @override
  void initState() {
    super.initState();
    // 如果 metadata 没有时长，尝试从本地缓存获取
    if (_metadataDurationMs == null) {
      _tryGetDurationFromCache();
    }
  }

  /// 获取按会话聚合的元数据缓存文件路径
  Future<File> _getMetadataCacheFile() async {
    final cacheDir = await getTemporaryDirectory();
    // 按会话 bareJid 分组，没有时用 "unknown"
    final conversationBareJid = widget.conversationBareJid ?? 'unknown';
    // 用 hash 避免 JID 中的特殊字符问题
    final fileKey = md5.convert(utf8.encode(conversationBareJid)).toString().substring(0, 8);
    return File('${cacheDir.path}/video_metadata/$fileKey.json');
  }

  /// 从元数据缓存读取时长
  Future<int?> _readMetadataCache(String hash) async {
    try {
      final cacheFile = await _getMetadataCacheFile();
      if (await cacheFile.exists()) {
        final content = await cacheFile.readAsString();
        final data = jsonDecode(content) as Map<String, dynamic>;
        final entry = data[hash] as Map<String, dynamic>?;
        return entry?['durationMs'] as int?;
      }
    } catch (e) {
      imLogWarn('读取元数据缓存失败: $e', tag: 'VideoMessage');
    }
    return null;
  }

  /// 保存元数据到缓存
  Future<void> _writeMetadataCache(String hash, int durationMs) async {
    try {
      final cacheFile = await _getMetadataCacheFile();
      await cacheFile.parent.create(recursive: true);

      Map<String, dynamic> data = {};

      // 读取现有数据
      if (await cacheFile.exists()) {
        final content = await cacheFile.readAsString();
        data = jsonDecode(content) as Map<String, dynamic>;
      }

      // 添加新条目
      data[hash] = {
        'durationMs': durationMs,
        'cachedAt': DateTime.now().toIso8601String(),
      };

      // 写回文件
      await cacheFile.writeAsString(jsonEncode(data));
      imLog('元数据已缓存到会话 ${widget.conversationBareJid}', tag: 'VideoMessage');
    } catch (e) {
      imLogWarn('保存元数据缓存失败: $e', tag: 'VideoMessage');
    }
  }

  /// 尝试从本地缓存获取视频时长
  Future<void> _tryGetDurationFromCache() async {
    if (_checkedCache) return;
    _checkedCache = true;

    final videoUrl = widget.message.source;
    if (videoUrl.isEmpty) return;

    final hash = md5.convert(utf8.encode(videoUrl)).toString();

    try {
      // 1. 优先从元数据缓存读取（快速）
      final cachedDuration = await _readMetadataCache(hash);
      if (cachedDuration != null && mounted) {
        setState(() {
          _cachedDurationMs = cachedDuration;
        });
        imLog('从元数据缓存获取时长 ${cachedDuration}ms', tag: 'VideoMessage');
        return;
      }

      // 2. 如果有视频文件缓存，从视频获取并保存元数据
      final cacheDir = await getTemporaryDirectory();
      final ext = videoUrl.split('.').last.split('?').first;
      final localPath = '${cacheDir.path}/video_cache/video_$hash.$ext';
      final file = File(localPath);

      if (await file.exists()) {
        imLog('从视频文件获取时长', tag: 'VideoMessage');
        final info = await VideoProcessor.getVideoInfo(localPath);
        if (info != null && info.duration != null && mounted) {
          // ⚠️ VideoCompress 返回的 duration 已经是毫秒，不要再乘 1000！
          final durationMs = info.duration!.toInt();
          setState(() {
            _cachedDurationMs = durationMs;
          });
          // 保存到元数据缓存，下次直接读取
          await _writeMetadataCache(hash, durationMs);
          imLog('视频时长 ${durationMs}ms', tag: 'VideoMessage');
        }
      }
    } catch (e) {
      imLogWarn('获取缓存时长失败: $e', tag: 'VideoMessage');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 计算尺寸
    final width = widget.message.width ?? 200;
    final height = widget.message.height ?? 150;
    final aspectRatio = width / height;

    return GestureDetector(
      onTap: () => _onTap(context),
      child: Container(
        constraints: const BoxConstraints(
          maxWidth: 240,
          maxHeight: 320,
        ),
        child: AspectRatio(
          aspectRatio: aspectRatio.clamp(0.5, 2.0),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surfaceVariant,
              borderRadius: widget.isSentByMe
                  ? MessageStyles.bubbleRadiusSent
                  : MessageStyles.bubbleRadiusReceived,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 封面图（优先使用缩略图，否则显示占位符）
                _buildThumbnail(colors),
                // 播放按钮
                _buildPlayButton(colors),
                // 时长标签
                if (_durationMs != null || widget.message.text != null)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: _buildDurationLabel(colors),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 视频缩略图最大尺寸
  static const int _thumbnailMaxSize = 400;

  /// 构建缩略图（优先网络图片，否则占位符）
  Widget _buildThumbnail(ImColorScheme colors) {
    if (_thumbnailUrl != null && _thumbnailUrl!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CachedNetworkImage(
          imageUrl: _thumbnailUrl!,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          // 磁盘缓存：存储压缩后的缩略图（性能优化）
          maxWidthDiskCache: _thumbnailMaxSize,
          maxHeightDiskCache: _thumbnailMaxSize,
          // 内存缓存：进一步限制内存占用
          memCacheWidth: _thumbnailMaxSize,
          memCacheHeight: _thumbnailMaxSize,
          placeholder: (context, url) => _buildThumbnailPlaceholder(colors),
          errorWidget: (context, url, error) => _buildThumbnailPlaceholder(colors),
        ),
      );
    }
    return _buildThumbnailPlaceholder(colors);
  }

  Widget _buildThumbnailPlaceholder(ImColorScheme colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Icon(
          Icons.videocam_outlined,
          size: 48,
          color: colors.textTertiary,
        ),
      ),
    );
  }

  Widget _buildPlayButton(ImColorScheme colors) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.play_arrow,
        color: Colors.white,
        size: 32,
      ),
    );
  }

  Widget _buildDurationLabel(ImColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        _formatDuration(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
        ),
      ),
    );
  }

  /// 格式化时长
  String _formatDuration() {
    // 优先使用 metadata 中的时长（毫秒）
    if (_durationMs != null && _durationMs! > 0) {
      final seconds = (_durationMs! / 1000).round();
      final minutes = seconds ~/ 60;
      final remainingSeconds = seconds % 60;
      return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
    }

    // 兼容：text 字段可能包含时长信息
    if (widget.message.text != null && widget.message.text!.isNotEmpty) {
      return widget.message.text!;
    }
    return '';
  }

  void _onTap(BuildContext context) {
    // 获取文件名
    final filename = widget.message.name ?? 'video.mp4';

    // 从 metadata 获取本地文件路径和远程 URL
    final localFilePath = widget.message.metadata?['localFilePath'] as String?;
    final fileUrl = widget.message.metadata?['fileUrl'] as String?;

    // URL 优先级：metadata.fileUrl（远程）> source（可能是本地路径）
    // 确保 url 参数是远程 URL，用于本地文件不存在时的回退
    final effectiveUrl = (fileUrl?.isNotEmpty == true) ? fileUrl! : widget.message.source;

    // 跳转到视频播放页面
    // 注：IM 消息暂不使用 MD5 转换，待验证后再启用
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AttachmentViewerPage(
          url: effectiveUrl,
          filename: filename,
          fileSize: widget.message.size,
          localFilePath: localFilePath,
          messageId: widget.message.id, // 用于清理数据库中不存在的本地文件路径
        ),
      ),
    );
  }
}
