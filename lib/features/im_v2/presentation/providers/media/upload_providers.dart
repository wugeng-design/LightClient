/// 上传相关 Providers
///
/// Phase 19: 媒体消息支持
/// Phase 20: 媒体消息乐观更新
///
/// 提供文件上传服务的 Provider
library;

import 'dart:async' show unawaited;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/upload_tasks_dao.dart';
import 'package:arise_edx/features/im_v2/data/features/media/upload/http_upload_service.dart';
import 'package:arise_edx/features/im_v2/data/features/media/processing/image_processor.dart';
import 'package:arise_edx/features/im_v2/data/features/messaging/senders/media_message_sender.dart';
import 'package:arise_edx/features/im_v2/data/features/media/upload/media_upload_queue.dart';
import 'package:arise_edx/features/im_v2/data/features/media/upload/media_uploader.dart';
import 'package:arise_edx/features/im_v2/data/features/media/upload/media_validator.dart';

import '../infrastructure/coordinator_providers.dart';
import '../connection/connection_provider.dart' show connectionProvider;
import '../conversation/conversation_provider.dart' show appDatabaseProvider;
import '../user/im_session_provider.dart' show imSessionProvider;
import '../connection/im_module_provider.dart' show imEventBusRequiredProvider, imXmppConnectionRequiredProvider, imPersistenceQueueRequiredProvider;
import '../message/messages_provider.dart' show messagesDaoProvider;

// ===========================================================================
// HttpUploadService - 文件上传服务
// ===========================================================================

/// HttpUploadService Provider
///
/// HTTP 文件上传服务 (XEP-0363)
/// 用于上传图片、文件等媒体内容
///
/// 使用方式：
/// ```dart
/// final uploadService = ref.watch(httpUploadServiceProvider);
/// final result = await uploadService.upload(
///   filename: 'image.jpg',
///   data: imageBytes,
///   contentType: 'image/jpeg',
///   onProgress: (sent, total) => print('$sent / $total'),
/// );
/// ```
final httpUploadServiceProvider = Provider<HttpUploadService>((ref) {
  final config = ref.watch(imConfigProvider);
  final xmppConnection = ref.watch(imXmppConnectionRequiredProvider);
  // 从 ImSession 获取 httpUploadDomain（统一来源）
  final session = ref.watch(imSessionProvider);
  final httpUploadDomain = session?.httpUploadDomain ?? '';

  final service = HttpUploadService(
    config: config,
    send: xmppConnection.send,
    iqStream: xmppConnection.onIQ,
    httpUploadDomain: httpUploadDomain,
  );

  ref.onDispose(() {
    service.dispose();
  });

  return service;
});

// ===========================================================================
// ImageProcessor - 图片处理服务
// ===========================================================================

/// ImageProcessor Provider
///
/// 图片处理服务
/// 用于压缩图片和生成缩略图
///
/// 使用方式：
/// ```dart
/// final processor = ref.watch(imageProcessorProvider);
/// final compressed = await processor.compress(file: imageFile);
/// final thumbnail = await processor.generateThumbnail(file: imageFile);
/// ```
final imageProcessorProvider = Provider<ImageProcessor>((ref) {
  final config = ref.watch(imConfigProvider);
  return ImageProcessor(config: config);
});

// ===========================================================================
// UploadTasksDao - 上传任务 DAO
// ===========================================================================

/// UploadTasksDao Provider
///
/// 上传任务数据访问对象
/// 用于持久化上传任务状态（媒体消息乐观更新）
final uploadTasksDaoProvider = Provider<UploadTasksDao?>((ref) {
  // Phase R27.1: appDatabaseProvider 现在是 StreamProvider，使用 valueOrNull
  final db = ref.watch(appDatabaseProvider).valueOrNull;
  if (db == null) return null;
  return UploadTasksDao(db);
});

// ===========================================================================
// UploadTasksNotifier - 上传任务状态管理
// ===========================================================================

/// 内存中的上传任务状态
///
/// 用于 UI 层快速访问上传进度，避免频繁数据库查询
/// 结构: `Map<messageId, UploadTask>`（messageId 是客户端生成的 UUID）
typedef UploadTasksState = Map<String, UploadTask>;

/// 上传任务状态管理器
///
/// 单一 Provider 管理所有上传任务
/// - 启动时从数据库加载未完成任务
/// - 实时更新内存状态供 UI 使用
/// - 状态变更同步到数据库
class UploadTasksNotifier extends StateNotifier<UploadTasksState> {
  UploadTasksNotifier(this._dao) : super({}) {
    _loadPendingTasks();
  }

  final UploadTasksDao _dao;

  /// 启动时加载未完成的任务
  ///
  /// 🔧 将 uploading/processing 状态的任务改为 paused
  /// 因为 App 重启后上传进程已不存在，需要用户手动点击重新上传
  Future<void> _loadPendingTasks() async {
    final tasks = await _dao.getPendingTasks();
    if (!mounted) return;

    // 处理"僵尸"任务：uploading/processing 状态但实际没在上传
    final processedTasks = <String, UploadTask>{};
    for (final task in tasks) {
      final status = UploadTaskStatus.values.firstWhere(
        (s) => s.name == task.status,
        orElse: () => UploadTaskStatus.pending,
      );

      // uploading/processing 状态的任务改为 paused，进度重置为 0
      if (status == UploadTaskStatus.uploading ||
          status == UploadTaskStatus.processing) {
        final pausedTask = task.copyWith(
          status: UploadTaskStatus.paused.name,
          progress: 0.0, // 重置进度，避免显示旧进度后跳变
        );
        processedTasks[task.messageId] = pausedTask;
        // 同步更新数据库
        unawaited(_dao.updateStatus(
          task.messageId,
          UploadTaskStatus.paused,
          errorMessage: '上传中断，请点击重新上传',
        ));
        unawaited(_dao.updateProgress(task.messageId, 0.0));
      } else {
        processedTasks[task.messageId] = task;
      }
    }

    state = processedTasks;
  }

  /// 创建上传任务
  ///
  /// [messageId] 客户端生成的消息 UUID（不是 MAM stanzaId）
  ///
  /// 1. 保存到数据库
  /// 2. 更新内存状态
  Future<void> createTask({
    required String messageId,
    required String conversationBareJid,
    required String localFilePath,
    required String contentType,
    required int totalBytes,
  }) async {
    final companion = UploadTasksCompanion.insert(
      messageId: messageId,
      conversationBareJid: conversationBareJid,
      localFilePath: localFilePath,
      contentType: contentType,
      totalBytes: totalBytes,
    );

    await _dao.insert(companion);

    // 更新内存状态
    final task = UploadTask(
      messageId: messageId,
      conversationBareJid: conversationBareJid,
      localFilePath: localFilePath,
      contentType: contentType,
      totalBytes: totalBytes,
      status: UploadTaskStatus.pending.name,
      progress: 0.0,
      errorMessage: null,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      uploadedBytes: 0,
      uploadSessionId: null,
    );
    // 注意：不能用 {messageId: task} 语法，因为 Dart 会把 messageId 当作字面量字符串 key
    final newState = Map<String, UploadTask>.from(state);
    newState[messageId] = task;
    state = newState;
  }

  /// 更新任务状态
  ///
  /// 🔧 优化：先更新内存状态（UI 立即响应），再异步写数据库（不阻塞）
  Future<void> updateStatus(
    String messageId,
    UploadTaskStatus status, {
    String? errorMessage,
  }) async {
    // 1. 先更新内存状态，UI 立即响应
    final existing = state[messageId];
    if (existing != null) {
      final newState = Map<String, UploadTask>.from(state);
      newState[messageId] = existing.copyWith(
        status: status.name,
        errorMessage: Value(errorMessage),
        updatedAt: DateTime.now(),
      );
      state = newState;
    }

    // 2. 异步写数据库（不阻塞 UI）
    // 使用 unawaited 明确表示不等待
    unawaited(_dao.updateStatus(messageId, status, errorMessage: errorMessage));
  }

  /// 更新上传进度
  ///
  /// 🔧 优化：每 10% 持久化一次进度到数据库
  /// 这样退出页面再进入时可以恢复之前的进度，而不是显示 0%
  void updateProgress(String messageId, double progress) {
    final existing = state[messageId];
    if (existing != null) {
      // 1. 更新内存状态
      final newState = Map<String, UploadTask>.from(state);
      newState[messageId] = existing.copyWith(progress: progress);
      state = newState;

      // 2. 每 10% 持久化一次（避免频繁写数据库）
      final oldBucket = (existing.progress * 10).floor();
      final newBucket = (progress * 10).floor();
      if (newBucket > oldBucket) {
        unawaited(_dao.updateProgress(messageId, progress));
      }
    }
  }

  /// 持久化进度到数据库（低频调用）
  Future<void> persistProgress(String messageId, double progress) async {
    await _dao.updateProgress(messageId, progress);
  }

  /// 完成任务并清理
  ///
  /// 🔧 优化：先更新内存状态（UI 立即响应），再异步删除数据库（不阻塞）
  Future<void> completeTask(String messageId) async {
    // 1. 先更新内存状态，UI 立即响应（遮罩消失）
    state = Map.from(state)..remove(messageId);

    // 2. 异步删除数据库记录（不阻塞 UI）
    unawaited(_dao.deleteByMessageId(messageId));
  }

  /// 标记任务失败
  ///
  /// [messageId] 消息 ID
  /// [errorMessage] 错误信息
  /// [canRetry] 是否可重试（网络错误等可重试，文件不存在等不可重试）
  ///
  /// 🔧 优化：先更新内存状态（UI 立即响应），再异步写数据库（不阻塞）
  Future<void> failTask(
    String messageId,
    String errorMessage, {
    required bool canRetry,
  }) async {
    // 1. 先更新内存状态，UI 立即响应
    final status = UploadTaskStatus.failed;
    final existing = state[messageId];
    if (existing != null) {
      final newState = Map<String, UploadTask>.from(state);
      newState[messageId] = existing.copyWith(
        status: status.name,
        errorMessage: Value(errorMessage),
        updatedAt: DateTime.now(),
      );
      state = newState;
    }

    // 2. 异步写数据库（不阻塞 UI）
    unawaited(_dao.updateStatus(messageId, status, errorMessage: errorMessage));
  }

  /// 重试失败的任务
  Future<void> retryTask(String messageId) async {
    await _dao.resetForRetry(messageId);

    final existing = state[messageId];
    if (existing != null) {
      final newState = Map<String, UploadTask>.from(state);
      newState[messageId] = existing.copyWith(
        status: UploadTaskStatus.pending.name,
        progress: 0.0,
        errorMessage: const Value(null),
        updatedAt: DateTime.now(),
      );
      state = newState;
    }
  }

  /// 暂停单个任务
  ///
  /// 只能暂停 pending 状态的任务
  Future<void> pauseTask(String messageId) async {
    await _dao.pauseTask(messageId);

    final existing = state[messageId];
    if (existing != null &&
        existing.status == UploadTaskStatus.pending.name) {
      final newState = Map<String, UploadTask>.from(state);
      newState[messageId] = existing.copyWith(
        status: UploadTaskStatus.paused.name,
        updatedAt: DateTime.now(),
      );
      state = newState;
    }
  }

  /// 恢复单个任务
  Future<void> resumeTask(String messageId) async {
    await _dao.resumeTask(messageId);

    final existing = state[messageId];
    if (existing != null &&
        existing.status == UploadTaskStatus.paused.name) {
      final newState = Map<String, UploadTask>.from(state);
      newState[messageId] = existing.copyWith(
        status: UploadTaskStatus.pending.name,
        updatedAt: DateTime.now(),
      );
      state = newState;
    }
  }

  /// 暂停会话中的所有待处理任务
  ///
  /// 退出会话时调用，只暂停 pending 状态的任务
  Future<void> pauseTasksByConversation(String conversationBareJid) async {
    await _dao.pauseTasksByConversation(conversationBareJid);

    // 更新内存状态
    final updated = <String, UploadTask>{};
    for (final entry in state.entries) {
      if (entry.value.conversationBareJid == conversationBareJid &&
          entry.value.status == UploadTaskStatus.pending.name) {
        updated[entry.key] = entry.value.copyWith(
          status: UploadTaskStatus.paused.name,
          updatedAt: DateTime.now(),
        );
      } else {
        updated[entry.key] = entry.value;
      }
    }
    state = updated;
  }

  /// 恢复会话中的所有暂停任务
  ///
  /// 进入会话时调用
  Future<void> resumeTasksByConversation(String conversationBareJid) async {
    await _dao.resumeTasksByConversation(conversationBareJid);

    // 更新内存状态
    final updated = <String, UploadTask>{};
    for (final entry in state.entries) {
      if (entry.value.conversationBareJid == conversationBareJid &&
          entry.value.status == UploadTaskStatus.paused.name) {
        updated[entry.key] = entry.value.copyWith(
          status: UploadTaskStatus.pending.name,
          updatedAt: DateTime.now(),
        );
      } else {
        updated[entry.key] = entry.value;
      }
    }
    state = updated;
  }

  /// 获取任务（用于外部检查）
  UploadTask? getTask(String messageId) => state[messageId];
}

/// 上传任务 Provider
///
/// 单一 Provider 管理所有上传任务
/// UI 层通过 select 获取特定消息的上传状态：
///
/// ```dart
/// final uploadTask = ref.watch(
///   uploadTasksProvider.select((tasks) => tasks[message.id]),
/// );
/// ```
final uploadTasksProvider =
    StateNotifierProvider<UploadTasksNotifier, UploadTasksState>((ref) {
  final dao = ref.watch(uploadTasksDaoProvider);
  if (dao == null) {
    throw StateError('uploadTasksProvider requires appDatabaseProvider to be initialized');
  }
  return UploadTasksNotifier(dao);
});

// ===========================================================================
// MediaValidator - 媒体文件校验器
// ===========================================================================

/// MediaValidator Provider
///
/// 媒体文件校验器
/// 发送前校验文件：存在性、格式、Magic Bytes、大小
final mediaValidatorProvider = Provider<MediaValidator>((ref) {
  final config = ref.watch(imConfigProvider);
  return MediaValidator(config: config);
});

// ===========================================================================
// MediaUploader - 媒体文件上传器
// ===========================================================================

/// MediaUploader Provider
///
/// 实际执行文件上传的组件
/// 支持图片（含缩略图）、视频（含缩略图）、普通文件
final mediaUploaderProvider = Provider<MediaUploader>((ref) {
  final imageProcessor = ref.watch(imageProcessorProvider);
  final uploadService = ref.watch(httpUploadServiceProvider);
  final config = ref.watch(imConfigProvider);

  return MediaUploader(
    imageProcessor: imageProcessor,
    uploadService: uploadService,
    config: config,
  );
});

// ===========================================================================
// MediaUploadQueue - 媒体上传队列
// ===========================================================================

/// MediaUploadQueue Provider
///
/// 媒体文件并行上传队列
/// - 最大 9 个并发任务
/// - 委托 MediaUploader 执行上传
/// - 独立任务互不阻塞
///
/// 使用方式：
/// ```dart
/// final queue = ref.watch(mediaUploadQueueProvider);
/// final result = await queue.enqueueImage(
///   messageId: message.id,  // 客户端生成的 UUID
///   localFilePath: '/path/to/image.jpg',
///   onProgress: (progress) => print('Progress: $progress'),
/// );
/// ```
final mediaUploadQueueProvider = Provider<MediaUploadQueue>((ref) {
  final uploader = ref.watch(mediaUploaderProvider);
  final uploadTasksNotifier = ref.watch(uploadTasksProvider.notifier);

  final queue = MediaUploadQueue(
    uploader: uploader,
    uploadTasksNotifier: uploadTasksNotifier,
  );

  ref.onDispose(() {
    queue.dispose();
  });

  return queue;
});

// ===========================================================================
// MediaMessageSender - 统一媒体消息发送器
// ===========================================================================

/// MediaMessageSender Provider
///
/// 统一的媒体消息发送器
/// 整合了图片/视频/文件的发送逻辑
///
/// 使用方式：
/// ```dart
/// final sender = ref.watch(mediaMessageSenderProvider);
///
/// // 发送图片（内部自动校验）
/// try {
///   final messageId = await sender.sendImageOptimistic(
///     file: file,
///     toJid: 'user@server',
///     fromJid: currentUserBareJid,
///   );
/// } catch (e) {
///   // 校验失败（格式、大小、Magic Bytes）
///   showError(e.toString());
/// }
/// ```
final mediaMessageSenderProvider = Provider<MediaMessageSender>((ref) {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final eventBus = ref.watch(imEventBusRequiredProvider);
  final uploadQueue = ref.watch(mediaUploadQueueProvider);
  final validator = ref.watch(mediaValidatorProvider);
  final uploadTasksNotifier = ref.watch(uploadTasksProvider.notifier);
  final queue = ref.watch(imPersistenceQueueRequiredProvider);
  final imageProcessor = ref.watch(imageProcessorProvider);
  final messagesDao = ref.watch(messagesDaoProvider);

  // Phase R17-fix: 注入连接可用性检查回调
  // 上传成功后检查连接状态，决定是发送 XMPP 还是标记为 pendingSend
  bool isConnectionAvailable() {
    final connectionState = ref.read(connectionProvider);
    return connectionState.isConnected;
  }

  return MediaMessageSender(
    sendCoordinator: sendCoordinator,
    eventBus: eventBus,
    uploadQueue: uploadQueue,
    validator: validator,
    uploadTasksNotifier: uploadTasksNotifier,
    queue: queue,
    imageProcessor: imageProcessor,
    messagesDao: messagesDao,
    isConnectionAvailable: isConnectionAvailable,
  );
});
