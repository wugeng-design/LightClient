import '../../core/result.dart';
import '../../core/use_case.dart';
import 'validate_media_use_case.dart';

/// 上传失败类型
///
/// 区分可重试和不可重试的错误
enum UploadErrorType {
  /// 文件不存在（不可重试）
  fileNotFound,

  /// 格式不支持（不可重试）
  unsupportedFormat,

  /// 文件过大（不可重试）
  fileTooLarge,

  /// 网络错误（可重试）
  networkError,

  /// 服务器错误（可重试）
  serverError,

  /// 处理失败（可重试）
  processingFailed,

  /// 已取消
  cancelled,

  /// 未知错误
  unknown,
}

extension UploadErrorTypeX on UploadErrorType {
  /// 是否可重试
  bool get canRetry {
    switch (this) {
      case UploadErrorType.networkError:
      case UploadErrorType.serverError:
      case UploadErrorType.processingFailed:
        return true;
      case UploadErrorType.fileNotFound:
      case UploadErrorType.unsupportedFormat:
      case UploadErrorType.fileTooLarge:
      case UploadErrorType.cancelled:
      case UploadErrorType.unknown:
        return false;
    }
  }
}

/// 媒体上传结果
class MediaUploadedResult {
  const MediaUploadedResult({
    required this.messageId,
    required this.remoteUrl,
    this.thumbnailUrl,
  });

  /// 消息 ID
  final String messageId;

  /// 远程文件 URL
  final String remoteUrl;

  /// 缩略图 URL（可选）
  final String? thumbnailUrl;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MediaUploadedResult &&
          runtimeType == other.runtimeType &&
          messageId == other.messageId &&
          remoteUrl == other.remoteUrl &&
          thumbnailUrl == other.thumbnailUrl;

  @override
  int get hashCode =>
      messageId.hashCode ^ remoteUrl.hashCode ^ thumbnailUrl.hashCode;

  @override
  String toString() => 'MediaUploadedResult('
      'messageId: $messageId, '
      'remoteUrl: $remoteUrl, '
      'thumbnailUrl: $thumbnailUrl)';
}

/// 媒体上传失败信息
class MediaUploadFailure extends Failure {
  const MediaUploadFailure({
    required super.message,
    required this.messageId,
    required this.errorType,
    super.code,
  });

  /// 消息 ID
  final String messageId;

  /// 错误类型
  final UploadErrorType errorType;

  /// 是否可重试
  bool get canRetry => errorType.canRetry;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      super == other &&
          other is MediaUploadFailure &&
          runtimeType == other.runtimeType &&
          messageId == other.messageId &&
          errorType == other.errorType;

  @override
  int get hashCode => super.hashCode ^ messageId.hashCode ^ errorType.hashCode;

  @override
  String toString() => 'MediaUploadFailure('
      'messageId: $messageId, '
      'message: $message, '
      'errorType: $errorType, '
      'canRetry: $canRetry)';
}

/// 进度回调类型
typedef UploadProgressCallback = void Function(double progress);

/// 媒体上传服务接口（Domain 层抽象）
///
/// 由 Data 层的 MediaUploadQueue 实现
abstract class MediaUploadService {
  /// 上传图片
  Future<Result<MediaUploadedResult>> uploadImage({
    required String messageId,
    required String localFilePath,
    UploadProgressCallback? onProgress,
  });

  /// 上传视频
  Future<Result<MediaUploadedResult>> uploadVideo({
    required String messageId,
    required String localFilePath,
    UploadProgressCallback? onProgress,
  });

  /// 上传普通文件
  Future<Result<MediaUploadedResult>> uploadFile({
    required String messageId,
    required String localFilePath,
    required String mimeType,
    UploadProgressCallback? onProgress,
  });

  /// 重试上传
  Future<Result<MediaUploadedResult>> retry({
    required String messageId,
    required String localFilePath,
    required MediaType mediaType,
    String? mimeType,
    UploadProgressCallback? onProgress,
  });

  /// 取消上传
  bool cancel(String messageId);
}

/// 上传媒体参数
class UploadMediaParams extends ValidatableParams {
  UploadMediaParams({
    required this.messageId,
    required this.localFilePath,
    required this.mediaType,
    this.mimeType,
    this.onProgress,
  });

  /// 消息 ID（客户端生成的 UUID）
  final String messageId;

  /// 本地文件路径
  final String localFilePath;

  /// 媒体类型
  final MediaType mediaType;

  /// MIME 类型（仅 file 类型需要）
  final String? mimeType;

  /// 进度回调
  final UploadProgressCallback? onProgress;

  @override
  Result<void> validate() {
    if (messageId.isEmpty) {
      return Result.failureMessage('messageId cannot be empty');
    }
    if (localFilePath.isEmpty) {
      return Result.failureMessage('localFilePath cannot be empty');
    }
    if (mediaType == MediaType.file && (mimeType == null || mimeType!.isEmpty)) {
      return Result.failureMessage('mimeType is required for file uploads');
    }
    return Result.success(null);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UploadMediaParams &&
          runtimeType == other.runtimeType &&
          messageId == other.messageId &&
          localFilePath == other.localFilePath &&
          mediaType == other.mediaType &&
          mimeType == other.mimeType;

  @override
  int get hashCode =>
      messageId.hashCode ^
      localFilePath.hashCode ^
      mediaType.hashCode ^
      mimeType.hashCode;

  @override
  String toString() => 'UploadMediaParams('
      'messageId: $messageId, '
      'localFilePath: $localFilePath, '
      'mediaType: $mediaType, '
      'mimeType: $mimeType)';
}

/// 上传媒体 UseCase
///
/// 将媒体文件上传到服务器，支持进度追踪。
///
/// **功能**:
/// - 根据媒体类型选择正确的上传方式
/// - 图片：压缩 + 生成缩略图 + 上传
/// - 视频：生成封面 + 上传
/// - 文件：直接上传
///
/// **输入**: [UploadMediaParams] 包含消息ID、文件路径、媒体类型
/// **输出**: `Result<MediaUploadedResult>` 上传成功返回远程URL
///
/// **使用示例**:
/// ```dart
/// final useCase = UploadMediaUseCase(uploadService);
/// final result = await useCase.execute(UploadMediaParams(
///   messageId: 'msg_123',
///   localFilePath: '/path/to/image.jpg',
///   mediaType: MediaType.image,
///   onProgress: (progress) => print('进度: ${(progress * 100).toInt()}%'),
/// ));
/// result.fold(
///   onSuccess: (uploaded) => print('上传成功: ${uploaded.remoteUrl}'),
///   onFailure: (f) {
///     final error = f as MediaUploadFailure;
///     if (error.canRetry) {
///       print('可重试: ${error.message}');
///     }
///   },
/// );
/// ```
class UploadMediaUseCase
    extends ValidatedUseCase<UploadMediaParams, MediaUploadedResult> {
  UploadMediaUseCase(this._uploadService);

  final MediaUploadService _uploadService;

  @override
  Future<Result<MediaUploadedResult>> executeValidated(
      UploadMediaParams params) async {
    switch (params.mediaType) {
      case MediaType.image:
        return _uploadService.uploadImage(
          messageId: params.messageId,
          localFilePath: params.localFilePath,
          onProgress: params.onProgress,
        );
      case MediaType.video:
        return _uploadService.uploadVideo(
          messageId: params.messageId,
          localFilePath: params.localFilePath,
          onProgress: params.onProgress,
        );
      case MediaType.file:
        return _uploadService.uploadFile(
          messageId: params.messageId,
          localFilePath: params.localFilePath,
          mimeType: params.mimeType!,
          onProgress: params.onProgress,
        );
    }
  }
}

/// 重试上传参数
class RetryUploadParams extends ValidatableParams {
  RetryUploadParams({
    required this.messageId,
    required this.localFilePath,
    required this.mediaType,
    this.mimeType,
    this.onProgress,
  });

  /// 消息 ID
  final String messageId;

  /// 本地文件路径
  final String localFilePath;

  /// 媒体类型
  final MediaType mediaType;

  /// MIME 类型
  final String? mimeType;

  /// 进度回调
  final UploadProgressCallback? onProgress;

  @override
  Result<void> validate() {
    if (messageId.isEmpty) {
      return Result.failureMessage('messageId cannot be empty');
    }
    if (localFilePath.isEmpty) {
      return Result.failureMessage('localFilePath cannot be empty');
    }
    return Result.success(null);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RetryUploadParams &&
          runtimeType == other.runtimeType &&
          messageId == other.messageId &&
          localFilePath == other.localFilePath &&
          mediaType == other.mediaType;

  @override
  int get hashCode =>
      messageId.hashCode ^ localFilePath.hashCode ^ mediaType.hashCode;

  @override
  String toString() => 'RetryUploadParams('
      'messageId: $messageId, '
      'localFilePath: $localFilePath, '
      'mediaType: $mediaType)';
}

/// 重试上传 UseCase
///
/// 重试失败的上传任务。
///
/// **前置条件**:
/// - 原上传任务已失败
/// - 错误类型为可重试（网络/服务器错误）
/// - 本地文件仍然存在
///
/// **输入**: [RetryUploadParams] 包含消息ID和文件路径
/// **输出**: `Result<MediaUploadedResult>` 重试成功返回远程URL
///
/// **使用示例**:
/// ```dart
/// final useCase = RetryUploadUseCase(uploadService);
/// final result = await useCase.execute(RetryUploadParams(
///   messageId: 'msg_123',
///   localFilePath: '/path/to/image.jpg',
///   mediaType: MediaType.image,
/// ));
/// ```
class RetryUploadUseCase
    extends ValidatedUseCase<RetryUploadParams, MediaUploadedResult> {
  RetryUploadUseCase(this._uploadService);

  final MediaUploadService _uploadService;

  @override
  Future<Result<MediaUploadedResult>> executeValidated(
      RetryUploadParams params) async {
    return _uploadService.retry(
      messageId: params.messageId,
      localFilePath: params.localFilePath,
      mediaType: params.mediaType,
      mimeType: params.mimeType,
      onProgress: params.onProgress,
    );
  }
}

/// 取消上传 UseCase
///
/// 取消排队中的上传任务（已开始的任务无法取消）。
///
/// **输入**: `String` 消息ID
/// **输出**: `Result<bool>` 是否成功取消
///
/// **使用示例**:
/// ```dart
/// final useCase = CancelUploadUseCase(uploadService);
/// final result = await useCase.execute('msg_123');
/// result.fold(
///   onSuccess: (cancelled) {
///     if (cancelled) print('已取消');
///     else print('任务已开始，无法取消');
///   },
///   onFailure: (f) => print('取消失败: ${f.message}'),
/// );
/// ```
class CancelUploadUseCase extends UseCase<String, bool> {
  CancelUploadUseCase(this._uploadService);

  final MediaUploadService _uploadService;

  @override
  Future<Result<bool>> execute(String messageId) async {
    if (messageId.isEmpty) {
      return Result.failureMessage('messageId cannot be empty');
    }

    return runCatching(() async {
      return _uploadService.cancel(messageId);
    });
  }
}

/// 媒体上传服务的默认实现（用于测试）
class DefaultMediaUploadService implements MediaUploadService {
  Result<MediaUploadedResult>? uploadResult;
  final List<String> cancelledIds = [];

  @override
  Future<Result<MediaUploadedResult>> uploadImage({
    required String messageId,
    required String localFilePath,
    UploadProgressCallback? onProgress,
  }) async {
    // 模拟进度
    onProgress?.call(0.5);
    onProgress?.call(1.0);

    return uploadResult ??
        Result.success(MediaUploadedResult(
          messageId: messageId,
          remoteUrl: 'https://example.com/$messageId.jpg',
          thumbnailUrl: 'https://example.com/thumb_$messageId.jpg',
        ));
  }

  @override
  Future<Result<MediaUploadedResult>> uploadVideo({
    required String messageId,
    required String localFilePath,
    UploadProgressCallback? onProgress,
  }) async {
    onProgress?.call(0.5);
    onProgress?.call(1.0);

    return uploadResult ??
        Result.success(MediaUploadedResult(
          messageId: messageId,
          remoteUrl: 'https://example.com/$messageId.mp4',
          thumbnailUrl: 'https://example.com/thumb_$messageId.jpg',
        ));
  }

  @override
  Future<Result<MediaUploadedResult>> uploadFile({
    required String messageId,
    required String localFilePath,
    required String mimeType,
    UploadProgressCallback? onProgress,
  }) async {
    onProgress?.call(0.5);
    onProgress?.call(1.0);

    return uploadResult ??
        Result.success(MediaUploadedResult(
          messageId: messageId,
          remoteUrl: 'https://example.com/$messageId',
        ));
  }

  @override
  Future<Result<MediaUploadedResult>> retry({
    required String messageId,
    required String localFilePath,
    required MediaType mediaType,
    String? mimeType,
    UploadProgressCallback? onProgress,
  }) async {
    switch (mediaType) {
      case MediaType.image:
        return uploadImage(
          messageId: messageId,
          localFilePath: localFilePath,
          onProgress: onProgress,
        );
      case MediaType.video:
        return uploadVideo(
          messageId: messageId,
          localFilePath: localFilePath,
          onProgress: onProgress,
        );
      case MediaType.file:
        return uploadFile(
          messageId: messageId,
          localFilePath: localFilePath,
          mimeType: mimeType ?? 'application/octet-stream',
          onProgress: onProgress,
        );
    }
  }

  @override
  bool cancel(String messageId) {
    cancelledIds.add(messageId);
    return true;
  }
}
