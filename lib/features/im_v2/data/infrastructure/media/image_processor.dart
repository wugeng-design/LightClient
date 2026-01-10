/// 图片处理服务
///
/// 职责：
/// - 图片压缩（控制文件大小和质量）
/// - 缩略图生成（用于预览）
/// - 获取图片尺寸信息
///
/// 使用场景：
/// - 发送图片消息前压缩原图
/// - 生成缩略图嵌入消息
/// - 获取尺寸用于消息展示
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show Uint8List, compute;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/media/image_header_parser.dart';

/// 图片处理结果
class ImageProcessResult {
  /// 处理后的图片数据
  final Uint8List data;

  /// 图片宽度
  final int width;

  /// 图片高度
  final int height;

  /// 文件大小（字节）
  final int size;

  /// MIME 类型
  final String mimeType;

  const ImageProcessResult({
    required this.data,
    required this.width,
    required this.height,
    required this.size,
    required this.mimeType,
  });

  /// 宽高比
  double get aspectRatio => width / height;

  @override
  String toString() =>
      'ImageProcessResult(${width}x$height, ${(size / 1024).toStringAsFixed(1)}KB)';
}

/// 图片处理服务
class ImageProcessor {
  final ImConfig _config;

  ImageProcessor({required ImConfig config}) : _config = config;

  /// 压缩图片
  ///
  /// [inputFile] 输入文件
  /// [quality] 压缩质量 (0-100)，默认使用配置值
  /// [maxWidth] 最大宽度，null 表示不限制
  /// [maxHeight] 最大高度，null 表示不限制
  Future<ImageProcessResult?> compress({
    required File inputFile,
    int? quality,
    int? maxWidth,
    int? maxHeight,
  }) async {
    try {
      final inputBytes = await inputFile.readAsBytes();
      return await compressBytes(
        data: inputBytes,
        filename: path.basename(inputFile.path),
        quality: quality,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      );
    } catch (e) {
      imLogError('压缩失败', tag: 'ImageProcessor', error: e);
      return null;
    }
  }

  /// 压缩图片（从字节数组）
  ///
  /// [data] 输入图片数据
  /// [filename] 文件名（用于确定格式）
  /// [quality] 压缩质量 (0-100)
  /// [maxWidth] 最大宽度
  /// [maxHeight] 最大高度
  Future<ImageProcessResult?> compressBytes({
    required Uint8List data,
    required String filename,
    int? quality,
    int? maxWidth,
    int? maxHeight,
  }) async {
    try {
      final effectiveQuality = quality ?? _config.imImageCompressionQuality;
      final format = _getCompressFormat(filename);
      final mimeType = _getMimeType(format);

      imLog('压缩 $filename (${(data.length / 1024).toStringAsFixed(1)}KB, quality: $effectiveQuality)',
          tag: 'ImageProcessor');

      // 使用 flutter_image_compress
      final result = await FlutterImageCompress.compressWithList(
        data,
        minWidth: maxWidth ?? 1920,
        minHeight: maxHeight ?? 1920,
        quality: effectiveQuality,
        format: format,
      );

      // 获取图片尺寸
      final dimensions = await _getImageDimensions(result);

      imLogSuccess('压缩完成 ${dimensions.$1}x${dimensions.$2} → ${(result.length / 1024).toStringAsFixed(1)}KB',
          tag: 'ImageProcessor');

      return ImageProcessResult(
        data: result,
        width: dimensions.$1,
        height: dimensions.$2,
        size: result.length,
        mimeType: mimeType,
      );
    } catch (e) {
      imLogError('压缩失败', tag: 'ImageProcessor', error: e);
      return null;
    }
  }

  /// 生成缩略图
  ///
  /// [inputFile] 输入文件
  /// [maxSize] 缩略图最大尺寸，默认使用配置值
  Future<ImageProcessResult?> generateThumbnail({
    required File inputFile,
    int? maxSize,
  }) async {
    try {
      final inputBytes = await inputFile.readAsBytes();
      return await generateThumbnailBytes(
        data: inputBytes,
        filename: path.basename(inputFile.path),
        maxSize: maxSize,
      );
    } catch (e) {
      imLogError('生成缩略图失败', tag: 'ImageProcessor', error: e);
      return null;
    }
  }

  /// 生成缩略图（从字节数组）
  ///
  /// [data] 输入图片数据
  /// [filename] 文件名
  /// [maxSize] 缩略图最大尺寸
  Future<ImageProcessResult?> generateThumbnailBytes({
    required Uint8List data,
    required String filename,
    int? maxSize,
  }) async {
    try {
      final effectiveMaxSize = maxSize ?? _config.imThumbnailMaxSize;
      final format = _getCompressFormat(filename);
      final mimeType = _getMimeType(format);

      imLog('生成缩略图 $filename (max: $effectiveMaxSize)', tag: 'ImageProcessor');

      // 使用较低质量生成缩略图
      final result = await FlutterImageCompress.compressWithList(
        data,
        minWidth: effectiveMaxSize,
        minHeight: effectiveMaxSize,
        quality: 70, // 缩略图使用较低质量
        format: format,
      );

      // 获取图片尺寸
      final dimensions = await _getImageDimensions(result);

      imLogSuccess('缩略图完成 ${dimensions.$1}x${dimensions.$2} → ${(result.length / 1024).toStringAsFixed(1)}KB',
          tag: 'ImageProcessor');

      return ImageProcessResult(
        data: result,
        width: dimensions.$1,
        height: dimensions.$2,
        size: result.length,
        mimeType: mimeType,
      );
    } catch (e) {
      imLogError('生成缩略图失败', tag: 'ImageProcessor', error: e);
      return null;
    }
  }

  /// 获取图片信息（不压缩）
  ///
  /// [inputFile] 输入文件
  Future<ImageProcessResult?> getImageInfo(File inputFile) async {
    try {
      final data = await inputFile.readAsBytes();
      final dimensions = await _getImageDimensions(data);
      final format = _getCompressFormat(inputFile.path);

      return ImageProcessResult(
        data: data,
        width: dimensions.$1,
        height: dimensions.$2,
        size: data.length,
        mimeType: _getMimeType(format),
      );
    } catch (e) {
      imLogError('获取图片信息失败', tag: 'ImageProcessor', error: e);
      return null;
    }
  }

  /// 保存到临时文件
  ///
  /// [data] 图片数据
  /// [filename] 文件名
  Future<File?> saveToTempFile(Uint8List data, String filename) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final tempPath = '${tempDir.path}/img_${timestamp}_$filename';
      final file = File(tempPath);
      await file.writeAsBytes(data);
      return file;
    } catch (e) {
      imLogError('保存临时文件失败', tag: 'ImageProcessor', error: e);
      return null;
    }
  }

  /// 获取压缩格式
  CompressFormat _getCompressFormat(String filename) {
    final ext = path.extension(filename).toLowerCase();
    switch (ext) {
      case '.png':
        return CompressFormat.png;
      case '.webp':
        return CompressFormat.webp;
      case '.heic':
        return CompressFormat.heic;
      default:
        return CompressFormat.jpeg;
    }
  }

  /// 获取 MIME 类型
  String _getMimeType(CompressFormat format) {
    switch (format) {
      case CompressFormat.png:
        return 'image/png';
      case CompressFormat.webp:
        return 'image/webp';
      case CompressFormat.heic:
        return 'image/heic';
      default:
        return 'image/jpeg';
    }
  }

  /// 获取图片尺寸（内部方法，从内存数据）
  Future<(int, int)> _getImageDimensions(Uint8List data) async {
    try {
      final codec = await ui.instantiateImageCodec(data);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final width = image.width;
      final height = image.height;
      image.dispose();
      return (width, height);
    } catch (e) {
      imLogWarn('无法获取图片尺寸', tag: 'ImageProcessor', error: e);
      return (0, 0);
    }
  }

  /// 快速获取图片文件尺寸（公开方法）
  ///
  /// 用于乐观上传场景，在压缩前快速获取原图尺寸
  /// 这样占位消息就能立即显示正确的宽高比
  ///
  /// **优化**：使用头部解析器在后台线程运行，避免阻塞 UI
  /// - 只读取文件前 64KB（足够解析头部）
  /// - 使用 compute() 在 isolate 中解析
  /// - 支持 JPEG, PNG, GIF, WebP, BMP
  Future<(int, int)> getImageDimensions(File file) async {
    try {
      // 只读取前 64KB，足够解析所有支持格式的头部
      final raf = await file.open(mode: FileMode.read);
      try {
        final length = await raf.length();
        final bytesToRead = length > 65536 ? 65536 : length;
        final headerData = await raf.read(bytesToRead);

        // 在后台线程解析头部
        final dimensions = await compute(parseImageDimensions, headerData);

        if (dimensions.isValid) {
          imLog('快速解析尺寸: ${dimensions.width}x${dimensions.height}',
              tag: 'ImageProcessor');
          return (dimensions.width, dimensions.height);
        }
      } finally {
        await raf.close();
      }

      // 头部解析失败，回退到完整解码（较慢）
      imLogWarn('头部解析失败，回退到完整解码', tag: 'ImageProcessor');
      final data = await file.readAsBytes();
      return await _getImageDimensions(data);
    } catch (e) {
      imLogWarn('无法读取图片文件', tag: 'ImageProcessor', error: e);
      return (0, 0);
    }
  }

  /// 从已加载的字节数据获取尺寸
  ///
  /// 如果调用者已经有完整数据，使用此方法避免重复读取文件
  Future<(int, int)> getImageDimensionsFromBytes(Uint8List data) async {
    try {
      // 先尝试快速头部解析
      final headerData = data.length > 65536
          ? Uint8List.sublistView(data, 0, 65536)
          : data;
      final dimensions = await compute(parseImageDimensions, headerData);

      if (dimensions.isValid) {
        return (dimensions.width, dimensions.height);
      }

      // 回退到完整解码
      return await _getImageDimensions(data);
    } catch (e) {
      imLogWarn('无法解析图片尺寸', tag: 'ImageProcessor', error: e);
      return (0, 0);
    }
  }
}
