/// Media UseCase Providers - 媒体相关业务逻辑
///
/// Phase 4: 适配器和 UseCase 集成
///
/// 架构说明：
/// ```
/// UI → UseCase Provider → Service Provider (Adapter) → Data Layer Implementation
/// ```
///
/// **适配器模式**:
/// - Domain 层定义接口 (MediaValidationService, ImageProcessingService, MediaUploadService)
/// - Data 层提供实现 (MediaValidator, ImageProcessor, MediaUploadQueue)
/// - Adapter 桥接两者，转换返回类型为 Result<T>
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/media/adapters/adapters.dart';
import '../../../domain/usecases/media/compress_image_use_case.dart';
import '../../../domain/usecases/media/upload_media_use_case.dart';
import '../../../domain/usecases/media/validate_media_use_case.dart';
import 'upload_providers.dart';

// ===========================================================================
// Service Providers (Adapters wrapping Data Layer)
// ===========================================================================

/// MediaValidationService Provider
///
/// 将 Data 层的 [MediaValidator] 适配为 Domain 层的 [MediaValidationService]
///
/// 使用方式：
/// ```dart
/// final service = ref.watch(mediaValidationServiceProvider);
/// final result = await service.validateImage('/path/to/image.jpg');
/// result.fold(
///   onSuccess: (media) => print('文件大小: ${media.fileSizeKb}KB'),
///   onFailure: (f) => print('验证失败: ${f.message}'),
/// );
/// ```
final mediaValidationServiceProvider = Provider<MediaValidationService>((ref) {
  final validator = ref.watch(mediaValidatorProvider);
  return MediaValidatorAdapter(validator);
});

/// ImageProcessingService Provider
///
/// 将 Data 层的 [ImageProcessor] 适配为 Domain 层的 [ImageProcessingService]
///
/// 使用方式：
/// ```dart
/// final service = ref.watch(imageProcessingServiceProvider);
/// final result = await service.compress(
///   data: imageBytes,
///   filename: 'photo.jpg',
/// );
/// result.fold(
///   onSuccess: (image) => print('压缩后: ${image.sizeKb}KB'),
///   onFailure: (f) => print('压缩失败: ${f.message}'),
/// );
/// ```
final imageProcessingServiceProvider = Provider<ImageProcessingService>((ref) {
  final processor = ref.watch(imageProcessorProvider);
  return ImageProcessorAdapter(processor);
});

/// MediaUploadService Provider
///
/// 将 Data 层的 [MediaUploadQueue] 适配为 Domain 层的 [MediaUploadService]
///
/// 使用方式：
/// ```dart
/// final service = ref.watch(mediaUploadServiceProvider);
/// final result = await service.uploadImage(
///   messageId: 'msg_123',
///   localFilePath: '/path/to/image.jpg',
///   onProgress: (p) => print('进度: ${(p * 100).toInt()}%'),
/// );
/// result.fold(
///   onSuccess: (uploaded) => print('URL: ${uploaded.remoteUrl}'),
///   onFailure: (f) {
///     final error = f as MediaUploadFailure;
///     if (error.canRetry) retry();
///   },
/// );
/// ```
final mediaUploadServiceProvider = Provider<MediaUploadService>((ref) {
  final queue = ref.watch(mediaUploadQueueProvider);
  return MediaUploadQueueAdapter(queue);
});

// ===========================================================================
// Media Validation UseCases
// ===========================================================================

/// ValidateMediaFileUseCase Provider
///
/// 验证媒体文件（存在性、格式、大小）
///
/// **校验流程**:
/// 1. 参数验证 (filePath 非空)
/// 2. 文件存在性检查
/// 3. 扩展名格式验证
/// 4. Magic Bytes 验证
/// 5. 文件大小检查
///
/// 使用方式：
/// ```dart
/// final useCase = ref.watch(validateMediaFileUseCaseProvider);
/// final result = await useCase.execute(ValidateMediaParams(
///   filePath: '/path/to/image.jpg',
///   mediaType: MediaType.image,
/// ));
/// result.fold(
///   onSuccess: (media) => proceedWithUpload(media),
///   onFailure: (f) {
///     final error = f as MediaValidationFailure;
///     showError('${error.failureType}: ${error.message}');
///   },
/// );
/// ```
final validateMediaFileUseCaseProvider =
    Provider<ValidateMediaFileUseCase>((ref) {
  final service = ref.watch(mediaValidationServiceProvider);
  return ValidateMediaFileUseCase(service);
});

// ===========================================================================
// Image Processing UseCases
// ===========================================================================

/// CompressImageUseCase Provider
///
/// 压缩图片，减少文件大小
///
/// 使用方式：
/// ```dart
/// final useCase = ref.watch(compressImageUseCaseProvider);
/// final result = await useCase.execute(CompressImageParams(
///   data: imageBytes,
///   filename: 'photo.jpg',
///   quality: 85,
///   maxWidth: 1920,
/// ));
/// ```
final compressImageUseCaseProvider = Provider<CompressImageUseCase>((ref) {
  final service = ref.watch(imageProcessingServiceProvider);
  return CompressImageUseCase(service);
});

/// GenerateThumbnailUseCase Provider
///
/// 生成缩略图，用于预览
///
/// 使用方式：
/// ```dart
/// final useCase = ref.watch(generateThumbnailUseCaseProvider);
/// final result = await useCase.execute(GenerateThumbnailParams(
///   data: imageBytes,
///   filename: 'photo.jpg',
///   maxSize: 200,
/// ));
/// ```
final generateThumbnailUseCaseProvider =
    Provider<GenerateThumbnailUseCase>((ref) {
  final service = ref.watch(imageProcessingServiceProvider);
  return GenerateThumbnailUseCase(service);
});

// ===========================================================================
// Media Upload UseCases
// ===========================================================================

/// UploadMediaUseCase Provider
///
/// 上传媒体文件（图片、视频、普通文件）
///
/// **支持的媒体类型**:
/// - `MediaType.image`: 压缩 + 生成缩略图 + 上传
/// - `MediaType.video`: 生成封面 + 上传
/// - `MediaType.file`: 直接上传
///
/// 使用方式：
/// ```dart
/// final useCase = ref.watch(uploadMediaUseCaseProvider);
/// final result = await useCase.execute(UploadMediaParams(
///   messageId: 'msg_123',
///   localFilePath: '/path/to/image.jpg',
///   mediaType: MediaType.image,
///   onProgress: (p) => updateProgress(p),
/// ));
/// ```
final uploadMediaUseCaseProvider = Provider<UploadMediaUseCase>((ref) {
  final service = ref.watch(mediaUploadServiceProvider);
  return UploadMediaUseCase(service);
});

/// RetryUploadUseCase Provider
///
/// 重试失败的上传任务
///
/// **前置条件**:
/// - 原上传任务已失败
/// - 错误类型为可重试（网络/服务器错误）
/// - 本地文件仍然存在
///
/// 使用方式：
/// ```dart
/// final useCase = ref.watch(retryUploadUseCaseProvider);
/// final result = await useCase.execute(RetryUploadParams(
///   messageId: 'msg_123',
///   localFilePath: '/path/to/image.jpg',
///   mediaType: MediaType.image,
/// ));
/// ```
final retryUploadUseCaseProvider = Provider<RetryUploadUseCase>((ref) {
  final service = ref.watch(mediaUploadServiceProvider);
  return RetryUploadUseCase(service);
});

/// CancelUploadUseCase Provider
///
/// 取消排队中的上传任务
///
/// **注意**: 已开始的任务无法取消
///
/// 使用方式：
/// ```dart
/// final useCase = ref.watch(cancelUploadUseCaseProvider);
/// final result = await useCase.execute('msg_123');
/// result.fold(
///   onSuccess: (cancelled) {
///     if (cancelled) print('已取消');
///     else print('任务已开始，无法取消');
///   },
///   onFailure: (f) => print('取消失败'),
/// );
/// ```
final cancelUploadUseCaseProvider = Provider<CancelUploadUseCase>((ref) {
  final service = ref.watch(mediaUploadServiceProvider);
  return CancelUploadUseCase(service);
});
