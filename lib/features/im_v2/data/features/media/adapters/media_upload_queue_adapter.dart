/// MediaUploadQueue 适配器
///
/// 将 Data 层的 [MediaUploadQueue] 适配为 Domain 层的 [MediaUploadService] 接口。
///
/// **Clean Architecture 说明**:
/// - Domain 层定义接口 (MediaUploadService)
/// - Data 层提供实现 (MediaUploadQueue)
/// - 适配器桥接两者，转换返回类型和参数格式
library;

import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/media/upload_media_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/media/validate_media_use_case.dart' show MediaType;
import '../upload/media_upload_queue.dart';
import '../upload/upload_types.dart' as data_types;

/// MediaUploadQueue 到 MediaUploadService 的适配器
///
/// 将 [MediaUploadQueue] 的 [MediaUploadResult] 转换为
/// Domain 层需要的 [Result<MediaUploadedResult>]
class MediaUploadQueueAdapter implements MediaUploadService {
  MediaUploadQueueAdapter(this._queue);

  final MediaUploadQueue _queue;

  @override
  Future<Result<MediaUploadedResult>> uploadImage({
    required String messageId,
    required String localFilePath,
    UploadProgressCallback? onProgress,
  }) async {
    final result = await _queue.enqueueImage(
      messageId: messageId,
      localFilePath: localFilePath,
      onProgress: onProgress,
    );
    return _convertResult(result);
  }

  @override
  Future<Result<MediaUploadedResult>> uploadVideo({
    required String messageId,
    required String localFilePath,
    UploadProgressCallback? onProgress,
  }) async {
    final result = await _queue.enqueueVideo(
      messageId: messageId,
      localFilePath: localFilePath,
      onProgress: onProgress,
    );
    return _convertResult(result);
  }

  @override
  Future<Result<MediaUploadedResult>> uploadFile({
    required String messageId,
    required String localFilePath,
    required String mimeType,
    UploadProgressCallback? onProgress,
  }) async {
    final result = await _queue.enqueueFile(
      messageId: messageId,
      localFilePath: localFilePath,
      mimeType: mimeType,
      onProgress: onProgress,
    );
    return _convertResult(result);
  }

  @override
  Future<Result<MediaUploadedResult>> retry({
    required String messageId,
    required String localFilePath,
    required MediaType mediaType,
    String? mimeType,
    UploadProgressCallback? onProgress,
  }) async {
    // 将 Domain 层的 MediaType 转换为 Data 层的 contentType 字符串
    final contentType = _mediaTypeToContentType(mediaType);

    final result = await _queue.retry(
      messageId: messageId,
      localFilePath: localFilePath,
      contentType: contentType,
      mimeType: mimeType,
      onProgress: onProgress,
    );
    return _convertResult(result);
  }

  @override
  bool cancel(String messageId) {
    return _queue.cancel(messageId);
  }

  /// 将 Data 层的 MediaUploadResult 转换为 Domain 层的 Result<MediaUploadedResult>
  Result<MediaUploadedResult> _convertResult(data_types.MediaUploadResult result) {
    if (result.isSuccess) {
      return Result.success(MediaUploadedResult(
        messageId: result.messageId,
        remoteUrl: result.remoteUrl!,
        thumbnailUrl: result.thumbnailUrl,
      ));
    } else {
      return Result.failure(MediaUploadFailure(
        messageId: result.messageId,
        message: result.errorMessage ?? '上传失败',
        errorType: _convertErrorType(result.failureType),
        code: result.failureType?.name,
      ));
    }
  }

  /// 转换失败类型
  UploadErrorType _convertErrorType(data_types.UploadFailureType? type) {
    if (type == null) return UploadErrorType.unknown;

    switch (type) {
      case data_types.UploadFailureType.fileNotFound:
        return UploadErrorType.fileNotFound;
      case data_types.UploadFailureType.unsupportedFormat:
        return UploadErrorType.unsupportedFormat;
      case data_types.UploadFailureType.fileTooLarge:
        return UploadErrorType.fileTooLarge;
      case data_types.UploadFailureType.networkError:
        return UploadErrorType.networkError;
      case data_types.UploadFailureType.serverError:
        return UploadErrorType.serverError;
      case data_types.UploadFailureType.processingFailed:
        return UploadErrorType.processingFailed;
      case data_types.UploadFailureType.contentMismatch:
        // contentMismatch 在 Domain 层没有直接对应，归类为 unsupportedFormat
        return UploadErrorType.unsupportedFormat;
      case data_types.UploadFailureType.unknown:
        return UploadErrorType.unknown;
    }
  }

  /// 将 MediaType 枚举转换为 contentType 字符串
  String _mediaTypeToContentType(MediaType mediaType) {
    switch (mediaType) {
      case MediaType.image:
        return 'image';
      case MediaType.video:
        return 'video';
      case MediaType.file:
        return 'file';
    }
  }
}
