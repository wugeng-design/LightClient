/// 媒体文件上传器
///
/// Phase 20: 媒体消息乐观更新
///
/// 处理实际的文件上传：
/// - 图片：生成缩略图 + 上传原图
/// - 视频：生成缩略图 + 上传视频
/// - 文件：直接上传
///
/// 设计原则：
/// 1. 上传器只关心"上传"，不关心校验
/// 2. 错误分类：网络错误可重试，文件丢失不可重试
library;

import 'dart:io';

import 'http_upload_service.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import '../processing/image_processor.dart';
import '../processing/video_processor.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';

/// 媒体文件上传器
///
/// 处理图片/视频/文件的上传逻辑
class MediaUploader {
  /// 图片处理器
  final ImageProcessor _imageProcessor;

  /// HTTP 上传服务
  final HttpUploadService _uploadService;

  /// 配置
  final ImConfig _config;

  MediaUploader({
    required ImageProcessor imageProcessor,
    required HttpUploadService uploadService,
    required ImConfig config,
  })  : _imageProcessor = imageProcessor,
        _uploadService = uploadService,
        _config = config;

  // ===========================================================================
  // 上传方法
  // ===========================================================================

  /// 上传图片
  ///
  /// 进度分配：
  /// - 0-5%: 读取文件
  /// - 5-10%: 生成缩略图
  /// - 10-90%: 上传原图
  /// - 90-100%: 上传缩略图
  Future<MediaUploadResult> uploadImage({
    required String messageId,
    required String localFilePath,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final file = File(localFilePath);

      // 检查文件（可能在队列等待期间被删除）
      if (!await file.exists()) {
        return MediaUploadResult.failure(
          messageId: messageId,
          errorMessage: '文件不存在: $localFilePath',
          failureType: UploadFailureType.fileNotFound,
        );
      }

      // 1. 读取原图数据 (0-5%)
      onProgress?.call(0.02); // 开始读取
      final imageData = await file.readAsBytes();
      final fileName = file.uri.pathSegments.last;
      final mimeType = _getImageMimeType(fileName);
      onProgress?.call(0.05); // 读取完成

      imLog('准备上传原图: $messageId (${(imageData.length / 1024).toStringAsFixed(1)}KB)',
          tag: 'MediaUploader');

      // 2. 生成缩略图（用于预览）(5-10%)
      String? thumbnailUrl;
      final thumbnail = await _imageProcessor.generateThumbnailBytes(
        data: imageData,
        filename: fileName,
        maxSize: _config.imThumbnailMaxSize,
      );
      onProgress?.call(0.10); // 缩略图生成完成

      // 3. 上传原图 (10-90%)
      imLog('上传图片: $messageId', tag: 'MediaUploader');

      final uploadResult = await _uploadService.upload(
        filename: fileName,
        data: imageData,
        contentType: mimeType,
        onProgress: (sent, total) {
          // 上传进度映射到 10%-90%
          final uploadProgress = total > 0 ? sent / total : 0.0;
          final overallProgress = 0.10 + (uploadProgress * 0.80);
          onProgress?.call(overallProgress);
        },
      );

      // 4. 检查上传结果
      final downloadUrl = uploadResult.downloadUrl;
      if (downloadUrl == null || downloadUrl.isEmpty) {
        return _handleUploadError(messageId, uploadResult.error ?? '上传失败');
      }

      // 5. 上传缩略图（可选）(90-100%)
      onProgress?.call(0.90);
      if (thumbnail != null) {
        final thumbResult = await _uploadService.upload(
          filename: 'thumb_$fileName',
          data: thumbnail.data,
          contentType: thumbnail.mimeType,
        );
        if (thumbResult.success) {
          thumbnailUrl = thumbResult.downloadUrl;
        }
      }

      // 6. 完成
      onProgress?.call(1.0);
      imLogSuccess('图片上传完成: $messageId -> $downloadUrl', tag: 'MediaUploader');

      return MediaUploadResult.success(
        messageId: messageId,
        remoteUrl: downloadUrl,
        thumbnailUrl: thumbnailUrl,
      );
    } catch (e) {
      imLogError('图片上传失败: $messageId', tag: 'MediaUploader', error: e);
      return _handleException(messageId, e);
    }
  }

  /// 上传视频
  ///
  /// 进度分配（更平滑）：
  /// - 0-10%: 生成缩略图
  /// - 10-20%: 上传缩略图
  /// - 20-30%: 读取视频文件
  /// - 30-100%: 上传视频
  Future<MediaUploadResult> uploadVideo({
    required String messageId,
    required String localFilePath,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final file = File(localFilePath);

      // 检查文件
      if (!await file.exists()) {
        return MediaUploadResult.failure(
          messageId: messageId,
          errorMessage: '文件不存在: $localFilePath',
          failureType: UploadFailureType.fileNotFound,
        );
      }

      // 1. 生成缩略图 (0-10%)
      String? thumbnailUrl;
      imLog('生成视频缩略图: $messageId', tag: 'MediaUploader');
      onProgress?.call(0.05); // 开始生成缩略图
      final thumbnailData = await VideoProcessor.generateThumbnail(
        localFilePath,
        maxWidth: 320,
      );
      onProgress?.call(0.10); // 缩略图生成完成

      // 2. 上传缩略图（如果有）(10-20%)
      if (thumbnailData != null) {
        imLog('🖼️ 开始上传视频缩略图: $messageId', tag: 'MediaUploader');
        final thumbResult = await _uploadService.upload(
          filename: 'thumb_$messageId.jpg',
          data: thumbnailData,
          contentType: 'image/jpeg',
        );
        if (thumbResult.success) {
          thumbnailUrl = thumbResult.downloadUrl;
          imLog('✅ 缩略图上传成功: $thumbnailUrl', tag: 'MediaUploader');
        } else {
          imLogWarn('⚠️ 缩略图上传失败: ${thumbResult.error}', tag: 'MediaUploader');
        }
      } else {
        imLogWarn('⚠️ 视频缩略图生成失败，将不包含缩略图', tag: 'MediaUploader');
      }
      onProgress?.call(0.20); // 缩略图上传完成

      // 3. 读取视频文件 (20-30%)
      imLog('读取视频文件: $messageId', tag: 'MediaUploader');
      onProgress?.call(0.25); // 开始读取
      final videoBytes = await file.readAsBytes();
      final mimeType = VideoProcessor.getMimeType(localFilePath);
      final fileName = file.uri.pathSegments.last;
      onProgress?.call(0.30); // 文件读取完成

      // 4. 上传视频 (30-100%)
      imLog('上传视频: $messageId (${(videoBytes.length / 1024 / 1024).toStringAsFixed(1)}MB)', tag: 'MediaUploader');

      final uploadResult = await _uploadService.upload(
        filename: fileName,
        data: videoBytes,
        contentType: mimeType,
        onProgress: (sent, total) {
          // 上传进度映射到 30%-100%
          final uploadProgress = total > 0 ? sent / total : 0.0;
          final overallProgress = 0.30 + (uploadProgress * 0.70);
          onProgress?.call(overallProgress);
        },
      );

      // 5. 检查上传结果
      final downloadUrl = uploadResult.downloadUrl;
      if (downloadUrl == null || downloadUrl.isEmpty) {
        return _handleUploadError(
            messageId, uploadResult.error ?? '视频上传失败');
      }

      // 6. 完成
      onProgress?.call(1.0);
      imLogSuccess('🎬 视频上传完成: $messageId', tag: 'MediaUploader');
      imLog('   视频 URL: $downloadUrl', tag: 'MediaUploader');
      imLog('   缩略图 URL: ${thumbnailUrl ?? "无"}', tag: 'MediaUploader');

      return MediaUploadResult.success(
        messageId: messageId,
        remoteUrl: downloadUrl,
        thumbnailUrl: thumbnailUrl,
      );
    } catch (e) {
      imLogError('视频上传失败: $messageId', tag: 'MediaUploader', error: e);
      return _handleException(messageId, e);
    }
  }

  /// 上传文件（不处理，直接上传）
  ///
  /// 进度分配：
  /// - 0-10%: 读取文件
  /// - 10-100%: 上传文件
  Future<MediaUploadResult> uploadFile({
    required String messageId,
    required String localFilePath,
    required String mimeType,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final file = File(localFilePath);

      // 检查文件
      if (!await file.exists()) {
        return MediaUploadResult.failure(
          messageId: messageId,
          errorMessage: '文件不存在: $localFilePath',
          failureType: UploadFailureType.fileNotFound,
        );
      }

      // 1. 读取文件 (0-10%)
      imLog('读取文件: $messageId', tag: 'MediaUploader');
      onProgress?.call(0.02); // 开始读取
      final fileBytes = await file.readAsBytes();
      final fileName = file.uri.pathSegments.last;
      onProgress?.call(0.10); // 读取完成

      // 2. 上传文件 (10-100%)
      imLog('上传文件: $messageId (${(fileBytes.length / 1024 / 1024).toStringAsFixed(1)}MB)', tag: 'MediaUploader');

      final uploadResult = await _uploadService.upload(
        filename: fileName,
        data: fileBytes,
        contentType: mimeType,
        onProgress: (sent, total) {
          // 上传进度映射到 10%-100%
          final uploadProgress = total > 0 ? sent / total : 0.0;
          final overallProgress = 0.10 + (uploadProgress * 0.90);
          onProgress?.call(overallProgress);
        },
      );

      // 检查上传结果
      final downloadUrl = uploadResult.downloadUrl;
      if (downloadUrl == null || downloadUrl.isEmpty) {
        return _handleUploadError(
            messageId, uploadResult.error ?? '文件上传失败');
      }

      // 完成
      onProgress?.call(1.0);
      imLogSuccess('文件上传完成: $messageId -> $downloadUrl', tag: 'MediaUploader');

      return MediaUploadResult.success(
        messageId: messageId,
        remoteUrl: downloadUrl,
      );
    } catch (e) {
      imLogError('文件上传失败: $messageId', tag: 'MediaUploader', error: e);
      return _handleException(messageId, e);
    }
  }

  // ===========================================================================
  // 错误处理
  // ===========================================================================

  /// 处理上传错误（区分网络/服务器错误）
  MediaUploadResult _handleUploadError(String messageId, String error) {
    final lowerError = error.toLowerCase();
    final isNetworkError = lowerError.contains('network') ||
        lowerError.contains('socket') ||
        lowerError.contains('timeout') ||
        lowerError.contains('connection');

    return MediaUploadResult.failure(
      messageId: messageId,
      errorMessage: error,
      failureType: isNetworkError
          ? UploadFailureType.networkError
          : UploadFailureType.serverError,
    );
  }

  /// 处理异常
  MediaUploadResult _handleException(String messageId, Object e) {
    final error = e.toString();
    UploadFailureType failureType;

    if (e is FileSystemException) {
      failureType = UploadFailureType.fileNotFound;
    } else if (error.contains('socket') ||
        error.contains('network') ||
        error.contains('timeout')) {
      failureType = UploadFailureType.networkError;
    } else {
      failureType = UploadFailureType.unknown;
    }

    return MediaUploadResult.failure(
      messageId: messageId,
      errorMessage: error,
      failureType: failureType,
    );
  }

  // ===========================================================================
  // 工具方法
  // ===========================================================================

  /// 根据文件名获取图片 MIME 类型
  String _getImageMimeType(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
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
