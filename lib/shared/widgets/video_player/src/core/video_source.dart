import '../../../../../core/core.dart';

/// 视频源抽象
///
/// 支持多种输入方式：
/// - [UrlVideoSource] - 直接 URL（MP4, WebM 等）
/// - [HlsVideoSource] - HLS 流（m3u8）
/// - [FileVideoSource] - 本地文件（离线播放）
/// - [LessonVideoSource] - 从 Lesson 解析（兼容录播课）
sealed class VideoSource {
  const VideoSource();

  /// 封面图 URL
  String? get coverUrl;

  /// 直接 URL
  const factory VideoSource.url(
    String url, {
    String? coverUrl,
  }) = UrlVideoSource;

  /// HLS 流
  const factory VideoSource.hls(
    String m3u8Url, {
    String? coverUrl,
  }) = HlsVideoSource;

  /// 本地文件
  const factory VideoSource.file(
    String filePath, {
    String? coverUrl,
  }) = FileVideoSource;

  /// 从 Lesson 解析
  const factory VideoSource.lesson(Lesson lesson) = LessonVideoSource;
}

/// 直接 URL 视频源
class UrlVideoSource extends VideoSource {
  const UrlVideoSource(this.url, {this.coverUrl});

  final String url;

  @override
  final String? coverUrl;

  @override
  String toString() => 'UrlVideoSource(url: $url)';
}

/// HLS 流视频源
class HlsVideoSource extends VideoSource {
  const HlsVideoSource(this.m3u8Url, {this.coverUrl});

  final String m3u8Url;

  @override
  final String? coverUrl;

  @override
  String toString() => 'HlsVideoSource(m3u8Url: $m3u8Url)';
}

/// 本地文件视频源
class FileVideoSource extends VideoSource {
  const FileVideoSource(this.filePath, {this.coverUrl});

  final String filePath;

  @override
  final String? coverUrl;

  /// 是否是有效的本地路径
  bool get isValid => filePath.isNotEmpty;

  @override
  String toString() => 'FileVideoSource(filePath: $filePath)';
}

/// 从 Lesson 解析的视频源
///
/// 需要通过 API 获取实际视频 URL 和封面，由 Controller 处理
class LessonVideoSource extends VideoSource {
  const LessonVideoSource(this.lesson);

  final Lesson lesson;

  /// 封面图需要从 VideoDto API 获取，初始为 null
  @override
  String? get coverUrl => null;

  /// 视频文件 MD5（用于获取视频 URL）
  String? get videoMd5 => lesson.videoFile?.md5;

  /// 是否有视频文件
  bool get hasVideo => videoMd5 != null && videoMd5!.isNotEmpty;

  @override
  String toString() => 'LessonVideoSource(lessonId: ${lesson.id})';
}
