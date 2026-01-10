/// 媒体上传队列
///
/// Phase 20: 媒体消息乐观更新
///
/// 统一的媒体文件上传队列：
/// - 支持图片、视频、文件三种类型
/// - 并行上传，最大 9 个并发任务
/// - 统一的进度追踪和错误处理
///
/// 设计原则：
/// 1. 队列只关心"上传任务调度"
/// 2. 实际上传逻辑委托给 MediaUploader
/// 3. 失败分类：网络错误可重试，资源丢失不可重试
library;

import 'dart:io';

import 'upload_queue_manager.dart';
import '../../../../core/logging/im_logger.dart';
import 'media_uploader.dart';
import 'upload_types.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/upload_tasks_dao.dart' show UploadTaskStatus;
import 'package:arise_edx/features/im_v2/presentation/providers/media/upload_providers.dart';

/// 媒体上传队列
///
/// 职责：管理上传任务的并发调度
/// - 最大 9 个并发任务
/// - 进度追踪
/// - 状态更新
class MediaUploadQueue {
  /// 最大并发数
  static const int maxConcurrent = 9;

  /// 通用上传队列管理器
  final UploadQueueManager _queueManager;

  /// 媒体上传器（实际执行上传）
  final MediaUploader _uploader;

  /// 上传任务状态管理
  final UploadTasksNotifier _uploadTasksNotifier;

  /// 进度回调注册表
  final Map<String, void Function(double)> _progressCallbacks = {};

  MediaUploadQueue({
    required MediaUploader uploader,
    required UploadTasksNotifier uploadTasksNotifier,
  })  : _queueManager = UploadQueueManager(maxConcurrent: maxConcurrent),
        _uploader = uploader,
        _uploadTasksNotifier = uploadTasksNotifier;

  /// 队列状态流
  Stream<UploadQueueStatus> get statusStream => _queueManager.statusStream;

  /// 当前队列状态
  UploadQueueStatus get status => _queueManager.status;

  // ===========================================================================
  // 队列上传方法
  // ===========================================================================

  /// 添加图片上传任务
  ///
  /// [messageId] 消息 ID（客户端生成的 UUID）
  /// [localFilePath] 本地文件路径
  /// [onProgress] 进度回调 (0.0 - 1.0)
  Future<MediaUploadResult> enqueueImage({
    required String messageId,
    required String localFilePath,
    void Function(double progress)? onProgress,
  }) async {
    return _enqueue(
      messageId: messageId,
      mediaType: 'image',
      uploadTask: () => _uploader.uploadImage(
        messageId: messageId,
        localFilePath: localFilePath,
        onProgress: (progress) {
          _uploadTasksNotifier.updateProgress(messageId, progress);
          onProgress?.call(progress);
          _progressCallbacks[messageId]?.call(progress);
        },
      ),
      onProgress: onProgress,
    );
  }

  /// 添加视频上传任务
  Future<MediaUploadResult> enqueueVideo({
    required String messageId,
    required String localFilePath,
    void Function(double progress)? onProgress,
  }) async {
    return _enqueue(
      messageId: messageId,
      mediaType: 'video',
      uploadTask: () => _uploader.uploadVideo(
        messageId: messageId,
        localFilePath: localFilePath,
        onProgress: (progress) {
          _uploadTasksNotifier.updateProgress(messageId, progress);
          onProgress?.call(progress);
          _progressCallbacks[messageId]?.call(progress);
        },
      ),
      onProgress: onProgress,
    );
  }

  /// 添加文件上传任务
  Future<MediaUploadResult> enqueueFile({
    required String messageId,
    required String localFilePath,
    required String mimeType,
    void Function(double progress)? onProgress,
  }) async {
    return _enqueue(
      messageId: messageId,
      mediaType: 'file',
      uploadTask: () => _uploader.uploadFile(
        messageId: messageId,
        localFilePath: localFilePath,
        mimeType: mimeType,
        onProgress: (progress) {
          _uploadTasksNotifier.updateProgress(messageId, progress);
          onProgress?.call(progress);
          _progressCallbacks[messageId]?.call(progress);
        },
      ),
      onProgress: onProgress,
    );
  }

  /// 通用入队方法
  Future<MediaUploadResult> _enqueue({
    required String messageId,
    required String mediaType,
    required Future<MediaUploadResult> Function() uploadTask,
    void Function(double progress)? onProgress,
  }) async {
    if (onProgress != null) {
      _progressCallbacks[messageId] = onProgress;
    }

    try {
      final result = await _queueManager.enqueue(
        taskId: messageId,
        uploadTask: uploadTask,
        onStart: () {
          imLog('开始处理 $mediaType $messageId', tag: 'MediaUploadQueue');
          _uploadTasksNotifier.updateStatus(
              messageId, UploadTaskStatus.processing);
        },
        onError: (error) {
          imLogError('$mediaType 上传失败 $messageId', tag: 'MediaUploadQueue', error: error);
          _uploadTasksNotifier.updateStatus(
            messageId,
            UploadTaskStatus.failed,
            errorMessage: error.toString(),
          );
        },
      );

      // 更新最终状态
      if (result.isSuccess) {
        _uploadTasksNotifier.updateStatus(
            messageId, UploadTaskStatus.completed);
      }

      return result;
    } finally {
      _progressCallbacks.remove(messageId);
    }
  }

  // ===========================================================================
  // 任务控制
  // ===========================================================================

  /// 取消上传任务
  bool cancel(String messageId) {
    final cancelled = _queueManager.cancelTask(messageId);
    if (cancelled) {
      _uploadTasksNotifier.updateStatus(
        messageId,
        UploadTaskStatus.failed,
        errorMessage: '已取消',
      );
      _progressCallbacks.remove(messageId);
    }
    return cancelled;
  }

  /// 重试失败的任务
  ///
  /// [messageId] 消息 ID（客户端生成的 UUID）
  /// [localFilePath] 本地文件路径
  /// [contentType] 内容类型 ('image', 'video', 'file')
  /// [mimeType] MIME 类型（仅 file 类型需要）
  Future<MediaUploadResult> retry({
    required String messageId,
    required String localFilePath,
    required String contentType,
    String? mimeType,
    void Function(double progress)? onProgress,
  }) async {
    // 检查文件是否还存在
    final file = File(localFilePath);
    if (!await file.exists()) {
      return MediaUploadResult.failure(
        messageId: messageId,
        errorMessage: '本地文件已删除，无法重试',
        failureType: UploadFailureType.fileNotFound,
      );
    }

    // 重置任务状态
    await _uploadTasksNotifier.retryTask(messageId);

    // 根据类型重新入队
    switch (contentType) {
      case 'image':
        return enqueueImage(
          messageId: messageId,
          localFilePath: localFilePath,
          onProgress: onProgress,
        );
      case 'video':
        return enqueueVideo(
          messageId: messageId,
          localFilePath: localFilePath,
          onProgress: onProgress,
        );
      default:
        return enqueueFile(
          messageId: messageId,
          localFilePath: localFilePath,
          mimeType: mimeType ?? 'application/octet-stream',
          onProgress: onProgress,
        );
    }
  }

  /// 释放资源
  void dispose() {
    _queueManager.dispose();
    _progressCallbacks.clear();
  }
}
