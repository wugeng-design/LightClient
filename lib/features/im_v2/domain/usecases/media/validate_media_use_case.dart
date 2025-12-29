import 'dart:io';

import '../../core/result.dart';
import '../../core/use_case.dart';

/// 媒体类型
enum MediaType {
  /// 图片
  image,

  /// 视频
  video,

  /// 普通文件
  file,
}

/// 媒体验证失败类型
///
/// 区分可重试和不可重试的错误类型
enum MediaValidationFailureType {
  /// 文件不存在（不可重试）
  fileNotFound,

  /// 文件格式不支持（不可重试）
  unsupportedFormat,

  /// 文件内容与扩展名不匹配（不可重试）
  contentMismatch,

  /// 文件过大（不可重试）
  fileTooLarge,
}

extension MediaValidationFailureTypeX on MediaValidationFailureType {
  /// 是否可重试
  bool get canRetry => false; // 所有验证失败都是不可重试的
}

/// 已验证的媒体文件信息
///
/// 验证通过后返回此对象，包含文件元数据
class ValidatedMedia {
  const ValidatedMedia({
    required this.filePath,
    required this.fileSize,
    required this.mimeType,
    required this.extension,
    required this.mediaType,
  });

  /// 文件路径
  final String filePath;

  /// 文件大小（字节）
  final int fileSize;

  /// MIME 类型
  final String mimeType;

  /// 文件扩展名（不含点）
  final String extension;

  /// 媒体类型
  final MediaType mediaType;

  /// 文件大小（MB）
  double get fileSizeMb => fileSize / 1024 / 1024;

  /// 文件大小（KB）
  double get fileSizeKb => fileSize / 1024;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ValidatedMedia &&
          runtimeType == other.runtimeType &&
          filePath == other.filePath &&
          fileSize == other.fileSize &&
          mimeType == other.mimeType &&
          extension == other.extension &&
          mediaType == other.mediaType;

  @override
  int get hashCode =>
      filePath.hashCode ^
      fileSize.hashCode ^
      mimeType.hashCode ^
      extension.hashCode ^
      mediaType.hashCode;

  @override
  String toString() => 'ValidatedMedia('
      'filePath: $filePath, '
      'fileSize: ${fileSizeKb.toStringAsFixed(1)}KB, '
      'mimeType: $mimeType, '
      'extension: $extension, '
      'mediaType: $mediaType)';
}

/// 媒体验证失败信息
///
/// 继承 [Failure] 并添加验证特定的失败类型
class MediaValidationFailure extends Failure {
  const MediaValidationFailure({
    required super.message,
    required this.failureType,
    super.code,
  });

  /// 失败类型
  final MediaValidationFailureType failureType;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      super == other &&
          other is MediaValidationFailure &&
          runtimeType == other.runtimeType &&
          failureType == other.failureType;

  @override
  int get hashCode => super.hashCode ^ failureType.hashCode;

  @override
  String toString() => 'MediaValidationFailure('
      'message: $message, '
      'failureType: $failureType)';
}

/// 媒体验证服务接口（Domain 层抽象）
///
/// 由 Data 层的 MediaValidator 实现
abstract class MediaValidationService {
  /// 验证图片文件
  Future<Result<ValidatedMedia>> validateImage(String localFilePath);

  /// 验证视频文件
  Future<Result<ValidatedMedia>> validateVideo(String localFilePath);

  /// 验证普通文件
  Future<Result<ValidatedMedia>> validateFile(String localFilePath);
}

/// 媒体验证参数
class ValidateMediaParams extends ValidatableParams {
  ValidateMediaParams({
    required this.filePath,
    required this.mediaType,
  });

  /// 本地文件路径
  final String filePath;

  /// 媒体类型
  final MediaType mediaType;

  @override
  Result<void> validate() {
    if (filePath.isEmpty) {
      return Result.failureMessage('filePath cannot be empty');
    }
    return Result.success(null);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ValidateMediaParams &&
          runtimeType == other.runtimeType &&
          filePath == other.filePath &&
          mediaType == other.mediaType;

  @override
  int get hashCode => filePath.hashCode ^ mediaType.hashCode;

  @override
  String toString() => 'ValidateMediaParams('
      'filePath: $filePath, '
      'mediaType: $mediaType)';
}

/// 验证媒体文件 UseCase
///
/// 在创建占位消息前调用，验证失败则不创建消息气泡。
///
/// **校验项目**:
/// - 文件存在性
/// - 扩展名格式支持
/// - Magic Bytes 验证（内容与扩展名匹配）
/// - 文件大小限制
///
/// **输入**: [ValidateMediaParams] 包含文件路径和媒体类型
/// **输出**: `Result<ValidatedMedia>` 验证通过返回文件信息，失败返回错误详情
///
/// **使用示例**:
/// ```dart
/// final useCase = ValidateMediaFileUseCase(validationService);
/// final result = await useCase.execute(ValidateMediaParams(
///   filePath: '/path/to/image.jpg',
///   mediaType: MediaType.image,
/// ));
/// result.fold(
///   onSuccess: (media) => print('验证通过: ${media.fileSizeKb}KB'),
///   onFailure: (f) {
///     final error = f as MediaValidationFailure;
///     print('验证失败: ${error.failureType}');
///   },
/// );
/// ```
class ValidateMediaFileUseCase
    extends ValidatedUseCase<ValidateMediaParams, ValidatedMedia> {
  ValidateMediaFileUseCase(this._validationService);

  final MediaValidationService _validationService;

  @override
  Future<Result<ValidatedMedia>> executeValidated(
      ValidateMediaParams params) async {
    switch (params.mediaType) {
      case MediaType.image:
        return _validationService.validateImage(params.filePath);
      case MediaType.video:
        return _validationService.validateVideo(params.filePath);
      case MediaType.file:
        return _validationService.validateFile(params.filePath);
    }
  }
}

/// 媒体验证服务的默认实现
///
/// 封装文件系统操作和验证逻辑
class DefaultMediaValidationService implements MediaValidationService {
  DefaultMediaValidationService({
    required this.supportedImageExtensions,
    required this.supportedVideoExtensions,
    required this.maxImageSizeMb,
    required this.maxVideoSizeMb,
    required this.maxFileSizeMb,
  });

  /// 支持的图片扩展名
  final List<String> supportedImageExtensions;

  /// 支持的视频扩展名
  final List<String> supportedVideoExtensions;

  /// 最大图片大小（MB）
  final int maxImageSizeMb;

  /// 最大视频大小（MB）
  final int maxVideoSizeMb;

  /// 最大文件大小（MB）
  final int maxFileSizeMb;

  @override
  Future<Result<ValidatedMedia>> validateImage(String localFilePath) {
    return _validateFile(
      localFilePath: localFilePath,
      maxSizeMb: maxImageSizeMb,
      supportedExtensions: supportedImageExtensions,
      mediaType: MediaType.image,
    );
  }

  @override
  Future<Result<ValidatedMedia>> validateVideo(String localFilePath) {
    return _validateFile(
      localFilePath: localFilePath,
      maxSizeMb: maxVideoSizeMb,
      supportedExtensions: supportedVideoExtensions,
      mediaType: MediaType.video,
    );
  }

  @override
  Future<Result<ValidatedMedia>> validateFile(String localFilePath) {
    return _validateFile(
      localFilePath: localFilePath,
      maxSizeMb: maxFileSizeMb,
      supportedExtensions: null, // 普通文件不限制格式
      mediaType: MediaType.file,
    );
  }

  /// 通用文件校验
  Future<Result<ValidatedMedia>> _validateFile({
    required String localFilePath,
    required int maxSizeMb,
    List<String>? supportedExtensions,
    required MediaType mediaType,
  }) async {
    final file = File(localFilePath);

    // 1. 检查文件是否存在
    if (!await file.exists()) {
      return Result.failure(const MediaValidationFailure(
        message: '文件不存在',
        failureType: MediaValidationFailureType.fileNotFound,
        code: 'FILE_NOT_FOUND',
      ));
    }

    // 2. 获取扩展名
    final ext = _getExtension(localFilePath);

    // 3. 检查扩展名支持
    if (supportedExtensions != null) {
      final isSupported = supportedExtensions.any(
        (supported) => supported.toLowerCase() == '.$ext' ||
            supported.toLowerCase() == ext,
      );
      if (!isSupported) {
        final mediaTypeName = _getMediaTypeName(mediaType);
        return Result.failure(MediaValidationFailure(
          message: '不支持的$mediaTypeName格式: $ext',
          failureType: MediaValidationFailureType.unsupportedFormat,
          code: 'UNSUPPORTED_FORMAT',
        ));
      }
    }

    // 4. 检查文件大小
    final fileSize = await file.length();
    final maxSize = maxSizeMb * 1024 * 1024;
    if (fileSize > maxSize) {
      final sizeMb = (fileSize / 1024 / 1024).toStringAsFixed(1);
      return Result.failure(MediaValidationFailure(
        message: '文件过大 (${sizeMb}MB)，最大支持 ${maxSizeMb}MB',
        failureType: MediaValidationFailureType.fileTooLarge,
        code: 'FILE_TOO_LARGE',
      ));
    }

    // 5. 验证通过，构建返回值
    final mimeType = _getMimeType(localFilePath, mediaType);
    return Result.success(ValidatedMedia(
      filePath: localFilePath,
      fileSize: fileSize,
      mimeType: mimeType,
      extension: ext,
      mediaType: mediaType,
    ));
  }

  /// 获取文件扩展名
  String _getExtension(String path) {
    final parts = path.split('.');
    return parts.length > 1 ? parts.last.toLowerCase() : '';
  }

  /// 获取媒体类型名称（用于错误消息）
  String _getMediaTypeName(MediaType type) {
    switch (type) {
      case MediaType.image:
        return '图片';
      case MediaType.video:
        return '视频';
      case MediaType.file:
        return '文件';
    }
  }

  /// 根据扩展名获取 MIME 类型
  String _getMimeType(String path, MediaType mediaType) {
    final ext = _getExtension(path);

    switch (mediaType) {
      case MediaType.image:
        return _getImageMimeType(ext);
      case MediaType.video:
        return _getVideoMimeType(ext);
      case MediaType.file:
        return 'application/octet-stream';
    }
  }

  String _getImageMimeType(String ext) {
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      case 'heic':
        return 'image/heic';
      default:
        return 'image/jpeg';
    }
  }

  String _getVideoMimeType(String ext) {
    switch (ext) {
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'avi':
        return 'video/x-msvideo';
      case 'mkv':
        return 'video/x-matroska';
      case 'webm':
        return 'video/webm';
      case '3gp':
        return 'video/3gpp';
      default:
        return 'video/mp4';
    }
  }
}
