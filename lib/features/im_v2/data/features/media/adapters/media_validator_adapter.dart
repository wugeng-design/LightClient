/// MediaValidator 适配器
///
/// 将 Data 层的 [MediaValidator] 适配为 Domain 层的 [MediaValidationService] 接口。
///
/// **Clean Architecture 说明**:
/// - Domain 层定义接口 (MediaValidationService)
/// - Data 层提供实现 (MediaValidator)
/// - 适配器桥接两者，避免直接修改现有代码
library;

import 'dart:io';

import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/media/validate_media_use_case.dart';
import '../upload/media_validator.dart';
import '../upload/upload_types.dart' as data_types;

/// MediaValidator 到 MediaValidationService 的适配器
///
/// 将 [MediaValidator] 的返回值 [MediaValidationResult] 转换为
/// Domain 层需要的 [Result<ValidatedMedia>]
class MediaValidatorAdapter implements MediaValidationService {
  MediaValidatorAdapter(this._validator);

  final MediaValidator _validator;

  @override
  Future<Result<ValidatedMedia>> validateImage(String localFilePath) async {
    final result = await _validator.validateImage(localFilePath);
    return _convertResult(result, localFilePath, MediaType.image);
  }

  @override
  Future<Result<ValidatedMedia>> validateVideo(String localFilePath) async {
    final result = await _validator.validateVideo(localFilePath);
    return _convertResult(result, localFilePath, MediaType.video);
  }

  @override
  Future<Result<ValidatedMedia>> validateFile(String localFilePath) async {
    final result = await _validator.validateFile(localFilePath);
    return _convertResult(result, localFilePath, MediaType.file);
  }

  /// 将 Data 层的 MediaValidationResult 转换为 Domain 层的 Result<ValidatedMedia>
  Future<Result<ValidatedMedia>> _convertResult(
    data_types.MediaValidationResult result,
    String localFilePath,
    MediaType mediaType,
  ) async {
    if (result.isValid) {
      // 验证成功，需要获取文件元信息
      final file = File(localFilePath);
      final fileSize = await file.length();
      final extension = _getExtension(localFilePath);
      final mimeType = _getMimeType(extension, mediaType);

      return Result.success(ValidatedMedia(
        filePath: localFilePath,
        fileSize: fileSize,
        mimeType: mimeType,
        extension: extension,
        mediaType: mediaType,
      ));
    } else {
      // 验证失败，转换错误类型
      return Result.failure(MediaValidationFailure(
        message: result.errorMessage ?? '验证失败',
        failureType: _convertFailureType(result.failureType),
        code: result.failureType?.name,
      ));
    }
  }

  /// 转换失败类型
  MediaValidationFailureType _convertFailureType(
      data_types.UploadFailureType? type) {
    if (type == null) return MediaValidationFailureType.fileNotFound;

    switch (type) {
      case data_types.UploadFailureType.fileNotFound:
        return MediaValidationFailureType.fileNotFound;
      case data_types.UploadFailureType.unsupportedFormat:
        return MediaValidationFailureType.unsupportedFormat;
      case data_types.UploadFailureType.contentMismatch:
        return MediaValidationFailureType.contentMismatch;
      case data_types.UploadFailureType.fileTooLarge:
        return MediaValidationFailureType.fileTooLarge;
      default:
        // 网络错误等其他类型在验证阶段不应出现
        return MediaValidationFailureType.fileNotFound;
    }
  }

  /// 获取文件扩展名
  String _getExtension(String path) {
    final parts = path.split('.');
    return parts.length > 1 ? parts.last.toLowerCase() : '';
  }

  /// 根据扩展名获取 MIME 类型
  String _getMimeType(String extension, MediaType mediaType) {
    switch (mediaType) {
      case MediaType.image:
        return _getImageMimeType(extension);
      case MediaType.video:
        return _getVideoMimeType(extension);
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
