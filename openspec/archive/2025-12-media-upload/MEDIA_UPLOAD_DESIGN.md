# 媒体消息乐观更新 - 技术设计

> 创建时间: 2025-12-02

## 1. 核心代码设计

### 1.1 UploadTasks 表定义

```dart
// lib/features/im_v2/data/database/tables.dart

/// 上传任务表
///
/// 生命周期：用户选择文件 → 上传完成/失败
/// 成功后删除，失败后保留供重试
@TableIndex(name: 'idx_upload_tasks_status', columns: {#status})
class UploadTasks extends Table {
  // === Phase 1 使用 ===
  TextColumn get messageId => text()();        // 主键，关联 Messages.id
  TextColumn get localFilePath => text()();    // 本地文件路径
  TextColumn get contentType => text()();      // image/video/file
  IntColumn get totalBytes => integer()();     // 文件总大小（字节）
  TextColumn get status => text()();           // pending/processing/uploading/failed/completed
  TextColumn get errorMessage => text().nullable()();  // 失败原因
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  // === Phase 2 预留（断点续传）===
  IntColumn get uploadedBytes => integer().withDefault(const Constant(0))();
  TextColumn get uploadId => text().nullable()();     // 服务端上传会话ID
  TextColumn get remoteUrl => text().nullable()();    // 上传完成后的URL

  @override
  Set<Column> get primaryKey => {messageId};
}
```

### 1.2 UploadTasksDao

```dart
// lib/features/im_v2/data/database/daos/upload_tasks_dao.dart

@DriftAccessor(tables: [UploadTasks])
class UploadTasksDao extends DatabaseAccessor<AppDatabase>
    with _$UploadTasksDaoMixin {
  UploadTasksDao(super.db);

  /// 插入上传任务
  Future<void> insert(UploadTasksCompanion task) {
    return into(uploadTasks).insert(task);
  }

  /// 删除上传任务
  Future<void> deleteById(String messageId) {
    return (delete(uploadTasks)..where((t) => t.messageId.equals(messageId)))
        .go();
  }

  /// 查询单个任务
  Future<UploadTask?> getById(String messageId) {
    return (select(uploadTasks)..where((t) => t.messageId.equals(messageId)))
        .getSingleOrNull();
  }

  /// 按状态查询
  Future<List<UploadTask>> getByStatus(List<String> statuses) {
    return (select(uploadTasks)..where((t) => t.status.isIn(statuses))).get();
  }

  /// 更新状态
  Future<void> updateStatus(
    String messageId,
    String status, {
    String? errorMessage,
  }) {
    return (update(uploadTasks)..where((t) => t.messageId.equals(messageId)))
        .write(UploadTasksCompanion(
      status: Value(status),
      errorMessage: Value(errorMessage),
      updatedAt: Value(DateTime.now()),
    ));
  }

  /// 更新进度（Phase 2）
  Future<void> updateProgress(String messageId, int uploadedBytes) {
    return (update(uploadTasks)..where((t) => t.messageId.equals(messageId)))
        .write(UploadTasksCompanion(
      uploadedBytes: Value(uploadedBytes),
      updatedAt: Value(DateTime.now()),
    ));
  }

  /// 监听单个任务
  Stream<UploadTask?> watchById(String messageId) {
    return (select(uploadTasks)..where((t) => t.messageId.equals(messageId)))
        .watchSingleOrNull();
  }

  /// 监听指定状态的任务
  Stream<List<UploadTask>> watchByStatus(List<String> statuses) {
    return (select(uploadTasks)..where((t) => t.status.isIn(statuses))).watch();
  }
}
```

### 1.3 Provider 设计

```dart
// lib/features/im_v2/presentation/providers/upload_task_provider.dart

/// UploadTasksDao Provider
final uploadTasksDaoProvider = Provider<UploadTasksDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return UploadTasksDao(database);
});

/// 单个上传任务 Provider（响应式）
final uploadTaskProvider =
    StreamProvider.family<UploadTask?, String>((ref, messageId) {
  final dao = ref.watch(uploadTasksDaoProvider);
  return dao.watchById(messageId);
});

/// 所有进行中的上传任务
final activeUploadsProvider = StreamProvider<List<UploadTask>>((ref) {
  final dao = ref.watch(uploadTasksDaoProvider);
  return dao.watchByStatus(['pending', 'processing', 'uploading']);
});

/// 失败的上传任务
final failedUploadsProvider = StreamProvider<List<UploadTask>>((ref) {
  final dao = ref.watch(uploadTasksDaoProvider);
  return dao.watchByStatus(['failed']);
});

/// MediaUploadCoordinator Provider
final mediaUploadCoordinatorProvider = Provider<MediaUploadCoordinator>((ref) {
  return MediaUploadCoordinator(
    messagesDao: ref.watch(messagesDaoProvider),
    uploadTasksDao: ref.watch(uploadTasksDaoProvider),
    uploadService: ref.watch(fileUploadServiceProvider),
    imageProcessor: ref.watch(imageProcessorProvider),
    videoProcessor: ref.watch(videoProcessorProvider),
    xmppConnection: ref.watch(xmppConnectionProvider),
  );
});
```

### 1.4 MediaUploadCoordinator

```dart
// lib/features/im_v2/data/coordinators/media_upload_coordinator.dart

/// 媒体上传协调器
///
/// 负责：
/// 1. 创建占位消息（立即显示）
/// 2. 创建上传任务
/// 3. 后台处理（压缩/上传/发送）
/// 4. 更新状态
class MediaUploadCoordinator {
  final MessagesDao _messagesDao;
  final UploadTasksDao _uploadTasksDao;
  final FileUploadService _uploadService;
  final ImageProcessor _imageProcessor;
  final VideoProcessor _videoProcessor;
  final XmppConnection _xmppConnection;

  MediaUploadCoordinator({
    required MessagesDao messagesDao,
    required UploadTasksDao uploadTasksDao,
    required FileUploadService uploadService,
    required ImageProcessor imageProcessor,
    required VideoProcessor videoProcessor,
    required XmppConnection xmppConnection,
  })  : _messagesDao = messagesDao,
        _uploadTasksDao = uploadTasksDao,
        _uploadService = uploadService,
        _imageProcessor = imageProcessor,
        _videoProcessor = videoProcessor,
        _xmppConnection = xmppConnection;

  /// 发送媒体消息
  ///
  /// 立即返回，后台处理上传
  Future<void> send({
    required String messageId,
    required String localFilePath,
    required String conversationJid,
    required String currentUserJid,
    required MessageContentType contentType,
    MessageReplyInfo? reply,
  }) async {
    final file = File(localFilePath);
    final fileSize = await file.length();
    final fileName = path.basename(localFilePath);

    // ========== Step 1: 立即创建占位消息 ==========
    final message = ImMessage(
      id: messageId,
      fromJid: currentUserJid,
      toJid: conversationJid,
      body: _getPlaceholderBody(contentType, fileName),
      timestamp: DateTime.now(),
      type: JidHelper.isGroupJid(conversationJid) ? 'groupchat' : 'chat',
      isSentByMe: true,
      status: MessageStatus.sending,
      contentType: contentType,
      reply: reply,
      // media 暂时为空，上传完成后填充
    );
    await _messagesDao.insert(MessageMapper.toCompanion(message));

    // ========== Step 2: 创建上传任务 ==========
    await _uploadTasksDao.insert(UploadTasksCompanion(
      messageId: Value(messageId),
      localFilePath: Value(localFilePath),
      contentType: Value(contentType.name),
      totalBytes: Value(fileSize),
      status: const Value('pending'),
      createdAt: Value(DateTime.now()),
      updatedAt: Value(DateTime.now()),
    ));

    // ========== Step 3: 后台处理（不阻塞） ==========
    unawaited(_processInBackground(messageId));
  }

  /// 后台处理流程
  Future<void> _processInBackground(String messageId) async {
    try {
      final task = await _uploadTasksDao.getById(messageId);
      if (task == null) return;

      final contentType = MessageContentType.values.byName(task.contentType);

      // --- 3.1 预处理（压缩/提取元数据）---
      await _uploadTasksDao.updateStatus(messageId, 'processing');

      final processed = await _preprocess(
        filePath: task.localFilePath,
        contentType: contentType,
      );

      // --- 3.2 上传文件 ---
      await _uploadTasksDao.updateStatus(messageId, 'uploading');

      final remoteUrl = await _uploadService.upload(
        filePath: processed.filePath,
        onProgress: (sent, total) {
          // Phase 2: 更新 uploadedBytes
          // _uploadTasksDao.updateProgress(messageId, sent);
        },
      );

      // --- 3.3 上传缩略图（如果有）---
      String? thumbnailUrl;
      if (processed.thumbnailPath != null) {
        thumbnailUrl = await _uploadService.upload(
          filePath: processed.thumbnailPath!,
        );
      }

      // --- 3.4 更新消息（填充 media 信息）---
      final originalMessage = await _messagesDao.getById(messageId);
      if (originalMessage == null) return;

      final updatedMessage = MessageMapper.toDomain(originalMessage).copyWith(
        status: MessageStatus.sent,
        media: MessageMediaInfo(
          fileUrl: remoteUrl,
          fileName: processed.fileName,
          fileSize: processed.fileSize,
          mimeType: processed.mimeType,
          thumbnailUrl: thumbnailUrl,
          mediaWidth: processed.width,
          mediaHeight: processed.height,
          mediaDuration: processed.duration,
        ),
      );
      await _messagesDao.update(MessageMapper.toCompanion(updatedMessage));

      // --- 3.5 发送 XMPP 消息 ---
      await _sendXmppMessage(updatedMessage);

      // --- 3.6 清理上传任务 ---
      await _uploadTasksDao.deleteById(messageId);

    } catch (e, stack) {
      // --- 失败处理 ---
      debugPrint('Upload failed: $e\n$stack');
      await _uploadTasksDao.updateStatus(
        messageId,
        'failed',
        errorMessage: e.toString(),
      );
      await _messagesDao.updateStatus(messageId, MessageStatus.failed.name);
    }
  }

  /// 重试上传
  Future<void> retry(String messageId) async {
    final task = await _uploadTasksDao.getById(messageId);
    if (task == null) {
      throw Exception('上传任务不存在');
    }

    // 检查本地文件是否还在
    final file = File(task.localFilePath);
    if (!await file.exists()) {
      throw Exception('本地文件已删除，请重新选择');
    }

    // 重置状态，重新处理
    await _uploadTasksDao.updateStatus(messageId, 'pending');
    await _messagesDao.updateStatus(messageId, MessageStatus.sending.name);

    unawaited(_processInBackground(messageId));
  }

  /// 应用启动时恢复未完成的上传
  Future<void> recoverPendingUploads() async {
    final pendingTasks = await _uploadTasksDao.getByStatus([
      'pending',
      'processing',
      'uploading',
    ]);

    for (final task in pendingTasks) {
      final file = File(task.localFilePath);

      if (await file.exists()) {
        // 文件还在，重新处理
        unawaited(_processInBackground(task.messageId));
      } else {
        // 文件不在了，标记失败
        await _uploadTasksDao.updateStatus(
          task.messageId,
          'failed',
          errorMessage: '本地文件已删除',
        );
        await _messagesDao.updateStatus(
          task.messageId,
          MessageStatus.failed.name,
        );
      }
    }
  }

  /// 预处理（压缩/提取元数据）
  Future<ProcessedFile> _preprocess({
    required String filePath,
    required MessageContentType contentType,
  }) async {
    switch (contentType) {
      case MessageContentType.image:
        return _preprocessImage(filePath);
      case MessageContentType.video:
        return _preprocessVideo(filePath);
      default:
        return _preprocessFile(filePath);
    }
  }

  Future<ProcessedFile> _preprocessImage(String filePath) async {
    // 压缩图片
    final compressed = await _imageProcessor.compress(filePath);
    final dimensions = await _imageProcessor.getImageDimensions(compressed);

    return ProcessedFile(
      filePath: compressed,
      fileName: path.basename(compressed),
      fileSize: await File(compressed).length(),
      mimeType: 'image/jpeg',
      width: dimensions.width,
      height: dimensions.height,
    );
  }

  Future<ProcessedFile> _preprocessVideo(String filePath) async {
    // 提取视频信息（这里可能慢，但不阻塞 UI）
    final info = await _videoProcessor.getVideoInfo(filePath);

    // 生成缩略图
    final thumbnail = await _videoProcessor.generateThumbnail(filePath);

    return ProcessedFile(
      filePath: filePath, // 视频不压缩（Phase 2 可选）
      fileName: path.basename(filePath),
      fileSize: await File(filePath).length(),
      mimeType: 'video/mp4',
      width: info.width,
      height: info.height,
      duration: info.duration,
      thumbnailPath: thumbnail,
    );
  }

  Future<ProcessedFile> _preprocessFile(String filePath) async {
    return ProcessedFile(
      filePath: filePath,
      fileName: path.basename(filePath),
      fileSize: await File(filePath).length(),
      mimeType: lookupMimeType(filePath) ?? 'application/octet-stream',
    );
  }

  String _getPlaceholderBody(MessageContentType contentType, String fileName) {
    switch (contentType) {
      case MessageContentType.image:
        return '[图片]';
      case MessageContentType.video:
        return '[视频]';
      case MessageContentType.audio:
        return '[语音]';
      case MessageContentType.file:
        return '[文件] $fileName';
      default:
        return '';
    }
  }

  Future<void> _sendXmppMessage(ImMessage message) async {
    // 调用现有的 XMPP 发送逻辑
    // ...
  }
}

/// 处理后的文件信息
class ProcessedFile {
  final String filePath;
  final String fileName;
  final int fileSize;
  final String mimeType;
  final int? width;
  final int? height;
  final int? duration;
  final String? thumbnailPath;

  ProcessedFile({
    required this.filePath,
    required this.fileName,
    required this.fileSize,
    required this.mimeType,
    this.width,
    this.height,
    this.duration,
    this.thumbnailPath,
  });
}
```

### 1.5 消息气泡更新

```dart
// lib/features/im_v2/presentation/widgets/business/image_message_bubble.dart

class ImageMessageBubble extends ConsumerWidget {
  final ImMessage message;

  const ImageMessageBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 查询上传任务
    final uploadTaskAsync = ref.watch(uploadTaskProvider(message.id));

    return uploadTaskAsync.when(
      data: (task) {
        if (task != null) {
          // ===== 发送中：显示本地文件 + 状态遮罩 =====
          return _buildLocalPreview(context, task);
        } else {
          // ===== 已完成：显示远程文件 =====
          return _buildRemoteImage(context);
        }
      },
      loading: () => _buildPlaceholder(),
      error: (_, __) => _buildRemoteImage(context),
    );
  }

  Widget _buildLocalPreview(BuildContext context, UploadTask task) {
    return Stack(
      children: [
        // 本地图片预览
        Image.file(
          File(task.localFilePath),
          fit: BoxFit.cover,
          width: 200,
          height: 200,
        ),
        // 状态遮罩
        Positioned.fill(
          child: MediaUploadOverlay(task: task),
        ),
      ],
    );
  }

  Widget _buildRemoteImage(BuildContext context) {
    if (message.media?.fileUrl == null) {
      return _buildPlaceholder();
    }
    return CachedNetworkImage(
      imageUrl: message.media!.fileUrl!,
      fit: BoxFit.cover,
      width: 200,
      height: 200,
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      width: 200,
      height: 200,
      color: Colors.grey[300],
      child: const Icon(Icons.image, size: 48),
    );
  }
}
```

### 1.6 上传状态遮罩

```dart
// lib/features/im_v2/presentation/widgets/business/media_upload_overlay.dart

class MediaUploadOverlay extends StatelessWidget {
  final UploadTask task;

  const MediaUploadOverlay({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withOpacity(0.4),
      child: Center(
        child: _buildContent(context),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    switch (task.status) {
      case 'pending':
      case 'processing':
        return const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 8),
            Text('处理中...', style: TextStyle(color: Colors.white)),
          ],
        );

      case 'uploading':
        // Phase 1: 转圈
        // Phase 2: 显示百分比 task.uploadedBytes / task.totalBytes
        return const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 8),
            Text('上传中...', style: TextStyle(color: Colors.white)),
          ],
        );

      case 'failed':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error, color: Colors.red, size: 32),
            const SizedBox(height: 8),
            const Text('发送失败', style: TextStyle(color: Colors.white)),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => _retry(context),
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        );

      default:
        return const SizedBox.shrink();
    }
  }

  void _retry(BuildContext context) {
    // 调用重试逻辑
    final container = ProviderScope.containerOf(context);
    final coordinator = container.read(mediaUploadCoordinatorProvider);
    coordinator.retry(task.messageId);
  }
}
```

## 2. 状态流转图

```
┌─────────────────────────────────────────────────────────────────┐
│                        用户选择文件                              │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│  Message: status=sending, media=null                            │
│  UploadTask: status=pending                                     │
│  UI: 显示本地预览 + "等待中"                                      │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│  UploadTask: status=processing                                  │
│  UI: 显示本地预览 + "处理中..."                                   │
│  后台: 压缩/提取元数据                                           │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│  UploadTask: status=uploading                                   │
│  UI: 显示本地预览 + "上传中..."                                   │
│  后台: 上传文件                                                  │
└─────────────────────────────────────────────────────────────────┘
                              │
              ┌───────────────┴───────────────┐
              ▼                               ▼
┌─────────────────────────┐     ┌─────────────────────────┐
│  成功                    │     │  失败                    │
│  Message: status=sent    │     │  Message: status=failed  │
│  Message: media=远程URL  │     │  UploadTask: status=failed│
│  UploadTask: 删除        │     │  UI: 显示重试按钮         │
│  UI: 显示远程图片        │     │                          │
└─────────────────────────┘     └─────────────────────────┘
                                              │
                                              │ 用户点击重试
                                              ▼
                                ┌─────────────────────────┐
                                │  重新进入 pending 状态   │
                                └─────────────────────────┘
```

## 3. 注意事项

1. **unawaited**: 后台处理使用 `unawaited()` 确保不阻塞
2. **错误捕获**: 每个步骤都可能失败，需要完整的 try-catch
3. **文件存在检查**: 重试前检查本地文件是否还在
4. **内存管理**: 大文件处理注意内存使用
5. **取消上传**: Phase 2 可以添加取消功能
