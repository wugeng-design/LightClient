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

import 'package:flutter/material.dart';
import '../../../core/logging/im_logger.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import 'attachment_models.dart';

/// 附件选择器
///
/// 封装系统文件选择功能，提供统一的错误处理
class AttachmentPicker {
  AttachmentPicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// 检查并请求相机权限
  ///
  /// [context] 用于显示引导对话框
  ///
  /// 返回值：
  /// - true: 有权限，继续执行
  /// - false: 没权限，已显示引导对话框（非首次拒绝时）
  Future<bool> _checkCameraPermission(BuildContext context) async {
    // 先检查当前状态
    var status = await Permission.camera.status;

    if (status.isGranted || status.isLimited) {
      // 已有权限，直接返回 true
      return true;
    }

    // 记录是否是首次请求（iOS 上 notDetermined 表示从未请求过）
    final isFirstRequest = status.isDenied;

    if (status.isPermanentlyDenied || status.isRestricted) {
      // 永久拒绝，引导用户去设置
      // ignore: use_build_context_synchronously
      await _showCameraPermissionGuideDialog(context);
      return false;
    }

    // 请求权限（会弹出系统对话框）
    status = await Permission.camera.request();

    if (status.isGranted || status.isLimited) {
      return true;
    }

    // 首次拒绝不弹窗，避免系统弹窗后立即显示自定义弹窗
    // 只有非首次请求且永久拒绝时才显示引导对话框
    if (!isFirstRequest && status.isPermanentlyDenied) {
      // ignore: use_build_context_synchronously
      await _showCameraPermissionGuideDialog(context);
    }
    return false;
  }

  /// 显示相机权限引导对话框
  ///
  /// 样式与 AppAlert 保持一致（基于 Figma 设计 Frame 377）
  Future<void> _showCameraPermissionGuideDialog(BuildContext context) async {
    final isZh = Localizations.localeOf(context).languageCode == 'zh';

    // 主题颜色（与 AppAlert 保持一致）
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 0,
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40),
        child: SizedBox(
          width: 284,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 标题
                Text(
                  isZh ? '相机权限未开启' : 'Camera Permission Disabled',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: textDark,
                    height: 1.375,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 内容
                Text(
                  isZh
                      ? '无法使用相机功能，请前往设置>light开启相机权限'
                      : 'Cannot use camera. Please go to Settings > Light to enable camera permission.',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                    height: 1.57,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 按钮行
                Row(
                  children: [
                    // 取消按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            isZh ? '取消' : 'Cancel',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 前往设置按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          // 打开 App 设置页面
                          openAppSettings();
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            isZh ? '前往设置' : 'Go to Settings',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 选择单张图片
  ///
  /// [context] 用于显示权限引导对话框（相机源需要）
  /// [source] 图片来源（相册或相机）
  /// [onSelected] 选择成功回调
  /// [onError] 选择失败回调
  ///
  /// **拍照优化**:
  /// - 拍照时使用 85% 质量压缩，避免文件过大
  /// - 拍照时限制最大分辨率 1920px，减少文件大小
  /// - 相册选择保持原图质量，由 ImageProcessor 处理
  ///
  /// **相机权限**:
  /// - 拍照前先检查权限
  /// - 有权限直接打开相机
  /// - 没权限则请求权限（弹出系统对话框）
  /// - 永久拒绝则引导用户去设置
  Future<void> pickImage({
    required BuildContext context,
    required ImageSource source,
    required void Function(File file, AttachmentType type) onSelected,
    required void Function(String error) onError,
  }) async {
    try {
      final isCamera = source == ImageSource.camera;

      // 相机源先检查权限
      if (isCamera) {
        final hasPermission = await _checkCameraPermission(context);
        if (!hasPermission) {
          // 没权限，静默返回
          return;
        }
      }

      // 拍照时预压缩，避免生成过大的原图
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
  /// [context] 用于显示权限引导对话框（相机源需要）
  /// [source] 视频来源（相册或相机）
  /// [maxDuration] 最大时长
  /// [onSelected] 选择成功回调
  /// [onError] 选择失败回调
  ///
  /// **相机权限**:
  /// - 录像前先检查权限
  /// - 有权限直接打开相机
  /// - 永久拒绝则引导用户去设置
  Future<void> pickVideo({
    required BuildContext context,
    required ImageSource source,
    Duration maxDuration = const Duration(minutes: 5),
    required void Function(File file, AttachmentType type) onSelected,
    required void Function(String error) onError,
  }) async {
    try {
      final isCamera = source == ImageSource.camera;

      // 相机源先检查权限
      if (isCamera) {
        final hasPermission = await _checkCameraPermission(context);
        if (!hasPermission) {
          // 没权限，静默返回
          return;
        }
      }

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
