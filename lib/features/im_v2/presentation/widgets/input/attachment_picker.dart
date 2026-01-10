/// 附件选择器
///
/// Phase 19: 媒体消息支持
///
/// 职责：
/// - 调用系统图片选择器
/// - 调用系统视频选择器
/// - 调用系统文件选择器
/// - 统一错误处理
import 'dart:io';

import '../../../core/logging/im_logger.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';

import 'attachment_models.dart';

/// 附件选择器
///
/// 封装系统文件选择功能，提供统一的错误处理
class AttachmentPicker {
  AttachmentPicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// 选择单张图片
  ///
  /// [source] 图片来源（相册或相机）
  /// [onSelected] 选择成功回调
  /// [onError] 选择失败回调
  ///
  /// **拍照优化**:
  /// - 拍照时使用 85% 质量压缩，避免文件过大
  /// - 拍照时限制最大分辨率 1920px，减少文件大小
  /// - 相册选择保持原图质量，由 ImageProcessor 处理
  Future<void> pickImage({
    required ImageSource source,
    required void Function(File file, AttachmentType type) onSelected,
    required void Function(String error) onError,
  }) async {
    try {
      // 拍照时预压缩，避免生成过大的原图
      final isCamera = source == ImageSource.camera;
      final pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: isCamera ? 85 : 100, // 拍照压缩到 85%，相册保持原图
        maxWidth: isCamera ? 1920 : null, // 拍照限制最大宽度
        maxHeight: isCamera ? 1920 : null, // 拍照限制最大高度
      );

      if (pickedFile != null) {
        final file = File(pickedFile.path);
        final type = source == ImageSource.camera
            ? AttachmentType.camera
            : AttachmentType.image;
        onSelected(file, type);
      }
    } catch (e) {
      imLogError('图片选择失败', tag: 'AttachmentPicker', error: e);
      onError('Image selection failed');
    }
  }

  /// 选择多张图片（从相册）
  ///
  /// [maxCount] 最大选择数量，默认 9 张
  /// [onSelected] 选择成功回调，返回文件列表
  /// [onError] 选择失败回调
  Future<void> pickMultipleImages({
    int maxCount = 9,
    required void Function(List<File> files) onSelected,
    required void Function(String error) onError,
  }) async {
    try {
      final pickedFiles = await _picker.pickMultiImage(
        imageQuality: 100, // 原图质量，压缩由 ImageProcessor 处理
        limit: maxCount,
      );

      if (pickedFiles.isNotEmpty) {
        // 限制最大数量
        final limitedFiles = pickedFiles.take(maxCount).toList();
        final files = limitedFiles.map((xFile) => File(xFile.path)).toList();
        onSelected(files);
      }
    } catch (e) {
      imLogError('多图选择失败', tag: 'AttachmentPicker', error: e);
      onError('Image selection failed');
    }
  }

  /// 选择视频
  ///
  /// [source] 视频来源（相册或相机）
  /// [maxDuration] 最大时长
  /// [onSelected] 选择成功回调
  /// [onError] 选择失败回调
  Future<void> pickVideo({
    required ImageSource source,
    Duration maxDuration = const Duration(minutes: 5),
    required void Function(File file, AttachmentType type) onSelected,
    required void Function(String error) onError,
  }) async {
    try {
      final pickedFile = await _picker.pickVideo(
        source: source,
        maxDuration: maxDuration,
      );

      if (pickedFile != null) {
        final file = File(pickedFile.path);
        final type = source == ImageSource.camera
            ? AttachmentType.videoCamera
            : AttachmentType.video;
        onSelected(file, type);
      }
    } catch (e) {
      imLogError('视频选择失败', tag: 'AttachmentPicker', error: e);
      onError('Video selection failed');
    }
  }

  /// 选择文件
  ///
  /// [onSelected] 选择成功回调
  /// [onError] 选择失败回调
  Future<void> pickFile({
    required void Function(File file) onSelected,
    required void Function(String error) onError,
  }) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty) {
        final platformFile = result.files.first;
        if (platformFile.path != null) {
          final file = File(platformFile.path!);
          onSelected(file);
        }
      }
    } catch (e) {
      imLogError('文件选择失败', tag: 'AttachmentPicker', error: e);
      onError('File selection failed');
    }
  }
}
