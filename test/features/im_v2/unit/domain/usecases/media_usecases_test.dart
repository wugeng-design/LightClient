import 'dart:typed_data';

import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/media/media_usecases.dart';
import 'package:flutter_test/flutter_test.dart';

// =============================================================================
// Mock MediaValidationService
// =============================================================================

class MockMediaValidationService implements MediaValidationService {
  // 配置返回值
  Result<ValidatedMedia>? imageResult;
  Result<ValidatedMedia>? videoResult;
  Result<ValidatedMedia>? fileResult;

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
  Future<Result<ValidatedMedia>> validateImage(String localFilePath) async {
    validateImageCalls.add(localFilePath);
    return imageResult ?? Result.failureMessage('Not configured');
  }

  @override
  Future<Result<ValidatedMedia>> validateVideo(String localFilePath) async {
    validateVideoCalls.add(localFilePath);
    return videoResult ?? Result.failureMessage('Not configured');
  }

  @override
  Future<Result<ValidatedMedia>> validateFile(String localFilePath) async {
    validateFileCalls.add(localFilePath);
    return fileResult ?? Result.failureMessage('Not configured');
  }
}

void main() {
  group('MediaType', () {
    test('has expected values', () {
      expect(MediaType.values.length, 3);
      expect(MediaType.image.name, 'image');
      expect(MediaType.video.name, 'video');
      expect(MediaType.file.name, 'file');
    });
  });

  group('MediaValidationFailureType', () {
    test('has expected values', () {
      expect(MediaValidationFailureType.values.length, 4);
      expect(MediaValidationFailureType.fileNotFound.name, 'fileNotFound');
      expect(MediaValidationFailureType.unsupportedFormat.name, 'unsupportedFormat');
      expect(MediaValidationFailureType.contentMismatch.name, 'contentMismatch');
      expect(MediaValidationFailureType.fileTooLarge.name, 'fileTooLarge');
    });

    test('all types are not retryable', () {
      for (final type in MediaValidationFailureType.values) {
        expect(type.canRetry, isFalse, reason: '$type should not be retryable');
      }
    });
  });

  group('ValidatedMedia', () {
    test('equality works correctly', () {
      const media1 = ValidatedMedia(
        filePath: '/path/to/image.jpg',
        fileSize: 1024,
        mimeType: 'image/jpeg',
        extension: 'jpg',
        mediaType: MediaType.image,
      );
      const media2 = ValidatedMedia(
        filePath: '/path/to/image.jpg',
        fileSize: 1024,
        mimeType: 'image/jpeg',
        extension: 'jpg',
        mediaType: MediaType.image,
      );
      const media3 = ValidatedMedia(
        filePath: '/path/to/other.png',
        fileSize: 2048,
        mimeType: 'image/png',
        extension: 'png',
        mediaType: MediaType.image,
      );

      expect(media1, equals(media2));
      expect(media1.hashCode, equals(media2.hashCode));
      expect(media1, isNot(equals(media3)));
    });

    test('fileSizeMb calculates correctly', () {
      const media = ValidatedMedia(
        filePath: '/path/to/file.dat',
        fileSize: 5 * 1024 * 1024, // 5MB
        mimeType: 'application/octet-stream',
        extension: 'dat',
        mediaType: MediaType.file,
      );

      expect(media.fileSizeMb, equals(5.0));
    });

    test('fileSizeKb calculates correctly', () {
      const media = ValidatedMedia(
        filePath: '/path/to/file.dat',
        fileSize: 2048, // 2KB
        mimeType: 'application/octet-stream',
        extension: 'dat',
        mediaType: MediaType.file,
      );

      expect(media.fileSizeKb, equals(2.0));
    });

    test('toString returns expected format', () {
      const media = ValidatedMedia(
        filePath: '/path/to/image.jpg',
        fileSize: 1024,
        mimeType: 'image/jpeg',
        extension: 'jpg',
        mediaType: MediaType.image,
      );

      final str = media.toString();
      expect(str, contains('ValidatedMedia'));
      expect(str, contains('filePath: /path/to/image.jpg'));
      expect(str, contains('mimeType: image/jpeg'));
    });
  });

  group('MediaValidationFailure', () {
    test('equality works correctly', () {
      const failure1 = MediaValidationFailure(
        message: '文件不存在',
        failureType: MediaValidationFailureType.fileNotFound,
      );
      const failure2 = MediaValidationFailure(
        message: '文件不存在',
        failureType: MediaValidationFailureType.fileNotFound,
      );
      const failure3 = MediaValidationFailure(
        message: '文件过大',
        failureType: MediaValidationFailureType.fileTooLarge,
      );

      expect(failure1, equals(failure2));
      expect(failure1.hashCode, equals(failure2.hashCode));
      expect(failure1, isNot(equals(failure3)));
    });

    test('toString returns expected format', () {
      const failure = MediaValidationFailure(
        message: '文件不存在',
        failureType: MediaValidationFailureType.fileNotFound,
        code: 'FILE_NOT_FOUND',
      );

      final str = failure.toString();
      expect(str, contains('MediaValidationFailure'));
      expect(str, contains('文件不存在'));
      expect(str, contains('fileNotFound'));
    });
  });

  group('ValidateMediaParams', () {
    test('equality works correctly', () {
      final params1 = ValidateMediaParams(
        filePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );
      final params2 = ValidateMediaParams(
        filePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );
      final params3 = ValidateMediaParams(
        filePath: '/path/to/video.mp4',
        mediaType: MediaType.video,
      );

      expect(params1, equals(params2));
      expect(params1.hashCode, equals(params2.hashCode));
      expect(params1, isNot(equals(params3)));
    });

    test('validate returns failure for empty filePath', () {
      final params = ValidateMediaParams(
        filePath: '',
        mediaType: MediaType.image,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('filePath'));
    });

    test('validate returns success for valid params', () {
      final params = ValidateMediaParams(
        filePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );

      final result = params.validate();
      expect(result.isSuccess, isTrue);
    });

    test('toString returns expected format', () {
      final params = ValidateMediaParams(
        filePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );

      final str = params.toString();
      expect(str, contains('ValidateMediaParams'));
      expect(str, contains('/path/to/image.jpg'));
      expect(str, contains('image'));
    });
  });

  group('ValidateMediaFileUseCase', () {
    late MockMediaValidationService mockService;
    late ValidateMediaFileUseCase useCase;

    setUp(() {
      mockService = MockMediaValidationService();
      useCase = ValidateMediaFileUseCase(mockService);
    });

    tearDown(() {
      mockService.reset();
    });

    test('returns failure for empty filePath', () async {
      final params = ValidateMediaParams(
        filePath: '',
        mediaType: MediaType.image,
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('filePath'));
      expect(mockService.validateImageCalls, isEmpty);
    });

    test('calls validateImage for MediaType.image', () async {
      const expectedMedia = ValidatedMedia(
        filePath: '/path/to/image.jpg',
        fileSize: 1024,
        mimeType: 'image/jpeg',
        extension: 'jpg',
        mediaType: MediaType.image,
      );
      mockService.imageResult = const Result.success(expectedMedia);

      final params = ValidateMediaParams(
        filePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, equals(expectedMedia));
      expect(mockService.validateImageCalls, ['/path/to/image.jpg']);
      expect(mockService.validateVideoCalls, isEmpty);
      expect(mockService.validateFileCalls, isEmpty);
    });

    test('calls validateVideo for MediaType.video', () async {
      const expectedMedia = ValidatedMedia(
        filePath: '/path/to/video.mp4',
        fileSize: 10 * 1024 * 1024,
        mimeType: 'video/mp4',
        extension: 'mp4',
        mediaType: MediaType.video,
      );
      mockService.videoResult = const Result.success(expectedMedia);

      final params = ValidateMediaParams(
        filePath: '/path/to/video.mp4',
        mediaType: MediaType.video,
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, equals(expectedMedia));
      expect(mockService.validateVideoCalls, ['/path/to/video.mp4']);
      expect(mockService.validateImageCalls, isEmpty);
      expect(mockService.validateFileCalls, isEmpty);
    });

    test('calls validateFile for MediaType.file', () async {
      const expectedMedia = ValidatedMedia(
        filePath: '/path/to/document.pdf',
        fileSize: 5 * 1024 * 1024,
        mimeType: 'application/octet-stream',
        extension: 'pdf',
        mediaType: MediaType.file,
      );
      mockService.fileResult = const Result.success(expectedMedia);

      final params = ValidateMediaParams(
        filePath: '/path/to/document.pdf',
        mediaType: MediaType.file,
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, equals(expectedMedia));
      expect(mockService.validateFileCalls, ['/path/to/document.pdf']);
      expect(mockService.validateImageCalls, isEmpty);
      expect(mockService.validateVideoCalls, isEmpty);
    });

    test('propagates failure from service', () async {
      mockService.imageResult = const Result.failure(MediaValidationFailure(
        message: '文件过大',
        failureType: MediaValidationFailureType.fileTooLarge,
        code: 'FILE_TOO_LARGE',
      ));

      final params = ValidateMediaParams(
        filePath: '/path/to/large_image.jpg',
        mediaType: MediaType.image,
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      final failure = result.failureOrNull as MediaValidationFailure;
      expect(failure.message, '文件过大');
      expect(failure.failureType, MediaValidationFailureType.fileTooLarge);
    });
  });

  group('DefaultMediaValidationService', () {
    late DefaultMediaValidationService service;

    setUp(() {
      service = DefaultMediaValidationService(
        supportedImageExtensions: ['.jpg', '.jpeg', '.png', '.gif', '.webp'],
        supportedVideoExtensions: ['.mp4', '.mov', '.avi'],
        maxImageSizeMb: 15,
        maxVideoSizeMb: 50,
        maxFileSizeMb: 20,
      );
    });

    test('validateImage returns failure for non-existent file', () async {
      final result = await service.validateImage('/non/existent/file.jpg');

      expect(result.isFailure, isTrue);
      final failure = result.failureOrNull as MediaValidationFailure;
      expect(failure.failureType, MediaValidationFailureType.fileNotFound);
      expect(failure.message, contains('不存在'));
    });

    test('validateVideo returns failure for non-existent file', () async {
      final result = await service.validateVideo('/non/existent/file.mp4');

      expect(result.isFailure, isTrue);
      final failure = result.failureOrNull as MediaValidationFailure;
      expect(failure.failureType, MediaValidationFailureType.fileNotFound);
    });

    test('validateFile returns failure for non-existent file', () async {
      final result = await service.validateFile('/non/existent/file.pdf');

      expect(result.isFailure, isTrue);
      final failure = result.failureOrNull as MediaValidationFailure;
      expect(failure.failureType, MediaValidationFailureType.fileNotFound);
    });
  });

  // ===========================================================================
  // CompressImageUseCase Tests
  // ===========================================================================

  group('CompressedImage', () {
    test('equality works correctly', () {
      final data = Uint8List.fromList([1, 2, 3, 4, 5]);
      final image1 = CompressedImage(
        data: data,
        width: 800,
        height: 600,
        size: 1024,
        mimeType: 'image/jpeg',
      );
      final image2 = CompressedImage(
        data: data,
        width: 800,
        height: 600,
        size: 1024,
        mimeType: 'image/jpeg',
      );
      final image3 = CompressedImage(
        data: data,
        width: 1920,
        height: 1080,
        size: 2048,
        mimeType: 'image/png',
      );

      expect(image1, equals(image2));
      expect(image1.hashCode, equals(image2.hashCode));
      expect(image1, isNot(equals(image3)));
    });

    test('aspectRatio calculates correctly', () {
      final image = CompressedImage(
        data: Uint8List(0),
        width: 1920,
        height: 1080,
        size: 1024,
        mimeType: 'image/jpeg',
      );

      expect(image.aspectRatio, closeTo(1.777, 0.01));
    });

    test('aspectRatio returns 1.0 for zero height', () {
      final image = CompressedImage(
        data: Uint8List(0),
        width: 100,
        height: 0,
        size: 1024,
        mimeType: 'image/jpeg',
      );

      expect(image.aspectRatio, 1.0);
    });

    test('sizeKb and sizeMb calculate correctly', () {
      final image = CompressedImage(
        data: Uint8List(0),
        width: 100,
        height: 100,
        size: 2 * 1024 * 1024, // 2MB
        mimeType: 'image/jpeg',
      );

      expect(image.sizeKb, 2048.0);
      expect(image.sizeMb, 2.0);
    });

    test('toString returns expected format', () {
      final image = CompressedImage(
        data: Uint8List(0),
        width: 800,
        height: 600,
        size: 102400,
        mimeType: 'image/jpeg',
      );

      final str = image.toString();
      expect(str, contains('CompressedImage'));
      expect(str, contains('800x600'));
      expect(str, contains('100.0KB'));
    });
  });

  group('CompressImageParams', () {
    test('validate returns failure for empty data', () {
      final params = CompressImageParams(
        data: Uint8List(0),
        filename: 'image.jpg',
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('data'));
    });

    test('validate returns failure for empty filename', () {
      final params = CompressImageParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: '',
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('filename'));
    });

    test('validate returns failure for invalid quality', () {
      final params = CompressImageParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
        quality: 150,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('quality'));
    });

    test('validate returns failure for negative quality', () {
      final params = CompressImageParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
        quality: -1,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
    });

    test('validate returns failure for non-positive maxWidth', () {
      final params = CompressImageParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
        maxWidth: 0,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('maxWidth'));
    });

    test('validate returns failure for non-positive maxHeight', () {
      final params = CompressImageParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
        maxHeight: -100,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('maxHeight'));
    });

    test('validate returns success for valid params', () {
      final params = CompressImageParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
        quality: 85,
        maxWidth: 1920,
        maxHeight: 1080,
      );

      final result = params.validate();
      expect(result.isSuccess, isTrue);
    });

    test('validate allows null optional params', () {
      final params = CompressImageParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
      );

      final result = params.validate();
      expect(result.isSuccess, isTrue);
    });

    test('toString returns expected format', () {
      final params = CompressImageParams(
        data: Uint8List(1024),
        filename: 'image.jpg',
        quality: 85,
      );

      final str = params.toString();
      expect(str, contains('CompressImageParams'));
      expect(str, contains('image.jpg'));
      expect(str, contains('quality: 85'));
    });
  });

  group('GenerateThumbnailParams', () {
    test('validate returns failure for empty data', () {
      final params = GenerateThumbnailParams(
        data: Uint8List(0),
        filename: 'image.jpg',
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
    });

    test('validate returns failure for empty filename', () {
      final params = GenerateThumbnailParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: '',
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
    });

    test('validate returns failure for non-positive maxSize', () {
      final params = GenerateThumbnailParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
        maxSize: 0,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('maxSize'));
    });

    test('validate returns success for valid params', () {
      final params = GenerateThumbnailParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
        maxSize: 200,
      );

      final result = params.validate();
      expect(result.isSuccess, isTrue);
    });
  });

  group('CompressImageUseCase', () {
    late MockImageProcessingService mockService;
    late CompressImageUseCase useCase;

    setUp(() {
      mockService = MockImageProcessingService();
      useCase = CompressImageUseCase(mockService);
    });

    tearDown(() {
      mockService.reset();
    });

    test('returns failure for empty data', () async {
      final params = CompressImageParams(
        data: Uint8List(0),
        filename: 'image.jpg',
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      expect(mockService.compressCalls, isEmpty);
    });

    test('calls compress on service with correct params', () async {
      final inputData = Uint8List.fromList([1, 2, 3, 4, 5]);
      final expectedResult = CompressedImage(
        data: Uint8List.fromList([1, 2]),
        width: 800,
        height: 600,
        size: 2,
        mimeType: 'image/jpeg',
      );
      mockService.compressResult = Result.success(expectedResult);

      final params = CompressImageParams(
        data: inputData,
        filename: 'photo.jpg',
        quality: 85,
        maxWidth: 1920,
        maxHeight: 1080,
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, equals(expectedResult));
      expect(mockService.compressCalls.length, 1);
      expect(mockService.compressCalls.first['filename'], 'photo.jpg');
      expect(mockService.compressCalls.first['quality'], 85);
      expect(mockService.compressCalls.first['maxWidth'], 1920);
      expect(mockService.compressCalls.first['maxHeight'], 1080);
    });

    test('propagates failure from service', () async {
      mockService.compressResult = Result.failureMessage('Compression failed');

      final params = CompressImageParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, 'Compression failed');
    });
  });

  group('GenerateThumbnailUseCase', () {
    late MockImageProcessingService mockService;
    late GenerateThumbnailUseCase useCase;

    setUp(() {
      mockService = MockImageProcessingService();
      useCase = GenerateThumbnailUseCase(mockService);
    });

    tearDown(() {
      mockService.reset();
    });

    test('returns failure for empty data', () async {
      final params = GenerateThumbnailParams(
        data: Uint8List(0),
        filename: 'image.jpg',
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      expect(mockService.thumbnailCalls, isEmpty);
    });

    test('calls generateThumbnail on service with correct params', () async {
      final inputData = Uint8List.fromList([1, 2, 3, 4, 5]);
      final expectedResult = CompressedImage(
        data: Uint8List.fromList([1]),
        width: 200,
        height: 150,
        size: 1,
        mimeType: 'image/jpeg',
      );
      mockService.thumbnailResult = Result.success(expectedResult);

      final params = GenerateThumbnailParams(
        data: inputData,
        filename: 'photo.jpg',
        maxSize: 200,
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, equals(expectedResult));
      expect(mockService.thumbnailCalls.length, 1);
      expect(mockService.thumbnailCalls.first['filename'], 'photo.jpg');
      expect(mockService.thumbnailCalls.first['maxSize'], 200);
    });

    test('propagates failure from service', () async {
      mockService.thumbnailResult = Result.failureMessage('Thumbnail failed');

      final params = GenerateThumbnailParams(
        data: Uint8List.fromList([1, 2, 3]),
        filename: 'image.jpg',
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, 'Thumbnail failed');
    });
  });

  group('DefaultImageProcessingService', () {
    late DefaultImageProcessingService service;

    setUp(() {
      service = DefaultImageProcessingService();
    });

    test('compress returns success with original data', () async {
      final data = Uint8List.fromList([1, 2, 3, 4, 5]);

      final result = await service.compress(
        data: data,
        filename: 'test.jpg',
      );

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull?.data, equals(data));
      expect(result.dataOrNull?.mimeType, 'image/jpeg');
    });

    test('compress returns correct mime type for png', () async {
      final data = Uint8List.fromList([1, 2, 3]);

      final result = await service.compress(
        data: data,
        filename: 'test.png',
      );

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull?.mimeType, 'image/png');
    });

    test('generateThumbnail returns success', () async {
      final data = Uint8List.fromList([1, 2, 3]);

      final result = await service.generateThumbnail(
        data: data,
        filename: 'test.webp',
      );

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull?.mimeType, 'image/webp');
    });

    test('getImageDimensions returns (0, 0)', () async {
      final data = Uint8List.fromList([1, 2, 3]);

      final result = await service.getImageDimensions(data);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, (0, 0));
    });
  });

  // ===========================================================================
  // Upload UseCase Tests
  // ===========================================================================
  _runUploadUseCaseTests();
}

// =============================================================================
// Mock ImageProcessingService
// =============================================================================

class MockImageProcessingService implements ImageProcessingService {
  Result<CompressedImage>? compressResult;
  Result<CompressedImage>? thumbnailResult;
  Result<(int, int)>? dimensionsResult;

  final List<Map<String, dynamic>> compressCalls = [];
  final List<Map<String, dynamic>> thumbnailCalls = [];
  final List<Uint8List> dimensionsCalls = [];

  void reset() {
    compressResult = null;
    thumbnailResult = null;
    dimensionsResult = null;
    compressCalls.clear();
    thumbnailCalls.clear();
    dimensionsCalls.clear();
  }

  @override
  Future<Result<CompressedImage>> compress({
    required Uint8List data,
    required String filename,
    int? quality,
    int? maxWidth,
    int? maxHeight,
  }) async {
    compressCalls.add({
      'data': data,
      'filename': filename,
      'quality': quality,
      'maxWidth': maxWidth,
      'maxHeight': maxHeight,
    });
    return compressResult ?? Result.failureMessage('Not configured');
  }

  @override
  Future<Result<CompressedImage>> generateThumbnail({
    required Uint8List data,
    required String filename,
    int? maxSize,
  }) async {
    thumbnailCalls.add({
      'data': data,
      'filename': filename,
      'maxSize': maxSize,
    });
    return thumbnailResult ?? Result.failureMessage('Not configured');
  }

  @override
  Future<Result<(int, int)>> getImageDimensions(Uint8List data) async {
    dimensionsCalls.add(data);
    return dimensionsResult ?? const Result.success((0, 0));
  }
}

// =============================================================================
// Mock MediaUploadService
// =============================================================================

class MockMediaUploadService implements MediaUploadService {
  Result<MediaUploadedResult>? uploadImageResult;
  Result<MediaUploadedResult>? uploadVideoResult;
  Result<MediaUploadedResult>? uploadFileResult;
  Result<MediaUploadedResult>? retryResult;
  bool cancelResult = true;

  final List<Map<String, dynamic>> uploadImageCalls = [];
  final List<Map<String, dynamic>> uploadVideoCalls = [];
  final List<Map<String, dynamic>> uploadFileCalls = [];
  final List<Map<String, dynamic>> retryCalls = [];
  final List<String> cancelCalls = [];

  void reset() {
    uploadImageResult = null;
    uploadVideoResult = null;
    uploadFileResult = null;
    retryResult = null;
    cancelResult = true;
    uploadImageCalls.clear();
    uploadVideoCalls.clear();
    uploadFileCalls.clear();
    retryCalls.clear();
    cancelCalls.clear();
  }

  @override
  Future<Result<MediaUploadedResult>> uploadImage({
    required String messageId,
    required String localFilePath,
    UploadProgressCallback? onProgress,
  }) async {
    uploadImageCalls.add({
      'messageId': messageId,
      'localFilePath': localFilePath,
    });
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    return uploadImageResult ??
        Result.success(MediaUploadedResult(
          messageId: messageId,
          remoteUrl: 'https://example.com/$messageId.jpg',
        ));
  }

  @override
  Future<Result<MediaUploadedResult>> uploadVideo({
    required String messageId,
    required String localFilePath,
    UploadProgressCallback? onProgress,
  }) async {
    uploadVideoCalls.add({
      'messageId': messageId,
      'localFilePath': localFilePath,
    });
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    return uploadVideoResult ??
        Result.success(MediaUploadedResult(
          messageId: messageId,
          remoteUrl: 'https://example.com/$messageId.mp4',
        ));
  }

  @override
  Future<Result<MediaUploadedResult>> uploadFile({
    required String messageId,
    required String localFilePath,
    required String mimeType,
    UploadProgressCallback? onProgress,
  }) async {
    uploadFileCalls.add({
      'messageId': messageId,
      'localFilePath': localFilePath,
      'mimeType': mimeType,
    });
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    return uploadFileResult ??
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
    retryCalls.add({
      'messageId': messageId,
      'localFilePath': localFilePath,
      'mediaType': mediaType,
      'mimeType': mimeType,
    });
    return retryResult ??
        Result.success(MediaUploadedResult(
          messageId: messageId,
          remoteUrl: 'https://example.com/retry_$messageId',
        ));
  }

  @override
  bool cancel(String messageId) {
    cancelCalls.add(messageId);
    return cancelResult;
  }
}

// =============================================================================
// Upload UseCase Tests
// =============================================================================

void _runUploadUseCaseTests() {
  group('UploadErrorType', () {
    test('has expected values', () {
      expect(UploadErrorType.values.length, 8);
    });

    test('retryable types return canRetry true', () {
      expect(UploadErrorType.networkError.canRetry, isTrue);
      expect(UploadErrorType.serverError.canRetry, isTrue);
      expect(UploadErrorType.processingFailed.canRetry, isTrue);
    });

    test('non-retryable types return canRetry false', () {
      expect(UploadErrorType.fileNotFound.canRetry, isFalse);
      expect(UploadErrorType.unsupportedFormat.canRetry, isFalse);
      expect(UploadErrorType.fileTooLarge.canRetry, isFalse);
      expect(UploadErrorType.cancelled.canRetry, isFalse);
      expect(UploadErrorType.unknown.canRetry, isFalse);
    });
  });

  group('MediaUploadedResult', () {
    test('equality works correctly', () {
      const result1 = MediaUploadedResult(
        messageId: 'msg_1',
        remoteUrl: 'https://example.com/file.jpg',
        thumbnailUrl: 'https://example.com/thumb.jpg',
      );
      const result2 = MediaUploadedResult(
        messageId: 'msg_1',
        remoteUrl: 'https://example.com/file.jpg',
        thumbnailUrl: 'https://example.com/thumb.jpg',
      );
      const result3 = MediaUploadedResult(
        messageId: 'msg_2',
        remoteUrl: 'https://example.com/other.jpg',
      );

      expect(result1, equals(result2));
      expect(result1.hashCode, equals(result2.hashCode));
      expect(result1, isNot(equals(result3)));
    });

    test('toString returns expected format', () {
      const result = MediaUploadedResult(
        messageId: 'msg_1',
        remoteUrl: 'https://example.com/file.jpg',
      );

      final str = result.toString();
      expect(str, contains('MediaUploadedResult'));
      expect(str, contains('msg_1'));
      expect(str, contains('https://example.com/file.jpg'));
    });
  });

  group('MediaUploadFailure', () {
    test('canRetry reflects error type', () {
      const retryable = MediaUploadFailure(
        messageId: 'msg_1',
        message: 'Network error',
        errorType: UploadErrorType.networkError,
      );
      const nonRetryable = MediaUploadFailure(
        messageId: 'msg_1',
        message: 'File not found',
        errorType: UploadErrorType.fileNotFound,
      );

      expect(retryable.canRetry, isTrue);
      expect(nonRetryable.canRetry, isFalse);
    });

    test('toString returns expected format', () {
      const failure = MediaUploadFailure(
        messageId: 'msg_1',
        message: 'Network error',
        errorType: UploadErrorType.networkError,
      );

      final str = failure.toString();
      expect(str, contains('MediaUploadFailure'));
      expect(str, contains('msg_1'));
      expect(str, contains('networkError'));
      expect(str, contains('canRetry: true'));
    });
  });

  group('UploadMediaParams', () {
    test('validate returns failure for empty messageId', () {
      final params = UploadMediaParams(
        messageId: '',
        localFilePath: '/path/to/file.jpg',
        mediaType: MediaType.image,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('messageId'));
    });

    test('validate returns failure for empty localFilePath', () {
      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '',
        mediaType: MediaType.image,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('localFilePath'));
    });

    test('validate returns failure for file type without mimeType', () {
      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/file.pdf',
        mediaType: MediaType.file,
      );

      final result = params.validate();
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull?.message, contains('mimeType'));
    });

    test('validate returns success for valid image params', () {
      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );

      final result = params.validate();
      expect(result.isSuccess, isTrue);
    });

    test('validate returns success for valid file params with mimeType', () {
      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/file.pdf',
        mediaType: MediaType.file,
        mimeType: 'application/pdf',
      );

      final result = params.validate();
      expect(result.isSuccess, isTrue);
    });
  });

  group('UploadMediaUseCase', () {
    late MockMediaUploadService mockService;
    late UploadMediaUseCase useCase;

    setUp(() {
      mockService = MockMediaUploadService();
      useCase = UploadMediaUseCase(mockService);
    });

    tearDown(() {
      mockService.reset();
    });

    test('returns failure for empty messageId', () async {
      final params = UploadMediaParams(
        messageId: '',
        localFilePath: '/path/to/file.jpg',
        mediaType: MediaType.image,
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      expect(mockService.uploadImageCalls, isEmpty);
    });

    test('calls uploadImage for image type', () async {
      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(mockService.uploadImageCalls.length, 1);
      expect(mockService.uploadImageCalls.first['messageId'], 'msg_1');
      expect(mockService.uploadVideoCalls, isEmpty);
      expect(mockService.uploadFileCalls, isEmpty);
    });

    test('calls uploadVideo for video type', () async {
      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/video.mp4',
        mediaType: MediaType.video,
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(mockService.uploadVideoCalls.length, 1);
      expect(mockService.uploadImageCalls, isEmpty);
    });

    test('calls uploadFile for file type', () async {
      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/doc.pdf',
        mediaType: MediaType.file,
        mimeType: 'application/pdf',
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(mockService.uploadFileCalls.length, 1);
      expect(mockService.uploadFileCalls.first['mimeType'], 'application/pdf');
    });

    test('invokes progress callback', () async {
      final progressValues = <double>[];

      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
        onProgress: (p) => progressValues.add(p),
      );

      await useCase.execute(params);

      expect(progressValues, [0.5, 1.0]);
    });

    test('propagates failure from service', () async {
      mockService.uploadImageResult = const Result.failure(MediaUploadFailure(
        messageId: 'msg_1',
        message: 'Network error',
        errorType: UploadErrorType.networkError,
      ));

      final params = UploadMediaParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      final failure = result.failureOrNull as MediaUploadFailure;
      expect(failure.canRetry, isTrue);
    });
  });

  group('RetryUploadUseCase', () {
    late MockMediaUploadService mockService;
    late RetryUploadUseCase useCase;

    setUp(() {
      mockService = MockMediaUploadService();
      useCase = RetryUploadUseCase(mockService);
    });

    tearDown(() {
      mockService.reset();
    });

    test('returns failure for empty messageId', () async {
      final params = RetryUploadParams(
        messageId: '',
        localFilePath: '/path/to/file.jpg',
        mediaType: MediaType.image,
      );

      final result = await useCase.execute(params);

      expect(result.isFailure, isTrue);
      expect(mockService.retryCalls, isEmpty);
    });

    test('calls retry on service with correct params', () async {
      final params = RetryUploadParams(
        messageId: 'msg_1',
        localFilePath: '/path/to/image.jpg',
        mediaType: MediaType.image,
      );

      final result = await useCase.execute(params);

      expect(result.isSuccess, isTrue);
      expect(mockService.retryCalls.length, 1);
      expect(mockService.retryCalls.first['messageId'], 'msg_1');
      expect(mockService.retryCalls.first['mediaType'], MediaType.image);
    });
  });

  group('CancelUploadUseCase', () {
    late MockMediaUploadService mockService;
    late CancelUploadUseCase useCase;

    setUp(() {
      mockService = MockMediaUploadService();
      useCase = CancelUploadUseCase(mockService);
    });

    tearDown(() {
      mockService.reset();
    });

    test('returns failure for empty messageId', () async {
      final result = await useCase.execute('');

      expect(result.isFailure, isTrue);
      expect(mockService.cancelCalls, isEmpty);
    });

    test('calls cancel on service', () async {
      final result = await useCase.execute('msg_1');

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, isTrue);
      expect(mockService.cancelCalls, ['msg_1']);
    });

    test('returns false when cancel fails', () async {
      mockService.cancelResult = false;

      final result = await useCase.execute('msg_1');

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, isFalse);
    });
  });

  group('DefaultMediaUploadService', () {
    late DefaultMediaUploadService service;

    setUp(() {
      service = DefaultMediaUploadService();
    });

    test('uploadImage returns success', () async {
      final result = await service.uploadImage(
        messageId: 'msg_1',
        localFilePath: '/path/to/image.jpg',
      );

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull?.messageId, 'msg_1');
      expect(result.dataOrNull?.remoteUrl, contains('msg_1.jpg'));
    });

    test('uploadVideo returns success', () async {
      final result = await service.uploadVideo(
        messageId: 'msg_1',
        localFilePath: '/path/to/video.mp4',
      );

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull?.remoteUrl, contains('msg_1.mp4'));
    });

    test('uploadFile returns success', () async {
      final result = await service.uploadFile(
        messageId: 'msg_1',
        localFilePath: '/path/to/doc.pdf',
        mimeType: 'application/pdf',
      );

      expect(result.isSuccess, isTrue);
    });

    test('cancel adds to cancelledIds', () async {
      final cancelled = service.cancel('msg_1');

      expect(cancelled, isTrue);
      expect(service.cancelledIds, ['msg_1']);
    });
  });
}
