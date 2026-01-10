/// ImageProcessor 适配器
///
/// 将 Data 层的 [ImageProcessor] 适配为 Domain 层的 [ImageProcessingService] 接口。
///
/// **Clean Architecture 说明**:
/// - Domain 层定义接口 (ImageProcessingService)
/// - Data 层提供实现 (ImageProcessor)
/// - 适配器桥接两者，将 nullable 返回值转换为 Result 模式
library;

import 'dart:typed_data';

import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/media/compress_image_use_case.dart';
import '../processing/image_processor.dart';

/// ImageProcessor 到 ImageProcessingService 的适配器
///
/// 将 [ImageProcessor] 的可空返回值转换为 Domain 层需要的 [Result<T>] 模式
class ImageProcessorAdapter implements ImageProcessingService {
  ImageProcessorAdapter(this._processor);

  final ImageProcessor _processor;

  @override
  Future<Result<CompressedImage>> compress({
    required Uint8List data,
    required String filename,
    int? quality,
    int? maxWidth,
    int? maxHeight,
  }) async {
    final result = await _processor.compressBytes(
      data: data,
      filename: filename,
      quality: quality,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );

    return _convertResult(result, '压缩图片失败');
  }

  @override
  Future<Result<CompressedImage>> generateThumbnail({
    required Uint8List data,
    required String filename,
    int? maxSize,
  }) async {
    final result = await _processor.generateThumbnailBytes(
      data: data,
      filename: filename,
      maxSize: maxSize,
    );

    return _convertResult(result, '生成缩略图失败');
  }

  @override
  Future<Result<(int, int)>> getImageDimensions(Uint8List data) async {
    try {
      final dimensions = await _processor.getImageDimensionsFromBytes(data);

      // (0, 0) 表示解析失败
      if (dimensions.$1 == 0 && dimensions.$2 == 0) {
        return Result.failureMessage('无法解析图片尺寸');
      }

      return Result.success(dimensions);
    } catch (e) {
      return Result.failureMessage('获取图片尺寸失败: $e');
    }
  }

  /// 将 ImageProcessResult? 转换为 Result<CompressedImage>
  Result<CompressedImage> _convertResult(
    ImageProcessResult? result,
    String errorMessage,
  ) {
    if (result != null) {
      return Result.success(CompressedImage(
        data: result.data,
        width: result.width,
        height: result.height,
        size: result.size,
        mimeType: result.mimeType,
      ));
    } else {
      return Result.failureMessage(errorMessage);
    }
  }
}
