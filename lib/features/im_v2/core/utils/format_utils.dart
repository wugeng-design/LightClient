/// 格式化工具函数
///
/// 提供字节大小、时长等通用格式化功能
/// 统一提取自 services/video_processor, audio_processor, upload/chunked_uploader 等
library;

/// 格式化工具类
///
/// 使用示例：
/// ```dart
/// // 格式化字节
/// FormatUtils.formatBytes(1024 * 1024);  // "1.0 MB"
///
/// // 格式化时长
/// FormatUtils.formatDuration(125.5);  // "02:05"
/// ```
class FormatUtils {
  const FormatUtils._();

  /// 格式化字节大小为可读字符串
  ///
  /// [bytes] 字节数
  /// 返回格式化后的字符串，如 "1.5 MB"
  ///
  /// 示例:
  /// - 512 → "512 B"
  /// - 1024 → "1.0 KB"
  /// - 1048576 → "1.0 MB"
  /// - 1073741824 → "1.0 GB"
  static String formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
  }

  /// 格式化秒数为时长字符串
  ///
  /// [seconds] 秒数（可为 null）
  /// 返回格式化后的字符串，如 "02:05" 或 "01:02:05"
  ///
  /// 示例:
  /// - null → "--:--"
  /// - 65.5 → "01:05"
  /// - 3665.0 → "01:01:05"
  static String formatDuration(double? seconds) {
    if (seconds == null) return '--:--';

    final totalSeconds = seconds.toInt();
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final secs = totalSeconds % 60;

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  /// 格式化毫秒为时长字符串
  ///
  /// [milliseconds] 毫秒数（可为 null）
  /// 返回格式化后的字符串
  static String formatDurationMs(int? milliseconds) {
    if (milliseconds == null) return '--:--';
    return formatDuration(milliseconds / 1000.0);
  }
}
