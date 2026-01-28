/// 媒体消息附加信息
///
/// 用于图片、文件、音频、视频消息的元数据
class MessageMediaInfo {
  /// 文件URL（XEP-0363: HTTP File Upload）
  ///
  /// - 发送中：本地文件路径
  /// - 上传成功后：远程URL
  final String fileUrl;

  /// 本地文件路径（发送的媒体消息）
  ///
  /// 上传成功后保留原始本地路径，用于：
  /// - 优先从本地加载（服务器处理可能有延迟）
  /// - 本地文件不存在时回退到远程URL
  final String? localFilePath;

  /// 文件名（原始文件名）
  final String? fileName;

  /// 文件大小（字节）
  final int? fileSize;

  /// MIME类型（如：image/jpeg, application/pdf）
  final String? mimeType;

  /// 缩略图URL（可选，用于图片/视频预览）
  final String? thumbnailUrl;

  /// 本地缩略图路径（发送视频时生成的缩略图）
  ///
  /// 上传成功前用于 UI 显示缩略图
  /// 上传成功后 thumbnailUrl 有值，可忽略本字段
  final String? localThumbnailPath;

  /// 媒体宽度（像素，用于图片/视频）
  final int? mediaWidth;

  /// 媒体高度（像素，用于图片/视频）
  final int? mediaHeight;

  /// 媒体时长（用于音频/视频）
  ///
  /// ⚠️ 单位：毫秒（milliseconds）
  /// 与 VideoCompress.MediaInfo.duration 和 whixp SimsMedia.duration 保持一致
  final int? mediaDuration;

  /// 音频波形数据（用于音频可视化）
  /// 每个值范围 0.0-1.0，表示音频振幅
  final List<double>? audioWaveform;

  const MessageMediaInfo({
    required this.fileUrl,
    this.localFilePath,
    this.fileName,
    this.fileSize,
    this.mimeType,
    this.thumbnailUrl,
    this.localThumbnailPath,
    this.mediaWidth,
    this.mediaHeight,
    this.mediaDuration,
    this.audioWaveform,
  });

  MessageMediaInfo copyWith({
    String? fileUrl,
    String? localFilePath,
    String? fileName,
    int? fileSize,
    String? mimeType,
    String? thumbnailUrl,
    String? localThumbnailPath,
    int? mediaWidth,
    int? mediaHeight,
    int? mediaDuration,
    List<double>? audioWaveform,
  }) {
    return MessageMediaInfo(
      fileUrl: fileUrl ?? this.fileUrl,
      localFilePath: localFilePath ?? this.localFilePath,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      mimeType: mimeType ?? this.mimeType,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      localThumbnailPath: localThumbnailPath ?? this.localThumbnailPath,
      mediaWidth: mediaWidth ?? this.mediaWidth,
      mediaHeight: mediaHeight ?? this.mediaHeight,
      mediaDuration: mediaDuration ?? this.mediaDuration,
      audioWaveform: audioWaveform ?? this.audioWaveform,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'fileUrl': fileUrl,
      if (localFilePath != null) 'localFilePath': localFilePath,
      if (fileName != null) 'fileName': fileName,
      if (fileSize != null) 'fileSize': fileSize,
      if (mimeType != null) 'mimeType': mimeType,
      if (thumbnailUrl != null) 'thumbnailUrl': thumbnailUrl,
      if (localThumbnailPath != null) 'localThumbnailPath': localThumbnailPath,
      if (mediaWidth != null) 'mediaWidth': mediaWidth,
      if (mediaHeight != null) 'mediaHeight': mediaHeight,
      if (mediaDuration != null) 'mediaDuration': mediaDuration,
      if (audioWaveform != null) 'audioWaveform': audioWaveform,
    };
  }

  factory MessageMediaInfo.fromJson(Map<String, dynamic> json) {
    return MessageMediaInfo(
      fileUrl: json['fileUrl'] as String,
      localFilePath: json['localFilePath'] as String?,
      fileName: json['fileName'] as String?,
      fileSize: json['fileSize'] as int?,
      mimeType: json['mimeType'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      localThumbnailPath: json['localThumbnailPath'] as String?,
      mediaWidth: json['mediaWidth'] as int?,
      mediaHeight: json['mediaHeight'] as int?,
      mediaDuration: json['mediaDuration'] as int?,
      audioWaveform: (json['audioWaveform'] as List<dynamic>?)
          ?.map((e) => e as double)
          .toList(),
    );
  }
}
