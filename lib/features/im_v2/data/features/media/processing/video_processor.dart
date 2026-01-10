/// 视频处理服务
///
/// 提供视频元数据提取和缩略图生成功能
/// 用于发送视频消息前的预处理
///
/// 注意：不进行视频压缩，直接上传原视频
/// 大小限制由 ImConfig.maxVideoSizeMb 控制（默认 50MB）
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:video_compress/video_compress.dart';

import '../../../../core/logging/im_logger.dart';
import 'package:video_thumbnail/video_thumbnail.dart' as video_thumbnail;

import '../../../../core/utils/format_utils.dart';

/// 视频处理服务
///
/// 使用示例：
/// ```dart
/// // 获取视频元数据
/// final info = await VideoProcessor.getVideoInfo('/path/to/video.mp4');
///
/// // 生成缩略图
/// final thumbnail = await VideoProcessor.generateThumbnail('/path/to/video.mp4');
/// ```
class VideoProcessor {
  /// 获取视频元数据
  ///
  /// [videoPath] 视频文件路径
  /// 返回视频信息（尺寸、时长等），失败返回 null
  ///
  /// ⚠️ 重要：返回的 [MediaInfo.duration] 单位是**毫秒**（milliseconds）
  /// 使用时不要再乘 1000！
  static Future<MediaInfo?> getVideoInfo(String videoPath) async {
    if (kIsWeb) {
      imLogWarn('Web 平台不支持获取视频信息', tag: 'VideoProcessor');
      return null;
    }

    try {
      imLog('获取视频元数据', tag: 'VideoProcessor');

      final info = await VideoCompress.getMediaInfo(videoPath);

      // VideoCompress.getMediaInfo 返回 duration 单位是毫秒（milliseconds）
      imLogSuccess('元数据获取成功 时长: ${FormatUtils.formatDurationMs(info.duration?.toInt())} '
          '尺寸: ${info.width}x${info.height} 大小: ${FormatUtils.formatBytes(info.filesize ?? 0)}',
          tag: 'VideoProcessor');

      return info;
    } catch (e) {
      imLogError('获取视频信息异常', tag: 'VideoProcessor', error: e);
      return null;
    }
  }

  /// 生成视频缩略图（返回字节数据）
  ///
  /// [videoPath] 视频文件路径
  /// [maxWidth] 缩略图最大宽度
  /// [quality] 缩略图质量 (0-100)
  /// [timeMs] 截取时间点（毫秒）
  static Future<Uint8List?> generateThumbnail(
    String videoPath, {
    int maxWidth = 512,
    int quality = 75,
    int timeMs = 0,
  }) async {
    // video_thumbnail 仅支持 iOS 和 Android
    if (kIsWeb) {
      imLogWarn('Web 平台不支持视频缩略图生成', tag: 'VideoProcessor');
      return null;
    }

    // 检查桌面平台
    if (!kIsWeb &&
        (Platform.isMacOS || Platform.isWindows || Platform.isLinux)) {
      imLogWarn('桌面平台不支持视频缩略图生成', tag: 'VideoProcessor');
      return null;
    }

    try {
      imLog('生成视频缩略图', tag: 'VideoProcessor');

      final thumbnailData =
          await video_thumbnail.VideoThumbnail.thumbnailData(
        video: videoPath,
        imageFormat: video_thumbnail.ImageFormat.JPEG,
        maxWidth: maxWidth,
        quality: quality,
        timeMs: timeMs,
      );

      if (thumbnailData != null) {
        imLogSuccess('缩略图生成成功 (${FormatUtils.formatBytes(thumbnailData.length)})',
            tag: 'VideoProcessor');
        return thumbnailData;
      } else {
        imLogWarn('缩略图生成失败', tag: 'VideoProcessor');
        return null;
      }
    } catch (e) {
      imLogError('缩略图生成异常', tag: 'VideoProcessor', error: e);
      return null;
    }
  }

  /// 检查文件是否为视频
  static bool isVideoFile(String fileName) {
    final ext = fileName.toLowerCase().split('.').last;
    const videoExtensions = {
      'mp4', 'mov', 'avi', 'mkv', 'webm', 'flv', 'wmv', 'm4v',
      '3gp', 'ts', 'mts', 'm2ts', 'vob', 'ogv',
    };
    return videoExtensions.contains(ext);
  }

  /// 根据文件名获取视频 MIME 类型
  static String getMimeType(String fileName) {
    final ext = fileName.toLowerCase().split('.').last;
    const mimeTypes = {
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'avi': 'video/x-msvideo',
      'mkv': 'video/x-matroska',
      'webm': 'video/webm',
      'flv': 'video/x-flv',
      'wmv': 'video/x-ms-wmv',
      'm4v': 'video/x-m4v',
      '3gp': 'video/3gpp',
      'ts': 'video/mp2t',
      'ogv': 'video/ogg',
    };
    return mimeTypes[ext] ?? 'video/mp4';
  }

  /// 格式化时长
  ///
  /// 委托给 [FormatUtils.formatDuration]
  static String formatDuration(double? seconds) =>
      FormatUtils.formatDuration(seconds);
}
