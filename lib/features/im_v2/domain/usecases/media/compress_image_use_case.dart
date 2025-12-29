import 'dart:typed_data';

import '../../core/result.dart';
import '../../core/use_case.dart';

/// 图片压缩结果
///
/// 包含压缩后的图片数据和元信息
class CompressedImage {
  const CompressedImage({
    required this.data,
    required this.width,
    required this.height,
    required this.size,
    required this.mimeType,
  });

  /// 压缩后的图片数据
  final Uint8List data;

  /// 图片宽度
  final int width;

  /// 图片高度
  final int height;

  /// 文件大小（字节）
  final int size;

  /// MIME 类型
  final String mimeType;

  /// 宽高比
  double get aspectRatio => height > 0 ? width / height : 1.0;

  /// 文件大小（KB）
  double get sizeKb => size / 1024;

  /// 文件大小（MB）
  double get sizeMb => size / 1024 / 1024;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CompressedImage &&
          runtimeType == other.runtimeType &&
          width == other.width &&
          height == other.height &&
          size == other.size &&
          mimeType == other.mimeType;

  @override
  int get hashCode =>
      width.hashCode ^ height.hashCode ^ size.hashCode ^ mimeType.hashCode;

  @override
  String toString() => 'CompressedImage('
      '${width}x$height, '
      '${sizeKb.toStringAsFixed(1)}KB, '
      'mimeType: $mimeType)';
}

/// 图片处理服务接口（Domain 层抽象）
///
/// 由 Data 层的 ImageProcessor 实现
abstract class ImageProcessingService {
  /// 压缩图片
  ///
  /// [data] 原始图片数据
  /// [filename] 文件名（用于确定格式）
  /// [quality] 压缩质量 (0-100)
  /// [maxWidth] 最大宽度
  /// [maxHeight] 最大高度
  Future<Result<CompressedImage>> compress({
    required Uint8List data,
    required String filename,
    int? quality,
    int? maxWidth,
    int? maxHeight,
  });

  /// 生成缩略图
  ///
  /// [data] 原始图片数据
  /// [filename] 文件名
  /// [maxSize] 缩略图最大尺寸
  Future<Result<CompressedImage>> generateThumbnail({
    required Uint8List data,
    required String filename,
    int? maxSize,
  });

  /// 获取图片尺寸
  ///
  /// [data] 图片数据
  Future<Result<(int, int)>> getImageDimensions(Uint8List data);
}

/// 图片压缩参数
class CompressImageParams extends ValidatableParams {
  CompressImageParams({
    required this.data,
    required this.filename,
    this.quality,
    this.maxWidth,
    this.maxHeight,
  });

  /// 原始图片数据
  final Uint8List data;

  /// 文件名（用于确定输出格式）
  final String filename;

  /// 压缩质量 (0-100)，null 表示使用默认值
  final int? quality;

  /// 最大宽度，null 表示不限制
  final int? maxWidth;

  /// 最大高度，null 表示不限制
  final int? maxHeight;

  @override
  Result<void> validate() {
    if (data.isEmpty) {
      return Result.failureMessage('image data cannot be empty');
    }
    if (filename.isEmpty) {
      return Result.failureMessage('filename cannot be empty');
    }
    if (quality != null && (quality! < 0 || quality! > 100)) {
      return Result.failureMessage('quality must be between 0 and 100');
    }
    if (maxWidth != null && maxWidth! <= 0) {
      return Result.failureMessage('maxWidth must be positive');
    }
    if (maxHeight != null && maxHeight! <= 0) {
      return Result.failureMessage('maxHeight must be positive');
    }
    return Result.success(null);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CompressImageParams &&
          runtimeType == other.runtimeType &&
          filename == other.filename &&
          quality == other.quality &&
          maxWidth == other.maxWidth &&
          maxHeight == other.maxHeight &&
          data.length == other.data.length;

  @override
  int get hashCode =>
      filename.hashCode ^
      quality.hashCode ^
      maxWidth.hashCode ^
      maxHeight.hashCode ^
      data.length.hashCode;

  @override
  String toString() => 'CompressImageParams('
      'filename: $filename, '
      'dataSize: ${(data.length / 1024).toStringAsFixed(1)}KB, '
      'quality: $quality, '
      'maxWidth: $maxWidth, '
      'maxHeight: $maxHeight)';
}

/// 压缩图片 UseCase
///
/// 压缩图片以减少文件大小，同时保持可接受的质量。
///
/// **适用场景**:
/// - 发送图片消息前压缩原图
/// - 控制上传文件大小
///
/// **输入**: [CompressImageParams] 包含图片数据和压缩参数
/// **输出**: `Result<CompressedImage>` 压缩后的图片数据和元信息
///
/// **使用示例**:
/// ```dart
/// final useCase = CompressImageUseCase(processingService);
/// final result = await useCase.execute(CompressImageParams(
///   data: imageBytes,
///   filename: 'photo.jpg',
///   quality: 85,
///   maxWidth: 1920,
/// ));
/// result.fold(
///   onSuccess: (image) => print('压缩完成: ${image.sizeKb}KB'),
///   onFailure: (f) => print('压缩失败: ${f.message}'),
/// );
/// ```
class CompressImageUseCase
    extends ValidatedUseCase<CompressImageParams, CompressedImage> {
  CompressImageUseCase(this._processingService);

  final ImageProcessingService _processingService;

  @override
  Future<Result<CompressedImage>> executeValidated(
      CompressImageParams params) async {
    return _processingService.compress(
      data: params.data,
      filename: params.filename,
      quality: params.quality,
      maxWidth: params.maxWidth,
      maxHeight: params.maxHeight,
    );
  }
}

/// 缩略图生成参数
class GenerateThumbnailParams extends ValidatableParams {
  GenerateThumbnailParams({
    required this.data,
    required this.filename,
    this.maxSize,
  });

  /// 原始图片数据
  final Uint8List data;

  /// 文件名
  final String filename;

  /// 缩略图最大尺寸，null 表示使用默认值
  final int? maxSize;

  @override
  Result<void> validate() {
    if (data.isEmpty) {
      return Result.failureMessage('image data cannot be empty');
    }
    if (filename.isEmpty) {
      return Result.failureMessage('filename cannot be empty');
    }
    if (maxSize != null && maxSize! <= 0) {
      return Result.failureMessage('maxSize must be positive');
    }
    return Result.success(null);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GenerateThumbnailParams &&
          runtimeType == other.runtimeType &&
          filename == other.filename &&
          maxSize == other.maxSize &&
          data.length == other.data.length;

  @override
  int get hashCode =>
      filename.hashCode ^ maxSize.hashCode ^ data.length.hashCode;

  @override
  String toString() => 'GenerateThumbnailParams('
      'filename: $filename, '
      'dataSize: ${(data.length / 1024).toStringAsFixed(1)}KB, '
      'maxSize: $maxSize)';
}

/// 生成缩略图 UseCase
///
/// 生成小尺寸的预览图，用于消息列表展示。
///
/// **适用场景**:
/// - 生成图片消息的预览缩略图
/// - 生成视频封面的缩略图
///
/// **输入**: [GenerateThumbnailParams] 包含图片数据和尺寸参数
/// **输出**: `Result<CompressedImage>` 缩略图数据和元信息
///
/// **使用示例**:
/// ```dart
/// final useCase = GenerateThumbnailUseCase(processingService);
/// final result = await useCase.execute(GenerateThumbnailParams(
///   data: imageBytes,
///   filename: 'photo.jpg',
///   maxSize: 200,
/// ));
/// result.fold(
///   onSuccess: (thumb) => print('缩略图: ${thumb.width}x${thumb.height}'),
///   onFailure: (f) => print('生成失败: ${f.message}'),
/// );
/// ```
class GenerateThumbnailUseCase
    extends ValidatedUseCase<GenerateThumbnailParams, CompressedImage> {
  GenerateThumbnailUseCase(this._processingService);

  final ImageProcessingService _processingService;

  @override
  Future<Result<CompressedImage>> executeValidated(
      GenerateThumbnailParams params) async {
    return _processingService.generateThumbnail(
      data: params.data,
      filename: params.filename,
      maxSize: params.maxSize,
    );
  }
}

/// 图片处理服务的默认实现
///
/// 用于测试或简单场景，实际应用中应使用 Data 层的 ImageProcessor
class DefaultImageProcessingService implements ImageProcessingService {
  @override
  Future<Result<CompressedImage>> compress({
    required Uint8List data,
    required String filename,
    int? quality,
    int? maxWidth,
    int? maxHeight,
  }) async {
    // 默认实现：不做压缩，直接返回原数据
    // 实际实现应在 Data 层使用 flutter_image_compress
    return Result.success(CompressedImage(
      data: data,
      width: 0, // 需要实际解析
      height: 0,
      size: data.length,
      mimeType: _getMimeType(filename),
    ));
  }

  @override
  Future<Result<CompressedImage>> generateThumbnail({
    required Uint8List data,
    required String filename,
    int? maxSize,
  }) async {
    // 默认实现：不做处理，直接返回原数据
    return Result.success(CompressedImage(
      data: data,
      width: 0,
      height: 0,
      size: data.length,
      mimeType: _getMimeType(filename),
    ));
  }

  @override
  Future<Result<(int, int)>> getImageDimensions(Uint8List data) async {
    // 默认实现：返回未知尺寸
    return const Result.success((0, 0));
  }

  String _getMimeType(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    switch (ext) {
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
}
