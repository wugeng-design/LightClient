/// 媒体元数据服务
///
/// 提供视频/音频文件的元数据读取功能
/// 用于显示时长、分辨率等信息
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../../core/utils/format_utils.dart';
import '../../../../core/logging/im_logger.dart';

/// 媒体元数据
///
/// 包含视频或音频文件的基本信息
class MediaMetadata {
  /// 时长（毫秒）
  final int? durationMs;

  /// 视频宽度
  final int? width;

  /// 视频高度
  final int? height;

  /// 文件大小（字节）
  final int fileSize;

  /// MIME 类型
  final String mimeType;

  /// 比特率
  final int? bitrate;

  /// 采样率（音频）
  final int? sampleRate;

  /// 声道数（音频）
  final int? channels;

  const MediaMetadata({
    this.durationMs,
    this.width,
    this.height,
    required this.fileSize,
    required this.mimeType,
    this.bitrate,
    this.sampleRate,
    this.channels,
  });

  /// 格式化时长
  String get formattedDuration {
    if (durationMs == null) return '--:--';

    final seconds = durationMs! ~/ 1000;
    final minutes = seconds ~/ 60;
    final hours = minutes ~/ 60;

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${(minutes % 60).toString().padLeft(2, '0')}:'
          '${(seconds % 60).toString().padLeft(2, '0')}';
    }

    return '${minutes.toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
  }

  /// 是否为视频
  bool get isVideo => mimeType.startsWith('video/');

  /// 是否为音频
  bool get isAudio => mimeType.startsWith('audio/');

  /// 视频宽高比
  double? get aspectRatio {
    if (width == null || height == null || height == 0) return null;
    return width! / height!;
  }

  /// 分辨率描述
  String? get resolution {
    if (width == null || height == null) return null;
    return '${width}x$height';
  }

  @override
  String toString() {
    final parts = <String>[];
    if (isVideo) parts.add('Video');
    if (isAudio) parts.add('Audio');
    if (durationMs != null) parts.add(formattedDuration);
    if (resolution != null) parts.add(resolution!);
    parts.add(FormatUtils.formatBytes(fileSize));
    return parts.join(' | ');
  }
}

/// 媒体元数据读取器
///
/// 使用示例：
/// ```dart
/// final metadata = await MediaMetadataReader.readMetadata(videoFile);
/// print('时长: ${metadata.formattedDuration}');
/// print('分辨率: ${metadata.resolution}');
/// ```
class MediaMetadataReader {
  /// 读取媒体文件元数据
  ///
  /// 注意：完整实现需要依赖 ffmpeg_kit_flutter 或类似库
  /// 这里提供基础的文件信息读取
  static Future<MediaMetadata?> readMetadata(File file) async {
    if (kIsWeb) {
      imLogWarn('Web 平台支持有限', tag: 'MediaMetadata');
    }

    try {
      final fileName = file.path.split('/').last.toLowerCase();
      final mimeType = _getMimeType(fileName);
      final fileSize = await file.length();

      imLog('读取 $fileName', tag: 'MediaMetadata');

      return MediaMetadata(
        fileSize: fileSize,
        mimeType: mimeType,
        // 完整实现需要使用 ffmpeg_kit_flutter 或 video_compress
        // durationMs, width, height 等需要解析媒体文件
      );
    } catch (e) {
      imLogError('读取失败', tag: 'MediaMetadata', error: e);
      return null;
    }
  }

  /// 根据扩展名获取 MIME 类型
  static String _getMimeType(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();

    const videoMimes = {
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'avi': 'video/x-msvideo',
      'mkv': 'video/x-matroska',
      'webm': 'video/webm',
      'm4v': 'video/mp4',
      'flv': 'video/x-flv',
      'wmv': 'video/x-ms-wmv',
    };

    const audioMimes = {
      'mp3': 'audio/mpeg',
      'm4a': 'audio/mp4',
      'aac': 'audio/aac',
      'wav': 'audio/wav',
      'ogg': 'audio/ogg',
      'flac': 'audio/flac',
      'wma': 'audio/x-ms-wma',
    };

    return videoMimes[ext] ??
        audioMimes[ext] ??
        'application/octet-stream';
  }

  /// 检查是否为视频文件
  static bool isVideoFile(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    const videoExtensions = {'mp4', 'mov', 'avi', 'mkv', 'webm', 'm4v', 'flv', 'wmv'};
    return videoExtensions.contains(ext);
  }

  /// 检查是否为音频文件
  static bool isAudioFile(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    const audioExtensions = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'wma'};
    return audioExtensions.contains(ext);
  }

  /// 检查是否为媒体文件
  static bool isMediaFile(String fileName) {
    return isVideoFile(fileName) || isAudioFile(fileName);
  }
}

/// 视频缩略图配置
class VideoThumbnailConfig {
  /// 缩略图宽度
  final int width;

  /// 缩略图高度
  final int height;

  /// 抽取时间点（毫秒）
  final int timeMs;

  /// 压缩质量 (0-100)
  final int quality;

  const VideoThumbnailConfig({
    this.width = 320,
    this.height = 240,
    this.timeMs = 0,
    this.quality = 80,
  });

  /// 默认配置
  static const VideoThumbnailConfig defaultConfig = VideoThumbnailConfig();

  /// 高质量配置
  static const VideoThumbnailConfig highQuality = VideoThumbnailConfig(
    width: 640,
    height: 480,
    quality: 90,
  );
}
