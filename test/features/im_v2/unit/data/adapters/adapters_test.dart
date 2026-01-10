/// 适配器单元测试
///
/// 测试 Data 层适配器是否正确地将 Data 层实现转换为 Domain 层接口。
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/data/adapters/adapters.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/media/image_processor.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/upload/media_upload_queue.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/upload/media_validator.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/upload/upload_queue_manager.dart' show UploadQueueStatus;
import 'package:arise_edx/features/im_v2/data/infrastructure/upload/upload_types.dart' as data_types;
import 'package:arise_edx/features/im_v2/domain/usecases/media/compress_image_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/media/upload_media_use_case.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/media/validate_media_use_case.dart';

// ===========================================================================
// Mock MediaValidator
// ===========================================================================

class MockMediaValidator implements MediaValidator {
  // 配置返回值
  data_types.MediaValidationResult? imageResult;
  data_types.MediaValidationResult? videoResult;
  data_types.MediaValidationResult? fileResult;

  // 调用记录
  final List<String> validateImageCalls = [];
  final List<String> validateVideoCalls = [];
  final List<String> validateFileCalls = [];

  void reset() {
    imageResult = null;
    videoResult = null;
    fileResult = null;
    validateImageCalls.clear();
    validateVideoCalls.clear();
    validateFileCalls.clear();
  }

  @override
  Future<data_types.MediaValidationResult> validateImage(String localFilePath) async {
    validateImageCalls.add(localFilePath);
    return imageResult ?? data_types.MediaValidationResult.success();
  }

  @override
  Future<data_types.MediaValidationResult> validateVideo(String localFilePath) async {
    validateVideoCalls.add(localFilePath);
    return videoResult ?? data_types.MediaValidationResult.success();
  }

  @override
  Future<data_types.MediaValidationResult> validateFile(String localFilePath) async {
    validateFileCalls.add(localFilePath);
    return fileResult ?? data_types.MediaValidationResult.success();
  }
}

// ===========================================================================
// Mock ImageProcessor
// ===========================================================================

class MockImageProcessor implements ImageProcessor {
  // 配置返回值
  ImageProcessResult? compressBytesResult;
  ImageProcessResult? generateThumbnailBytesResult;
  (int, int)? dimensionsResult;

  // 调用记录
  final List<CompressBytesCall> compressBytesCalls = [];
  final List<GenerateThumbnailBytesCall> generateThumbnailBytesCalls = [];
  final List<Uint8List> getImageDimensionsCalls = [];

  void reset() {
    compressBytesResult = null;
    generateThumbnailBytesResult = null;
    dimensionsResult = null;
    compressBytesCalls.clear();
    generateThumbnailBytesCalls.clear();
    getImageDimensionsCalls.clear();
  }

  @override
  Future<ImageProcessResult?> compressBytes({
    required Uint8List data,
    required String filename,
    int? quality,
    int? maxWidth,
    int? maxHeight,
  }) async {
    compressBytesCalls.add(CompressBytesCall(
      data: data,
      filename: filename,
      quality: quality,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    ));
    return compressBytesResult;
  }

  @override
  Future<ImageProcessResult?> generateThumbnailBytes({
    required Uint8List data,
    required String filename,
    int? maxSize,
  }) async {
    generateThumbnailBytesCalls.add(GenerateThumbnailBytesCall(
      data: data,
      filename: filename,
      maxSize: maxSize,
    ));
    return generateThumbnailBytesResult;
  }

  @override
  Future<(int, int)> getImageDimensionsFromBytes(Uint8List data) async {
    getImageDimensionsCalls.add(data);
    return dimensionsResult ?? (0, 0);
  }

  // 以下方法在适配器中未使用，提供空实现
  @override
  Future<ImageProcessResult?> compress({
    required File inputFile,
    int? quality,
    int? maxWidth,
    int? maxHeight,
  }) async => null;

  @override
  Future<ImageProcessResult?> generateThumbnail({
    required File inputFile,
    int? maxSize,
  }) async => null;

  @override
  Future<ImageProcessResult?> getImageInfo(File inputFile) async => null;

  @override
  Future<File?> saveToTempFile(Uint8List data, String filename) async => null;

  @override
  Future<(int, int)> getImageDimensions(File file) async => (0, 0);
}

class CompressBytesCall {
  final Uint8List data;
  final String filename;
  final int? quality;
  final int? maxWidth;
  final int? maxHeight;

  CompressBytesCall({
    required this.data,
    required this.filename,
    this.quality,
    this.maxWidth,
    this.maxHeight,
  });
}

class GenerateThumbnailBytesCall {
  final Uint8List data;
  final String filename;
  final int? maxSize;

  GenerateThumbnailBytesCall({
    required this.data,
    required this.filename,
    this.maxSize,
  });
}

// ===========================================================================
// Mock MediaUploadQueue
// ===========================================================================

class MockMediaUploadQueue implements MediaUploadQueue {
  // 配置返回值
  data_types.MediaUploadResult? enqueueImageResult;
  data_types.MediaUploadResult? enqueueVideoResult;
  data_types.MediaUploadResult? enqueueFileResult;
  data_types.MediaUploadResult? retryResult;
  bool cancelResult = true;

  // 配置进度模拟
  List<double> progressValues = [];

  // 调用记录
  final List<EnqueueImageCall> enqueueImageCalls = [];
  final List<EnqueueVideoCall> enqueueVideoCalls = [];
  final List<EnqueueFileCall> enqueueFileCalls = [];
  final List<RetryCall> retryCalls = [];
  final List<String> cancelCalls = [];

  void reset() {
    enqueueImageResult = null;
    enqueueVideoResult = null;
    enqueueFileResult = null;
    retryResult = null;
    cancelResult = true;
    progressValues = [];
    enqueueImageCalls.clear();
    enqueueVideoCalls.clear();
    enqueueFileCalls.clear();
    retryCalls.clear();
    cancelCalls.clear();
  }

  @override
  Future<data_types.MediaUploadResult> enqueueImage({
    required String messageId,
    required String localFilePath,
    void Function(double progress)? onProgress,
  }) async {
    enqueueImageCalls.add(EnqueueImageCall(
      messageId: messageId,
      localFilePath: localFilePath,
    ));
    // 模拟进度回调
    for (final progress in progressValues) {
      onProgress?.call(progress);
    }
    return enqueueImageResult ?? data_types.MediaUploadResult.success(
      messageId: messageId,
      remoteUrl: 'https://example.com/$messageId.jpg',
    );
  }

  @override
  Future<data_types.MediaUploadResult> enqueueVideo({
    required String messageId,
    required String localFilePath,
    void Function(double progress)? onProgress,
  }) async {
    enqueueVideoCalls.add(EnqueueVideoCall(
      messageId: messageId,
      localFilePath: localFilePath,
    ));
    for (final progress in progressValues) {
      onProgress?.call(progress);
    }
    return enqueueVideoResult ?? data_types.MediaUploadResult.success(
      messageId: messageId,
      remoteUrl: 'https://example.com/$messageId.mp4',
    );
  }

  @override
  Future<data_types.MediaUploadResult> enqueueFile({
    required String messageId,
    required String localFilePath,
    required String mimeType,
    void Function(double progress)? onProgress,
  }) async {
    enqueueFileCalls.add(EnqueueFileCall(
      messageId: messageId,
      localFilePath: localFilePath,
      mimeType: mimeType,
    ));
    for (final progress in progressValues) {
      onProgress?.call(progress);
    }
    return enqueueFileResult ?? data_types.MediaUploadResult.success(
      messageId: messageId,
      remoteUrl: 'https://example.com/$messageId',
    );
  }

  @override
  Future<data_types.MediaUploadResult> retry({
    required String messageId,
    required String localFilePath,
    required String contentType,
    String? mimeType,
    void Function(double progress)? onProgress,
  }) async {
    retryCalls.add(RetryCall(
      messageId: messageId,
      localFilePath: localFilePath,
      contentType: contentType,
      mimeType: mimeType,
    ));
    for (final progress in progressValues) {
      onProgress?.call(progress);
    }
    return retryResult ?? data_types.MediaUploadResult.success(
      messageId: messageId,
      remoteUrl: 'https://example.com/$messageId',
    );
  }

  @override
  bool cancel(String messageId) {
    cancelCalls.add(messageId);
    return cancelResult;
  }

  // 以下属性在适配器中未使用
  @override
  Stream<UploadQueueStatus> get statusStream => const Stream.empty();

  @override
  UploadQueueStatus get status => const UploadQueueStatus(
    queueLength: 0,
    activeCount: 0,
    completedCount: 0,
    failedCount: 0,
    maxConcurrent: 9,
  );

  @override
  void dispose() {}
}

class EnqueueImageCall {
  final String messageId;
  final String localFilePath;

  EnqueueImageCall({required this.messageId, required this.localFilePath});
}

class EnqueueVideoCall {
  final String messageId;
  final String localFilePath;

  EnqueueVideoCall({required this.messageId, required this.localFilePath});
}

class EnqueueFileCall {
  final String messageId;
  final String localFilePath;
  final String mimeType;

  EnqueueFileCall({
    required this.messageId,
    required this.localFilePath,
    required this.mimeType,
  });
}

class RetryCall {
  final String messageId;
  final String localFilePath;
  final String contentType;
  final String? mimeType;

  RetryCall({
    required this.messageId,
    required this.localFilePath,
    required this.contentType,
    this.mimeType,
  });
}

// ===========================================================================
// Tests
// ===========================================================================

void main() {
  group('MediaValidatorAdapter', () {
    late MockMediaValidator mockValidator;
    late MediaValidatorAdapter adapter;

    setUp(() {
      mockValidator = MockMediaValidator();
      adapter = MediaValidatorAdapter(mockValidator);
    });

    group('validateImage', () {
      test('returns success when validation passes', () async {
        // Arrange - 创建临时测试文件
        final tempDir = Directory.systemTemp.createTempSync('test_');
        final tempFile = File('${tempDir.path}/test.jpg');
        await tempFile.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0]); // JPEG header

        mockValidator.imageResult = data_types.MediaValidationResult.success();

        // Act
        final result = await adapter.validateImage(tempFile.path);

        // Assert
        expect(result.isSuccess, isTrue);
        result.fold(
          onSuccess: (validated) {
            expect(validated.filePath, equals(tempFile.path));
            expect(validated.mediaType, equals(MediaType.image));
            expect(validated.extension, equals('jpg'));
            expect(validated.mimeType, equals('image/jpeg'));
          },
          onFailure: (f) => fail('Expected success but got failure: ${f.message}'),
        );
        expect(mockValidator.validateImageCalls, contains(tempFile.path));

        // Cleanup
        await tempFile.delete();
        await tempDir.delete();
      });

      test('returns failure when validation fails', () async {
        // Arrange
        const filePath = '/test/image.jpg';
        mockValidator.imageResult = data_types.MediaValidationResult.failure(
          '文件过大',
          data_types.UploadFailureType.fileTooLarge,
        );

        // Act
        final result = await adapter.validateImage(filePath);

        // Assert
        expect(result.isFailure, isTrue);
        result.fold(
          onSuccess: (_) => fail('Expected failure but got success'),
          onFailure: (f) {
            expect(f, isA<MediaValidationFailure>());
            final failure = f as MediaValidationFailure;
            expect(failure.message, equals('文件过大'));
            expect(failure.failureType, equals(MediaValidationFailureType.fileTooLarge));
          },
        );
      });

      test('converts unsupportedFormat correctly', () async {
        // Arrange
        const filePath = '/test/image.xyz';
        mockValidator.imageResult = data_types.MediaValidationResult.failure(
          '不支持的格式',
          data_types.UploadFailureType.unsupportedFormat,
        );

        // Act
        final result = await adapter.validateImage(filePath);

        // Assert
        result.fold(
          onSuccess: (_) => fail('Expected failure'),
          onFailure: (f) {
            final failure = f as MediaValidationFailure;
            expect(failure.failureType, equals(MediaValidationFailureType.unsupportedFormat));
          },
        );
      });

      test('converts contentMismatch correctly', () async {
        // Arrange
        const filePath = '/test/fake.jpg';
        mockValidator.imageResult = data_types.MediaValidationResult.failure(
          '内容与扩展名不匹配',
          data_types.UploadFailureType.contentMismatch,
        );

        // Act
        final result = await adapter.validateImage(filePath);

        // Assert
        result.fold(
          onSuccess: (_) => fail('Expected failure'),
          onFailure: (f) {
            final failure = f as MediaValidationFailure;
            expect(failure.failureType, equals(MediaValidationFailureType.contentMismatch));
          },
        );
      });

      test('converts fileNotFound correctly', () async {
        // Arrange
        const filePath = '/test/missing.jpg';
        mockValidator.imageResult = data_types.MediaValidationResult.failure(
          '文件不存在',
          data_types.UploadFailureType.fileNotFound,
        );

        // Act
        final result = await adapter.validateImage(filePath);

        // Assert
        result.fold(
          onSuccess: (_) => fail('Expected failure'),
          onFailure: (f) {
            final failure = f as MediaValidationFailure;
            expect(failure.failureType, equals(MediaValidationFailureType.fileNotFound));
          },
        );
      });
    });

    group('validateVideo', () {
      test('returns success with video type', () async {
        // Arrange
        final tempDir = Directory.systemTemp.createTempSync('test_');
        final tempFile = File('${tempDir.path}/test.mp4');
        await tempFile.writeAsBytes([0x00, 0x00, 0x00, 0x20]);

        mockValidator.videoResult = data_types.MediaValidationResult.success();

        // Act
        final result = await adapter.validateVideo(tempFile.path);

        // Assert
        expect(result.isSuccess, isTrue);
        result.fold(
          onSuccess: (validated) {
            expect(validated.mediaType, equals(MediaType.video));
            expect(validated.extension, equals('mp4'));
            expect(validated.mimeType, equals('video/mp4'));
          },
          onFailure: (f) => fail('Expected success'),
        );

        // Cleanup
        await tempFile.delete();
        await tempDir.delete();
      });
    });

    group('validateFile', () {
      test('returns success with file type', () async {
        // Arrange
        final tempDir = Directory.systemTemp.createTempSync('test_');
        final tempFile = File('${tempDir.path}/document.pdf');
        await tempFile.writeAsBytes([0x25, 0x50, 0x44, 0x46]);

        mockValidator.fileResult = data_types.MediaValidationResult.success();

        // Act
        final result = await adapter.validateFile(tempFile.path);

        // Assert
        expect(result.isSuccess, isTrue);
        result.fold(
          onSuccess: (validated) {
            expect(validated.mediaType, equals(MediaType.file));
            expect(validated.mimeType, equals('application/octet-stream'));
          },
          onFailure: (f) => fail('Expected success'),
        );

        // Cleanup
        await tempFile.delete();
        await tempDir.delete();
      });
    });
  });

  group('ImageProcessorAdapter', () {
    late MockImageProcessor mockProcessor;
    late ImageProcessorAdapter adapter;

    setUp(() {
      mockProcessor = MockImageProcessor();
      adapter = ImageProcessorAdapter(mockProcessor);
    });

    group('compress', () {
      test('returns success when compression succeeds', () async {
        // Arrange
        final inputData = Uint8List.fromList([1, 2, 3, 4, 5]);
        final outputData = Uint8List.fromList([1, 2, 3]);
        const filename = 'test.jpg';

        mockProcessor.compressBytesResult = ImageProcessResult(
          data: outputData,
          width: 800,
          height: 600,
          size: outputData.length,
          mimeType: 'image/jpeg',
        );

        // Act
        final result = await adapter.compress(
          data: inputData,
          filename: filename,
          quality: 85,
        );

        // Assert
        expect(result.isSuccess, isTrue);
        result.fold(
          onSuccess: (compressed) {
            expect(compressed.data, equals(outputData));
            expect(compressed.width, equals(800));
            expect(compressed.height, equals(600));
            expect(compressed.size, equals(3));
            expect(compressed.mimeType, equals('image/jpeg'));
          },
          onFailure: (f) => fail('Expected success'),
        );
        expect(mockProcessor.compressBytesCalls.length, equals(1));
        expect(mockProcessor.compressBytesCalls.first.filename, equals(filename));
        expect(mockProcessor.compressBytesCalls.first.quality, equals(85));
      });

      test('returns failure when compression fails', () async {
        // Arrange
        final inputData = Uint8List.fromList([1, 2, 3, 4, 5]);
        const filename = 'test.jpg';

        mockProcessor.compressBytesResult = null; // 返回 null 表示失败

        // Act
        final result = await adapter.compress(
          data: inputData,
          filename: filename,
        );

        // Assert
        expect(result.isFailure, isTrue);
        result.fold(
          onSuccess: (_) => fail('Expected failure'),
          onFailure: (f) {
            expect(f.message, contains('压缩图片失败'));
          },
        );
      });
    });

    group('generateThumbnail', () {
      test('returns success when thumbnail generation succeeds', () async {
        // Arrange
        final inputData = Uint8List.fromList([1, 2, 3, 4, 5]);
        final outputData = Uint8List.fromList([1]);
        const filename = 'test.png';

        mockProcessor.generateThumbnailBytesResult = ImageProcessResult(
          data: outputData,
          width: 200,
          height: 150,
          size: outputData.length,
          mimeType: 'image/png',
        );

        // Act
        final result = await adapter.generateThumbnail(
          data: inputData,
          filename: filename,
          maxSize: 200,
        );

        // Assert
        expect(result.isSuccess, isTrue);
        result.fold(
          onSuccess: (thumbnail) {
            expect(thumbnail.width, equals(200));
            expect(thumbnail.height, equals(150));
          },
          onFailure: (f) => fail('Expected success'),
        );
        expect(mockProcessor.generateThumbnailBytesCalls.length, equals(1));
        expect(mockProcessor.generateThumbnailBytesCalls.first.maxSize, equals(200));
      });

      test('returns failure when thumbnail generation fails', () async {
        // Arrange
        final inputData = Uint8List.fromList([1, 2, 3]);
        const filename = 'test.jpg';

        mockProcessor.generateThumbnailBytesResult = null;

        // Act
        final result = await adapter.generateThumbnail(
          data: inputData,
          filename: filename,
        );

        // Assert
        expect(result.isFailure, isTrue);
        result.fold(
          onSuccess: (_) => fail('Expected failure'),
          onFailure: (f) {
            expect(f.message, contains('缩略图'));
          },
        );
      });
    });

    group('getImageDimensions', () {
      test('returns success with valid dimensions', () async {
        // Arrange
        final data = Uint8List.fromList([1, 2, 3]);
        mockProcessor.dimensionsResult = (1920, 1080);

        // Act
        final result = await adapter.getImageDimensions(data);

        // Assert
        expect(result.isSuccess, isTrue);
        result.fold(
          onSuccess: (dimensions) {
            expect(dimensions.$1, equals(1920));
            expect(dimensions.$2, equals(1080));
          },
          onFailure: (f) => fail('Expected success'),
        );
      });

      test('returns failure when dimensions are (0, 0)', () async {
        // Arrange
        final data = Uint8List.fromList([1, 2, 3]);
        mockProcessor.dimensionsResult = (0, 0);

        // Act
        final result = await adapter.getImageDimensions(data);

        // Assert
        expect(result.isFailure, isTrue);
        result.fold(
          onSuccess: (_) => fail('Expected failure'),
          onFailure: (f) {
            expect(f.message, contains('无法解析图片尺寸'));
          },
        );
      });
    });
  });

  group('MediaUploadQueueAdapter', () {
    late MockMediaUploadQueue mockQueue;
    late MediaUploadQueueAdapter adapter;

    setUp(() {
      mockQueue = MockMediaUploadQueue();
      adapter = MediaUploadQueueAdapter(mockQueue);
    });

    group('uploadImage', () {
      test('returns success when upload succeeds', () async {
        // Arrange
        const messageId = 'msg_123';
        const localFilePath = '/path/to/image.jpg';
        const remoteUrl = 'https://example.com/image.jpg';
        const thumbnailUrl = 'https://example.com/thumb.jpg';

        mockQueue.enqueueImageResult = data_types.MediaUploadResult.success(
          messageId: messageId,
          remoteUrl: remoteUrl,
          thumbnailUrl: thumbnailUrl,
        );

        // Act
        final result = await adapter.uploadImage(
          messageId: messageId,
          localFilePath: localFilePath,
        );

        // Assert
        expect(result.isSuccess, isTrue);
        result.fold(
          onSuccess: (uploaded) {
            expect(uploaded.messageId, equals(messageId));
            expect(uploaded.remoteUrl, equals(remoteUrl));
            expect(uploaded.thumbnailUrl, equals(thumbnailUrl));
          },
          onFailure: (f) => fail('Expected success'),
        );
        expect(mockQueue.enqueueImageCalls.length, equals(1));
        expect(mockQueue.enqueueImageCalls.first.messageId, equals(messageId));
      });

      test('calls progress callback', () async {
        // Arrange
        const messageId = 'msg_123';
        const localFilePath = '/path/to/image.jpg';
        final progressValues = <double>[];

        mockQueue.progressValues = [0.5, 1.0];

        // Act
        await adapter.uploadImage(
          messageId: messageId,
          localFilePath: localFilePath,
          onProgress: (p) => progressValues.add(p),
        );

        // Assert
        expect(progressValues, equals([0.5, 1.0]));
      });

      test('returns failure with correct error type for network error', () async {
        // Arrange
        const messageId = 'msg_123';
        const localFilePath = '/path/to/image.jpg';

        mockQueue.enqueueImageResult = data_types.MediaUploadResult.failure(
          messageId: messageId,
          errorMessage: '网络错误',
          failureType: data_types.UploadFailureType.networkError,
        );

        // Act
        final result = await adapter.uploadImage(
          messageId: messageId,
          localFilePath: localFilePath,
        );

        // Assert
        expect(result.isFailure, isTrue);
        result.fold(
          onSuccess: (_) => fail('Expected failure'),
          onFailure: (f) {
            expect(f, isA<MediaUploadFailure>());
            final failure = f as MediaUploadFailure;
            expect(failure.messageId, equals(messageId));
            expect(failure.errorType, equals(UploadErrorType.networkError));
            expect(failure.canRetry, isTrue);
          },
        );
      });

      test('returns failure with correct error type for file not found', () async {
        // Arrange
        const messageId = 'msg_123';
        const localFilePath = '/path/to/missing.jpg';

        mockQueue.enqueueImageResult = data_types.MediaUploadResult.failure(
          messageId: messageId,
          errorMessage: '文件不存在',
          failureType: data_types.UploadFailureType.fileNotFound,
        );

        // Act
        final result = await adapter.uploadImage(
          messageId: messageId,
          localFilePath: localFilePath,
        );

        // Assert
        result.fold(
          onSuccess: (_) => fail('Expected failure'),
          onFailure: (f) {
            final failure = f as MediaUploadFailure;
            expect(failure.errorType, equals(UploadErrorType.fileNotFound));
            expect(failure.canRetry, isFalse);
          },
        );
      });
    });

    group('uploadVideo', () {
      test('returns success when upload succeeds', () async {
        // Arrange
        const messageId = 'msg_456';
        const localFilePath = '/path/to/video.mp4';
        const remoteUrl = 'https://example.com/video.mp4';

        mockQueue.enqueueVideoResult = data_types.MediaUploadResult.success(
          messageId: messageId,
          remoteUrl: remoteUrl,
        );

        // Act
        final result = await adapter.uploadVideo(
          messageId: messageId,
          localFilePath: localFilePath,
        );

        // Assert
        expect(result.isSuccess, isTrue);
        expect(mockQueue.enqueueVideoCalls.length, equals(1));
      });
    });

    group('uploadFile', () {
      test('returns success when upload succeeds', () async {
        // Arrange
        const messageId = 'msg_789';
        const localFilePath = '/path/to/document.pdf';
        const mimeType = 'application/pdf';
        const remoteUrl = 'https://example.com/document.pdf';

        mockQueue.enqueueFileResult = data_types.MediaUploadResult.success(
          messageId: messageId,
          remoteUrl: remoteUrl,
        );

        // Act
        final result = await adapter.uploadFile(
          messageId: messageId,
          localFilePath: localFilePath,
          mimeType: mimeType,
        );

        // Assert
        expect(result.isSuccess, isTrue);
        expect(mockQueue.enqueueFileCalls.length, equals(1));
        expect(mockQueue.enqueueFileCalls.first.mimeType, equals(mimeType));
      });
    });

    group('retry', () {
      test('converts MediaType.image to contentType "image"', () async {
        // Arrange
        const messageId = 'msg_retry';
        const localFilePath = '/path/to/image.jpg';

        // Act
        await adapter.retry(
          messageId: messageId,
          localFilePath: localFilePath,
          mediaType: MediaType.image,
        );

        // Assert
        expect(mockQueue.retryCalls.length, equals(1));
        expect(mockQueue.retryCalls.first.contentType, equals('image'));
      });

      test('converts MediaType.video to contentType "video"', () async {
        // Arrange
        const messageId = 'msg_retry';
        const localFilePath = '/path/to/video.mp4';

        // Act
        await adapter.retry(
          messageId: messageId,
          localFilePath: localFilePath,
          mediaType: MediaType.video,
        );

        // Assert
        expect(mockQueue.retryCalls.first.contentType, equals('video'));
      });

      test('converts MediaType.file to contentType "file"', () async {
        // Arrange
        const messageId = 'msg_retry';
        const localFilePath = '/path/to/doc.pdf';
        const mimeType = 'application/pdf';

        // Act
        await adapter.retry(
          messageId: messageId,
          localFilePath: localFilePath,
          mediaType: MediaType.file,
          mimeType: mimeType,
        );

        // Assert
        expect(mockQueue.retryCalls.first.contentType, equals('file'));
        expect(mockQueue.retryCalls.first.mimeType, equals(mimeType));
      });
    });

    group('cancel', () {
      test('returns true when cancellation succeeds', () {
        // Arrange
        const messageId = 'msg_cancel';
        mockQueue.cancelResult = true;

        // Act
        final result = adapter.cancel(messageId);

        // Assert
        expect(result, isTrue);
        expect(mockQueue.cancelCalls, contains(messageId));
      });

      test('returns false when task cannot be cancelled', () {
        // Arrange
        const messageId = 'msg_running';
        mockQueue.cancelResult = false;

        // Act
        final result = adapter.cancel(messageId);

        // Assert
        expect(result, isFalse);
      });
    });

    group('error type conversion', () {
      test('converts all UploadFailureType values correctly', () async {
        // Test each failure type
        final testCases = <data_types.UploadFailureType, UploadErrorType>{
          data_types.UploadFailureType.fileNotFound: UploadErrorType.fileNotFound,
          data_types.UploadFailureType.unsupportedFormat: UploadErrorType.unsupportedFormat,
          data_types.UploadFailureType.fileTooLarge: UploadErrorType.fileTooLarge,
          data_types.UploadFailureType.networkError: UploadErrorType.networkError,
          data_types.UploadFailureType.serverError: UploadErrorType.serverError,
          data_types.UploadFailureType.processingFailed: UploadErrorType.processingFailed,
          data_types.UploadFailureType.contentMismatch: UploadErrorType.unsupportedFormat,
          data_types.UploadFailureType.unknown: UploadErrorType.unknown,
        };

        for (final entry in testCases.entries) {
          mockQueue.reset();
          mockQueue.enqueueImageResult = data_types.MediaUploadResult.failure(
            messageId: 'test',
            errorMessage: 'error',
            failureType: entry.key,
          );

          final result = await adapter.uploadImage(
            messageId: 'test',
            localFilePath: '/test.jpg',
          );

          result.fold(
            onSuccess: (_) => fail('Expected failure for ${entry.key}'),
            onFailure: (f) {
              final failure = f as MediaUploadFailure;
              expect(
                failure.errorType,
                equals(entry.value),
                reason: 'Failed to convert ${entry.key} to ${entry.value}',
              );
            },
          );
        }
      });
    });
  });
}
