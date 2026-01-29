/// 统一媒体消息发送器
///
/// Phase 20: 媒体消息乐观更新
///
/// 整合图片/视频/文件的发送逻辑：
/// 1. 校验 → 失败不创建气泡
/// 2. 创建占位消息 → UI 立即显示
/// 3. 后台上传 → 队列并行处理
/// 4. 发送 XMPP → 更新消息状态
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/messages_dao.dart';
import 'package:arise_edx/features/im_v2/data/mappers/message_mapper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/features/media/processing/image_processor.dart';
import 'package:arise_edx/features/im_v2/data/features/media/processing/video_processor.dart';
import 'package:video_compress/video_compress.dart' show MediaInfo;
import 'package:arise_edx/features/im_v2/data/features/media/upload/media_upload_queue.dart';
import 'package:arise_edx/features/im_v2/data/features/media/upload/media_validator.dart';
import 'package:arise_edx/features/im_v2/data/features/media/upload/upload_types.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/media/upload_providers.dart';

import '../../../module/send_coordinator.dart';

/// 媒体类型
enum MediaType {
  image,
  video,
  file,
}

/// 统一媒体消息发送器
///
/// 整合 ImageMessageSender、VideoMessageSender、FileMessageSender
class MediaMessageSender {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final MediaUploadQueue _uploadQueue;
  final MediaValidator _validator;
  final UploadTasksNotifier _uploadTasksNotifier;
  final PersistenceQueue _queue;
  final ImageProcessor _imageProcessor;
  final MessagesDao _messagesDao;

  /// 连接可用性检查（快速，不发网络请求）
  /// Phase R17-fix: 用于上传成功后判断是否可以发送 XMPP
  final IsConnectionAvailableCallback? _isConnectionAvailable;

  static const _uuid = Uuid();

  MediaMessageSender({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required MediaUploadQueue uploadQueue,
    required MediaValidator validator,
    required UploadTasksNotifier uploadTasksNotifier,
    required PersistenceQueue queue,
    required ImageProcessor imageProcessor,
    required MessagesDao messagesDao,
    IsConnectionAvailableCallback? isConnectionAvailable,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _uploadQueue = uploadQueue,
        _validator = validator,
        _uploadTasksNotifier = uploadTasksNotifier,
        _queue = queue,
        _imageProcessor = imageProcessor,
        _messagesDao = messagesDao,
        _isConnectionAvailable = isConnectionAvailable;

  // ===========================================================================
  // 校验方法
  // ===========================================================================

  /// 校验图片
  Future<MediaValidationResult> validateImage(String path) =>
      _validator.validateImage(path);

  /// 校验视频
  Future<MediaValidationResult> validateVideo(String path) =>
      _validator.validateVideo(path);

  /// 校验文件
  Future<MediaValidationResult> validateFile(String path) =>
      _validator.validateFile(path);

  // ===========================================================================
  // 乐观发送方法
  // ===========================================================================

  /// 乐观发送图片消息
  ///
  /// **重要**：调用前应先调用 [validateImage] 进行校验！
  /// 校验失败应直接显示错误，不创建气泡。
  ///
  /// 返回消息 ID，可用于追踪上传状态
  Future<String> sendImageOptimistic({
    required File file,
    required String toJid,
    required String fromJid,
    String type = 'chat',
  }) async {
    const tag = '图片乐观发送';

    // 校验
    final validation = await _validator.validateImage(file.path);
    if (!validation.isValid) {
      imLogError('图片校验失败: ${validation.errorMessage}', tag: tag);
      throw MediaValidationException(
        validation.errorMessage ?? '图片校验失败',
        validation.failureType ?? UploadFailureType.unknown,
      );
    }

    final messageId = _uuid.v4();
    final fileName = file.path.split('/').last;
    final fileSize = await file.length();

    imLog('📸 开始发送图片: $messageId', tag: tag);

    // 获取图片尺寸并计算预览尺寸
    final (originalWidth, originalHeight) =
        await _imageProcessor.getImageDimensions(file);
    final (previewWidth, previewHeight) = _calculatePreviewSize(
      originalWidth,
      originalHeight,
      defaultWidth: 180,
      defaultHeight: 180,
    );
    imLog('📸 图片: ${originalWidth}x$originalHeight → 预览: ${previewWidth}x$previewHeight', tag: tag);

    // 复制图片到永久存储目录，避免 iOS 系统清理临时文件后无法访问
    final persistentFile = await _copyToPersistentStorage(file, messageId, fileName, tag);
    final persistentFilePath = persistentFile.path;
    imLog('📸 图片已复制到永久存储: $persistentFilePath', tag: tag);

    // 创建占位消息
    // fileUrl 初始为空，上传成功后才设置远程 URL
    // localFilePath 使用永久存储路径，用于 UI 显示（服务器处理可能有延迟）
    final placeholderMessage = ImMessage(
      id: messageId,
      fromJid: fromJid,
      toJid: toJid,
      body: '',
      type: type,
      contentType: MessageContentType.image,
      timestamp: DateTime.now().toUtc(),
      status: MessageStatus.sending,
      isSentByMe: true,
      media: MessageMediaInfo(
        fileUrl: '', // 上传成功后设置远程 URL
        localFilePath: persistentFilePath, // 使用永久存储路径
        fileName: fileName,
        fileSize: fileSize,
        mimeType: 'image/jpeg',
        mediaWidth: previewWidth,
        mediaHeight: previewHeight,
      ),
    );

    // 保存到数据库并启动后台上传（使用永久存储的文件）
    await _saveAndStartUpload(
      messageId: messageId,
      file: persistentFile,
      toJid: toJid,
      mediaType: MediaType.image,
      mimeType: 'image/jpeg',
      placeholderMessage: placeholderMessage,
      tag: tag,
    );

    return messageId;
  }

  /// 乐观发送视频消息
  ///
  /// 🔧 优化：并行执行所有操作（包括缩略图生成），消息创建时立即显示缩略图
  Future<String> sendVideoOptimistic({
    required File file,
    required String toJid,
    required String fromJid,
    String type = 'chat',
  }) async {
    const tag = '视频乐观发送';

    // 1. 校验（必须先完成）
    final validation = await _validator.validateVideo(file.path);
    if (!validation.isValid) {
      imLogError('视频校验失败: ${validation.errorMessage}', tag: tag);
      throw MediaValidationException(
        validation.errorMessage ?? '视频校验失败',
        validation.failureType ?? UploadFailureType.unknown,
      );
    }

    final messageId = _uuid.v4();
    final fileName = file.path.split('/').last;
    final mimeType = VideoProcessor.getMimeType(file.path);

    imLog('🎬 开始发送视频: $messageId', tag: tag);

    // 2. 🔧 并行执行：获取文件大小、视频信息、复制文件、生成缩略图
    int originalWidth = 0;
    int originalHeight = 0;
    double? durationMs;
    late int fileSize;
    late File persistentFile;
    String? localThumbnailPath;

    final results = await Future.wait([
      file.length(), // 获取文件大小
      _copyToPersistentStorage(file, messageId, fileName, tag), // 复制文件
      if (!kIsWeb) VideoProcessor.getVideoInfo(file.path), // 获取视频信息
      if (!kIsWeb) _generateThumbnailSync(file.path, messageId, tag), // 🔧 并行生成缩略图
    ]);

    fileSize = results[0] as int;
    persistentFile = results[1] as File;

    if (!kIsWeb && results.length > 2 && results[2] != null) {
      final info = results[2] as MediaInfo;
      originalWidth = info.width ?? 0;
      originalHeight = info.height ?? 0;
      durationMs = info.duration;
    }

    // 获取缩略图路径（可能为 null）
    if (!kIsWeb && results.length > 3) {
      localThumbnailPath = results[3] as String?;
    }

    final persistentFilePath = persistentFile.path;
    imLog('🎬 视频已复制到永久存储: $persistentFilePath', tag: tag);
    if (localThumbnailPath != null) {
      imLog('🖼️ 缩略图已生成: $localThumbnailPath', tag: tag);
    }

    final (previewWidth, previewHeight) = _calculatePreviewSize(
      originalWidth,
      originalHeight,
      defaultWidth: 200,
      defaultHeight: 150,
    );
    imLog('🎬 视频: ${originalWidth}x$originalHeight → 预览: ${previewWidth}x$previewHeight, 时长: ${durationMs?.toStringAsFixed(0)}ms', tag: tag);

    // 3. 创建占位消息（包含缩略图）
    final placeholderMessage = ImMessage(
      id: messageId,
      fromJid: fromJid,
      toJid: toJid,
      body: '',
      type: type,
      contentType: MessageContentType.video,
      timestamp: DateTime.now().toUtc(),
      status: MessageStatus.sending,
      isSentByMe: true,
      media: MessageMediaInfo(
        fileUrl: '', // 上传成功后设置远程 URL
        localFilePath: persistentFilePath, // 使用永久存储路径
        localThumbnailPath: localThumbnailPath, // 🔧 并行生成的缩略图
        fileName: fileName,
        fileSize: fileSize,
        mimeType: mimeType,
        mediaWidth: previewWidth,
        mediaHeight: previewHeight,
        mediaDuration: durationMs?.toInt(),
      ),
    );

    // 4. 立即保存到数据库并启动上传
    await _saveAndStartUpload(
      messageId: messageId,
      file: persistentFile,
      toJid: toJid,
      mediaType: MediaType.video,
      mimeType: mimeType,
      placeholderMessage: placeholderMessage,
      tag: tag,
    );

    return messageId;
  }

  /// 同步生成视频缩略图（用于并行执行）
  ///
  /// 返回缩略图路径，失败返回 null（不影响发送流程）
  Future<String?> _generateThumbnailSync(
    String videoPath,
    String messageId,
    String tag,
  ) async {
    try {
      final thumbnailData = await VideoProcessor.generateThumbnail(
        videoPath,
        maxWidth: 320,
      );
      if (thumbnailData != null) {
        final docDir = await getApplicationDocumentsDirectory();
        final thumbDir = Directory('${docDir.path}/im_sent_files');
        if (!await thumbDir.exists()) {
          await thumbDir.create(recursive: true);
        }
        final thumbFile = File('${thumbDir.path}/video_thumb_$messageId.jpg');
        await thumbFile.writeAsBytes(thumbnailData);
        return thumbFile.path;
      }
    } catch (e) {
      imLogWarn('并行生成缩略图失败: $e', tag: tag);
    }
    return null;
  }

  /// 乐观发送文件消息
  Future<String> sendFileOptimistic({
    required File file,
    required String toJid,
    required String fromJid,
    String? displayName,
    String type = 'chat',
  }) async {
    const tag = '文件乐观发送';

    // 校验
    final validation = await _validator.validateFile(file.path);
    if (!validation.isValid) {
      imLogError('文件校验失败: ${validation.errorMessage}', tag: tag);
      throw MediaValidationException(
        validation.errorMessage ?? '文件校验失败',
        validation.failureType ?? UploadFailureType.unknown,
      );
    }

    final messageId = _uuid.v4();
    final fileSize = await file.length();
    final fileName = displayName ?? file.path.split('/').last;
    final mimeType = _getMimeType(fileName);

    imLog('📄 开始发送文件: $messageId ($fileName)', tag: tag);

    // 复制文件到永久存储目录，避免 iOS 系统清理临时文件后无法访问
    final persistentFile = await _copyToPersistentStorage(file, messageId, fileName, tag);
    final persistentFilePath = persistentFile.path;
    imLog('📄 文件已复制到永久存储: $persistentFilePath', tag: tag);

    // 创建占位消息
    // fileUrl 初始为空，上传成功后才设置远程 URL
    // localFilePath 使用永久存储路径，用于 UI 显示
    final placeholderMessage = ImMessage(
      id: messageId,
      fromJid: fromJid,
      toJid: toJid,
      body: '',
      type: type,
      contentType: MessageContentType.file,
      timestamp: DateTime.now().toUtc(),
      status: MessageStatus.sending,
      isSentByMe: true,
      media: MessageMediaInfo(
        fileUrl: '', // 上传成功后设置远程 URL
        localFilePath: persistentFilePath, // 使用永久存储路径
        fileName: fileName,
        fileSize: fileSize,
        mimeType: mimeType,
      ),
    );

    // 保存到数据库并启动后台上传（使用永久存储的文件）
    await _saveAndStartUpload(
      messageId: messageId,
      file: persistentFile,
      toJid: toJid,
      mediaType: MediaType.file,
      mimeType: mimeType,
      placeholderMessage: placeholderMessage,
      tag: tag,
    );

    return messageId;
  }

  // ===========================================================================
  // 重试方法
  // ===========================================================================

  /// 重试发送图片消息
  ///
  /// 用于图片上传失败后的重试，会复用原消息ID
  ///
  /// **使用场景**：
  /// - 用户点击失败消息的重试按钮
  /// - 长按菜单选择重试
  ///
  /// **重要**：调用前应确认本地文件仍然存在
  ///
  /// 返回消息 ID（与原消息相同）
  Future<String> retrySendImage({
    required String messageId,
    required File file,
    required String toJid,
    required String fromJid,
    String type = 'chat',
  }) async {
    const tag = '图片重试';
    imLog('📸 开始重试发送图片: $messageId', tag: tag);

    // 1. 检查本地文件是否存在
    if (!file.existsSync()) {
      const errorMsg = '本地文件已删除，无法重试';
      imLogError(errorMsg, tag: tag);
      throw MediaValidationException(
        errorMsg,
        UploadFailureType.fileNotFound,
      );
    }

    // 2. 重新校验图片（确保没有被修改）
    final validation = await _validator.validateImage(file.path);
    if (!validation.isValid) {
      imLogError('图片校验失败: ${validation.errorMessage}', tag: tag);
      throw MediaValidationException(
        validation.errorMessage ?? '图片校验失败',
        validation.failureType ?? UploadFailureType.unknown,
      );
    }

    // 3. 从数据库获取原始消息（保留原有media信息）
    final dbMessage = await _messagesDao.getById(messageId);
    if (dbMessage == null) {
      const errorMsg = '消息不存在';
      imLogError('$errorMsg: $messageId', tag: tag);
      throw Exception(errorMsg);
    }
    final originalMessage = MessageMapper.toDomain(dbMessage);

    // 4. 重置上传任务状态
    try {
      await _uploadTasksNotifier.retryTask(messageId);
      imLog('上传任务已重置: $messageId', tag: tag);
    } catch (e) {
      // 如果上传任务不存在，重新创建
      imLog('重新创建上传任务: $messageId', tag: tag);
      final fileSize = await file.length();
      await _uploadTasksNotifier.createTask(
        messageId: messageId,
        conversationBareJid: toJid,
        localFilePath: file.path,
        contentType: 'image',
        totalBytes: fileSize,
      );
    }

    // 5. 更新消息状态为 sending
    await _queue.enqueue([
      UpdateMessageStatus(
        messageId: messageId,
        newStatus: MessageStatus.sending,
      ),
    ]);
    imLog('消息状态已更新: sending', tag: tag);

    // 6. 构建占位消息（用于后续处理）
    final fileName = file.path.split('/').last;
    final fileSize = await file.length();

    // 获取图片尺寸（如果原消息有尺寸信息则复用）
    int previewWidth = originalMessage.media?.mediaWidth ?? 180;
    int previewHeight = originalMessage.media?.mediaHeight ?? 180;

    // 如果原消息没有尺寸信息，重新计算
    if (originalMessage.media?.mediaWidth == null ||
        originalMessage.media?.mediaHeight == null) {
      final (originalWidth, originalHeight) =
          await _imageProcessor.getImageDimensions(file);
      final (calculatedWidth, calculatedHeight) = _calculatePreviewSize(
        originalWidth,
        originalHeight,
        defaultWidth: 180,
        defaultHeight: 180,
      );
      previewWidth = calculatedWidth;
      previewHeight = calculatedHeight;
    }

    final placeholderMessage = ImMessage(
      id: messageId,
      fromJid: fromJid,
      toJid: toJid,
      body: '',
      type: type,
      contentType: MessageContentType.image,
      timestamp: originalMessage.timestamp, // 保留原时间戳
      status: MessageStatus.sending,
      isSentByMe: true,
      media: MessageMediaInfo(
        fileUrl: '', // 上传成功后设置远程 URL
        localFilePath: file.path, // 本地路径用于 UI 显示
        fileName: fileName,
        fileSize: fileSize,
        mimeType: 'image/jpeg',
        mediaWidth: previewWidth,
        mediaHeight: previewHeight,
      ),
    );

    // 7. 启动后台上传（非阻塞）
    _processInBackground(
      messageId: messageId,
      file: file,
      mediaType: MediaType.image,
      mimeType: 'image/jpeg',
      placeholderMessage: placeholderMessage,
      tag: tag,
    );
    imLog('后台重试任务已启动: $messageId', tag: tag);

    return messageId;
  }

  /// 重试发送视频消息
  ///
  /// 用于视频上传失败后的重试，会复用原消息ID
  Future<String> retrySendVideo({
    required String messageId,
    required File file,
    required String toJid,
    required String fromJid,
    String type = 'chat',
  }) async {
    const tag = '视频重试';
    imLog('🎬 开始重试发送视频: $messageId', tag: tag);

    // 检查本地文件
    if (!file.existsSync()) {
      const errorMsg = '本地文件已删除，无法重试';
      imLogError(errorMsg, tag: tag);
      throw MediaValidationException(
        errorMsg,
        UploadFailureType.fileNotFound,
      );
    }

    // 重新校验视频
    final validation = await _validator.validateVideo(file.path);
    if (!validation.isValid) {
      imLogError('视频校验失败: ${validation.errorMessage}', tag: tag);
      throw MediaValidationException(
        validation.errorMessage ?? '视频校验失败',
        validation.failureType ?? UploadFailureType.unknown,
      );
    }

    // 获取原始消息
    final dbMessage = await _messagesDao.getById(messageId);
    if (dbMessage == null) {
      throw Exception('消息不存在: $messageId');
    }
    final originalMessage = MessageMapper.toDomain(dbMessage);

    // 重置上传任务
    try {
      await _uploadTasksNotifier.retryTask(messageId);
    } catch (e) {
      final fileSize = await file.length();
      await _uploadTasksNotifier.createTask(
        messageId: messageId,
        conversationBareJid: toJid,
        localFilePath: file.path,
        contentType: 'video',
        totalBytes: fileSize,
      );
    }

    // 更新状态
    await _queue.enqueue([
      UpdateMessageStatus(
        messageId: messageId,
        newStatus: MessageStatus.sending,
      ),
    ]);

    // 构建占位消息
    final fileName = file.path.split('/').last;
    final fileSize = await file.length();
    final mimeType = VideoProcessor.getMimeType(file.path);

    // 复用原消息的尺寸信息
    int previewWidth = originalMessage.media?.mediaWidth ?? 200;
    int previewHeight = originalMessage.media?.mediaHeight ?? 150;
    int? durationMs = originalMessage.media?.mediaDuration;

    final placeholderMessage = ImMessage(
      id: messageId,
      fromJid: fromJid,
      toJid: toJid,
      body: '',
      type: type,
      contentType: MessageContentType.video,
      timestamp: originalMessage.timestamp,
      status: MessageStatus.sending,
      isSentByMe: true,
      media: MessageMediaInfo(
        fileUrl: '', // 上传成功后设置远程 URL
        localFilePath: file.path, // 本地路径用于 UI 显示
        fileName: fileName,
        fileSize: fileSize,
        mimeType: mimeType,
        mediaWidth: previewWidth,
        mediaHeight: previewHeight,
        mediaDuration: durationMs,
      ),
    );

    // 启动后台上传
    _processInBackground(
      messageId: messageId,
      file: file,
      mediaType: MediaType.video,
      mimeType: mimeType,
      placeholderMessage: placeholderMessage,
      tag: tag,
    );

    return messageId;
  }

  /// 重试发送文件消息
  ///
  /// 用于文件上传失败后的重试，会复用原消息ID
  Future<String> retrySendFile({
    required String messageId,
    required File file,
    required String toJid,
    required String fromJid,
    String? displayName,
    String type = 'chat',
  }) async {
    const tag = '文件重试';
    imLog('📄 开始重试发送文件: $messageId', tag: tag);

    // 检查本地文件
    if (!file.existsSync()) {
      const errorMsg = '本地文件已删除，无法重试';
      imLogError(errorMsg, tag: tag);
      throw MediaValidationException(
        errorMsg,
        UploadFailureType.fileNotFound,
      );
    }

    // 重新校验文件
    final validation = await _validator.validateFile(file.path);
    if (!validation.isValid) {
      imLogError('文件校验失败: ${validation.errorMessage}', tag: tag);
      throw MediaValidationException(
        validation.errorMessage ?? '文件校验失败',
        validation.failureType ?? UploadFailureType.unknown,
      );
    }

    // 获取原始消息
    final dbMessage = await _messagesDao.getById(messageId);
    if (dbMessage == null) {
      throw Exception('消息不存在: $messageId');
    }
    final originalMessage = MessageMapper.toDomain(dbMessage);

    // 重置上传任务
    try {
      await _uploadTasksNotifier.retryTask(messageId);
    } catch (e) {
      final fileSize = await file.length();
      await _uploadTasksNotifier.createTask(
        messageId: messageId,
        conversationBareJid: toJid,
        localFilePath: file.path,
        contentType: 'file',
        totalBytes: fileSize,
      );
    }

    // 更新状态
    await _queue.enqueue([
      UpdateMessageStatus(
        messageId: messageId,
        newStatus: MessageStatus.sending,
      ),
    ]);

    // 构建占位消息
    final fileSize = await file.length();
    final fileName = displayName ??
                    originalMessage.media?.fileName ??
                    file.path.split('/').last;
    final mimeType = _getMimeType(fileName);

    final placeholderMessage = ImMessage(
      id: messageId,
      fromJid: fromJid,
      toJid: toJid,
      body: '',
      type: type,
      contentType: MessageContentType.file,
      timestamp: originalMessage.timestamp,
      status: MessageStatus.sending,
      isSentByMe: true,
      media: MessageMediaInfo(
        fileUrl: '', // 上传成功后设置远程 URL
        localFilePath: file.path, // 本地路径用于 UI 显示
        fileName: fileName,
        fileSize: fileSize,
        mimeType: mimeType,
      ),
    );

    // 启动后台上传
    _processInBackground(
      messageId: messageId,
      file: file,
      mediaType: MediaType.file,
      mimeType: mimeType,
      placeholderMessage: placeholderMessage,
      tag: tag,
    );

    return messageId;
  }

  // ===========================================================================
  // 内部方法
  // ===========================================================================

  /// 保存占位消息并启动后台上传
  Future<void> _saveAndStartUpload({
    required String messageId,
    required File file,
    required String toJid,
    required MediaType mediaType,
    required String mimeType,
    required ImMessage placeholderMessage,
    required String tag,
  }) async {
    final fileSize = await file.length();

    // 1. 创建上传任务记录（先创建任务，UI 才能显示进度）
    try {
      await _uploadTasksNotifier.createTask(
        messageId: messageId,
        conversationBareJid: toJid,
        localFilePath: file.path,
        contentType: mediaType.name,
        totalBytes: fileSize,
      );
      imLog('上传任务已创建: $messageId', tag: tag);
    } catch (e) {
      imLogError('创建上传任务失败: $messageId', tag: tag, error: e);
    }

    // 2. 保存到数据库并更新会话 lastMessage
    await _queue.enqueue([
      SaveMessage(placeholderMessage),
      // ⚠️ 修复：添加 UpdateConversationMetadata 更新会话 lastMessage
      // 确保媒体消息发送时会话列表能正常更新
      UpdateConversationMetadata(
        conversationBareJid: toJid,
        lastMessagePreview: _getMessagePreview(placeholderMessage),
        lastMessageTime: placeholderMessage.timestamp,
      ),
    ]);
    imLog('占位消息已保存并更新会话: $messageId', tag: tag);

    // 3. 触发事件（此时上传任务已存在，UI 可以显示进度）
    _eventBus.emit(MessageReceived(placeholderMessage));

    // 4. 启动后台上传（非阻塞）
    _processInBackground(
      messageId: messageId,
      file: file,
      mediaType: mediaType,
      mimeType: mimeType,
      placeholderMessage: placeholderMessage,
      tag: tag,
    );
    imLog('后台任务已入队: $messageId', tag: tag);
  }

  /// 获取消息预览文本
  ///
  /// 用于更新会话的 lastMessage
  String _getMessagePreview(ImMessage message) {
    if (message.isImageMessage) {
      return '[图片]';
    } else if (message.isVideoMessage) {
      return '[视频]';
    } else if (message.isAudioMessage) {
      return '[语音]';
    } else if (message.isDocumentMessage) {
      return '[文件]';
    } else {
      // 文本消息：取前50个字符
      final body = message.body;
      if (body.length > 50) {
        return '${body.substring(0, 50)}...';
      } else {
        return body.isEmpty ? '[消息]' : body;
      }
    }
  }

  /// 后台处理上传
  void _processInBackground({
    required String messageId,
    required File file,
    required MediaType mediaType,
    required String mimeType,
    required ImMessage placeholderMessage,
    required String tag,
  }) async {
    imLog('开始处理: $messageId', tag: tag);

    try {
      // 根据媒体类型调用不同的上传方法
      final MediaUploadResult result;
      switch (mediaType) {
        case MediaType.image:
          result = await _uploadQueue.enqueueImage(
            messageId: messageId,
            localFilePath: file.path,
            onProgress: (progress) => _emitProgress(messageId, progress),
          );
        case MediaType.video:
          result = await _uploadQueue.enqueueVideo(
            messageId: messageId,
            localFilePath: file.path,
            onProgress: (progress) => _emitProgress(messageId, progress),
          );
        case MediaType.file:
          result = await _uploadQueue.enqueueFile(
            messageId: messageId,
            localFilePath: file.path,
            mimeType: mimeType,
            onProgress: (progress) => _emitProgress(messageId, progress),
          );
      }

      if (result.isSuccess &&
          result.remoteUrl != null &&
          result.remoteUrl!.isNotEmpty) {
        await _handleUploadSuccess(
          messageId: messageId,
          remoteUrl: result.remoteUrl!,
          thumbnailUrl: result.thumbnailUrl,
          placeholderMessage: placeholderMessage,
          tag: tag,
        );
      } else {
        // 上传失败或返回空 URL
        final errorMsg = result.remoteUrl?.isEmpty == true
            ? '上传返回空 URL'
            : (result.errorMessage ?? '上传失败');
        await _handleUploadFailure(
          messageId: messageId,
          errorMessage: errorMsg,
          canRetry: result.canRetry,
          tag: tag,
        );
      }
    } catch (e) {
      imLogError('处理失败: $messageId', tag: tag, error: e);
      await _handleUploadFailure(
        messageId: messageId,
        errorMessage: e.toString(),
        canRetry: true,
        tag: tag,
      );
    }
  }

  /// 发送上传进度事件
  void _emitProgress(String messageId, double progress) {
    _eventBus.emit(FileUploadProgress(
      messageId,
      (progress * 100).toInt(),
      100,
    ));
  }

  /// 处理上传成功
  ///
  /// Phase R17-fix: 上传成功后检查连接状态
  /// - 连接可用: 发送 XMPP 消息，标记为 sent
  /// - 连接不可用: 标记为 pendingSend，等待重连后自动发送
  Future<void> _handleUploadSuccess({
    required String messageId,
    required String remoteUrl,
    String? thumbnailUrl,
    required ImMessage placeholderMessage,
    required String tag,
  }) async {
    imLog('上传成功: $messageId -> $remoteUrl', tag: tag);

    // 1. 构建最终消息（包含远程 URL）
    final finalMessage = placeholderMessage.copyWith(
      media: placeholderMessage.media?.copyWith(
        fileUrl: remoteUrl,
        thumbnailUrl: thumbnailUrl,
      ),
    );

    // 2. 更新数据库中的 fileUrl（无论连接状态，都要保存远程 URL）
    await _queue.enqueue([
      UpdateMessageMedia(
        messageId: messageId,
        fileUrl: remoteUrl,
        thumbnailUrl: thumbnailUrl,
      ),
    ]);

    // 3. 先触发消息更新事件，让 UI 刷新（显示远程缩略图）
    _eventBus.emit(MessageReceived(finalMessage));

    // 4. 检查连接可用性
    final isConnected = _isConnectionAvailable?.call() ?? true;

    if (isConnected) {
      // 连接可用：发送 XMPP 消息
      final sentMessage = finalMessage.copyWith(status: MessageStatus.sent);
      await _sendCoordinator.sendMessage(sentMessage);
      imLog('XMPP 消息已发送: $messageId', tag: tag);

      // 清理上传任务（UI 已经刷新，不会闪白屏）
      await _uploadTasksNotifier.completeTask(messageId);
      imLogSuccess('消息发送完成: $messageId', tag: tag);
    } else {
      // Phase R17-fix: 连接不可用，标记为 pendingSend
      // 上传已完成，等待连接恢复后自动发送
      imLogWarn('连接不可用，消息标记为待发送: $messageId', tag: tag);

      await _queue.enqueue([
        UpdateMessageStatus(
          messageId: messageId,
          newStatus: MessageStatus.pendingSend,
          errorMessage: '等待网络连接后自动发送',
        ),
      ]);

      // 更新上传任务状态为等待发送（而非失败）
      // 注意：这里不调用 failTask，因为上传本身是成功的
      await _uploadTasksNotifier.completeTask(messageId);

      // 触发状态更新事件
      _eventBus.emit(MessageStatusUpdated(messageId, 'pendingSend'));
      imLog('消息已标记为待发送，等待重连: $messageId', tag: tag);
    }
  }

  /// 处理上传失败
  Future<void> _handleUploadFailure({
    required String messageId,
    required String errorMessage,
    required bool canRetry,
    required String tag,
  }) async {
    imLogError('上传失败: $messageId - $errorMessage', tag: tag);

    // 1. 更新数据库中的消息状态
    await _queue.enqueue([
      UpdateMessageStatus(
        messageId: messageId,
        newStatus: MessageStatus.failed,
        errorMessage: errorMessage,
      ),
    ]);

    // 2. 更新上传任务状态
    await _uploadTasksNotifier.failTask(
      messageId,
      errorMessage,
      canRetry: canRetry,
    );

    // 3. 触发事件
    _eventBus.emit(MessageStatusUpdated(messageId, 'failed'));
  }

  // ===========================================================================
  // 工具方法
  // ===========================================================================

  /// 计算预览尺寸
  static (int, int) _calculatePreviewSize(
    int originalWidth,
    int originalHeight, {
    required int defaultWidth,
    required int defaultHeight,
  }) {
    const int maxWidth = 200;
    const int maxHeight = 280;
    const int minSize = 100;

    if (originalWidth <= 0 || originalHeight <= 0) {
      return (defaultWidth, defaultHeight);
    }

    int width, height;

    if (originalWidth >= originalHeight) {
      width = maxWidth;
      height = (maxWidth * originalHeight / originalWidth).round();
      height = height.clamp(minSize, maxWidth);
    } else {
      height = maxHeight;
      width = (maxHeight * originalWidth / originalHeight).round();
      width = width.clamp(minSize, maxWidth);
    }

    return (width, height);
  }

  /// 复制文件到永久存储目录
  ///
  /// iOS 系统可能会清理临时文件（如文件选择器返回的路径），
  /// 将文件复制到应用的永久存储目录可以确保文件不会被系统清理。
  ///
  /// 存储路径：Documents/im_sent_files/{messageId}_{fileName}
  Future<File> _copyToPersistentStorage(
    File sourceFile,
    String messageId,
    String fileName,
    String tag,
  ) async {
    try {
      // 获取应用文档目录
      final docDir = await getApplicationDocumentsDirectory();
      final sentFilesDir = Directory('${docDir.path}/im_sent_files');

      // 创建目录（如果不存在）
      if (!await sentFilesDir.exists()) {
        await sentFilesDir.create(recursive: true);
      }

      // 生成目标文件路径（使用 messageId 确保唯一性）
      final targetPath = '${sentFilesDir.path}/${messageId}_$fileName';
      final targetFile = File(targetPath);

      // 如果目标文件已存在，直接返回（避免重复复制）
      if (await targetFile.exists()) {
        imLog('📄 文件已存在于永久存储: $targetPath', tag: tag);
        return targetFile;
      }

      // 复制文件
      await sourceFile.copy(targetPath);
      imLog('📄 文件已复制: ${sourceFile.path} -> $targetPath', tag: tag);

      return targetFile;
    } catch (e) {
      // 复制失败时，回退使用原始文件
      imLogError('复制文件到永久存储失败，使用原始路径', tag: tag, error: e);
      return sourceFile;
    }
  }

  /// 获取 MIME 类型
  String _getMimeType(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    return _mimeTypes[ext] ?? 'application/octet-stream';
  }

  static const _mimeTypes = {
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'txt': 'text/plain',
    'zip': 'application/zip',
    'rar': 'application/x-rar-compressed',
    '7z': 'application/x-7z-compressed',
    'json': 'application/json',
    'xml': 'application/xml',
    'html': 'text/html',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'mp3': 'audio/mpeg',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
  };
}
