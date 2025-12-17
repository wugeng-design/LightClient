import 'package:json_annotation/json_annotation.dart';

part 'video_dto.g.dart';

/// 视频输出流信息 DTO
@JsonSerializable()
class VideoOutputDto {
  const VideoOutputDto({
    required this.profileName,
    required this.url,
    required this.format,
    required this.resolution,
    required this.bitrate,
    required this.duration,
    required this.fileSize,
  });

  final String profileName; // 流畅/标清/高清/超清
  final String url;
  final String format; // mp4, etc.
  final String resolution; // 640x480, 1280x720, etc.
  final int bitrate; // kbps
  final double duration; // 秒
  final int fileSize; // 字节

  factory VideoOutputDto.fromJson(Map<String, dynamic> json) =>
      _$VideoOutputDtoFromJson(json);

  Map<String, dynamic> toJson() => _$VideoOutputDtoToJson(this);
}

/// 视频 DTO
@JsonSerializable()
class VideoDto {
  const VideoDto({
    required this.videoId,
    required this.title,
    required this.coverUrl,
    required this.duration,
    required this.status,
    required this.createdAt,
    this.outputs,
  });

  final String videoId;
  final String title;
  final String coverUrl;
  final double duration; // 视频总时长（秒）
  final String status; // completed, processing, failed, etc.
  final String createdAt; // ISO 8601 格式
  final List<VideoOutputDto>? outputs; // 转码输出列表

  factory VideoDto.fromJson(Map<String, dynamic> json) =>
      _$VideoDtoFromJson(json);

  Map<String, dynamic> toJson() => _$VideoDtoToJson(this);
}
