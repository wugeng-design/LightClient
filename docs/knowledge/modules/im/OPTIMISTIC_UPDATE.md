# IM 消息乐观更新机制

> 创建时间: 2025-12-01
> 适用范围: IM v2 模块消息发送流程

---

## 1. 核心概念

**乐观更新 (Optimistic Update)**: 在网络请求完成前，先假设操作会成功，立即更新 UI，然后在后台执行实际操作。如果失败，再回滚或标记错误状态。

**优势**:
- 用户体验流畅，无需等待网络响应
- 消息立即出现在聊天列表中
- 符合微信等主流 IM 的交互模式

---

## 2. 文本消息乐观更新

### 2.1 关键文件

- `lib/features/im_v2/data/services/message_sender.dart` - 发送逻辑
- `lib/features/im_v2/data/dao/messages_dao.dart` - 数据库操作
- `lib/features/im_v2/data/services/persistence_queue.dart` - 持久化队列

### 2.2 流程图

```
用户点击发送
    │
    ▼
┌─────────────────────────────────────┐
│ 1. 创建 ImMessage (status=sending)  │
│    - 生成唯一 messageId             │
│    - 设置 fromJid, toJid, body      │
│    - timestamp = 本地时间           │
└─────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────┐
│ 2. 立即保存到数据库                  │
│    InsertMode.replace (upsert)      │
│    → UI 通过 watch 立即显示消息      │
└─────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────┐
│ 3. 序列化为 XMPP Stanza 并发送       │
│    - 带超时机制                      │
└─────────────────────────────────────┘
    │
    ├─── 成功 ───▶ 更新 status=sent
    │
    └─── 失败 ───▶ 更新 status=failed
```

### 2.3 关键代码

```dart
// message_sender.dart
Future<void> send(ImMessage message) async {
  // 1. 保存到数据库 (status=sending) - 乐观更新
  final sendingMessage = message.copyWith(status: MessageStatus.sending);
  await _queue.enqueue([SaveMessage(sendingMessage)]);

  // 2. 序列化为 Stanza
  final stanza = _serializer.serialize(sendingMessage, type: type);

  // 3. 发送（带超时）
  try {
    await _connection.sendStanza(stanza).timeout(Duration(seconds: 30));

    // 4. 成功，更新状态
    await _queue.enqueue([
      UpdateMessageStatus(messageId: message.id, newStatus: MessageStatus.sent)
    ]);
  } catch (e) {
    // 5. 失败，标记错误状态
    await _queue.enqueue([
      UpdateMessageStatus(messageId: message.id, newStatus: MessageStatus.failed)
    ]);
  }
}
```

### 2.4 数据库 Upsert 机制

```dart
// messages_dao.dart
Future<void> insertMessage(MessagesCompanion message) async {
  // InsertMode.replace: 如果主键冲突，覆盖现有记录
  // 这确保了同一消息的状态更新不会创建重复记录
  await into(messages).insert(message, mode: InsertMode.replace);
}
```

**为什么用 `InsertMode.replace`**:
- 发送时保存 `status=sending`
- 收到服务器确认时更新 `status=sent`
- 使用相同的 `messageId`，replace 模式自动覆盖

---

## 3. 媒体消息乐观更新

### 3.1 关键文件

- `lib/features/im_v2/data/services/video_message_sender.dart`
- `lib/features/im_v2/data/services/image_message_sender.dart`
- `lib/features/im_v2/data/services/file_message_sender.dart`

### 3.2 流程图

```
用户选择媒体文件
    │
    ▼
┌─────────────────────────────────────┐
│ 1. 生成消息 ID                       │
│ 2. 创建占位消息 (本地文件路径)        │
│    - media.fileUrl = file.path      │
│    - status = sending               │
└─────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────┐
│ 3. 通过 EventBus 立即通知 UI         │
│    _eventBus.emit(MessageReceived)  │
│    → UI 使用本地路径显示预览         │
└─────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────┐
│ 4. 后台上传文件到服务器              │
│    - 发送进度回调                    │
└─────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────┐
│ 5. 上传成功后发送 XMPP 消息          │
│    - 更新 media.fileUrl = 服务器URL │
│    - 更新 status = sent             │
└─────────────────────────────────────┘
```

### 3.3 关键代码

```dart
// video_message_sender.dart
Future<void> sendVideo({
  required File file,
  required String toJid,
  required String fromJid,
  required String type,
  Function(String stage, double progress)? onProgress,
}) async {
  // 1. 生成消息 ID
  final messageId = _idGenerator.generateId();

  // 2. 生成缩略图（如果可能）
  final thumbnail = await _generateThumbnail(file);

  // 3.【乐观更新】创建占位消息，使用本地文件路径
  final placeholderMessage = ImMessage(
    id: messageId,
    fromJid: fromJid,
    toJid: toJid,
    type: type == 'groupchat' ? MessageType.groupchat : MessageType.chat,
    timestamp: DateTime.now(),
    status: MessageStatus.sending,
    media: MessageMediaInfo(
      mediaType: MediaType.video,
      fileUrl: file.path,           // ← 本地路径，立即可显示
      thumbnailUrl: thumbnail?.path, // ← 本地缩略图
      fileName: path.basename(file.path),
      fileSize: await file.length(),
    ),
  );

  // 4. 立即通过 EventBus 通知 UI 显示
  _eventBus.emit(MessageReceived(placeholderMessage));

  // 5. 后台上传文件
  onProgress?.call('uploading', 0);
  final uploadResult = await _uploader.uploadVideo(
    file: file,
    thumbnail: thumbnail,
    onProgress: (p) => onProgress?.call('uploading', p),
  );

  // 6. 上传成功，更新消息并发送
  if (uploadResult.isSuccess) {
    final finalMessage = placeholderMessage.copyWith(
      media: placeholderMessage.media?.copyWith(
        fileUrl: uploadResult.videoUrl,      // ← 服务器 URL
        thumbnailUrl: uploadResult.thumbUrl,
      ),
    );

    // 发送 XMPP 消息
    await _messageSender.send(finalMessage);
  } else {
    // 上传失败，标记错误状态
    await _queue.enqueue([
      UpdateMessageStatus(messageId: messageId, newStatus: MessageStatus.failed)
    ]);
  }
}
```

### 3.4 本地文件显示

UI 组件（如 `VideoMessageBubble`）需要同时支持本地路径和网络 URL：

```dart
// 判断是本地文件还是网络 URL
Widget buildThumbnail(String? url) {
  if (url == null) return placeholder;

  if (url.startsWith('http')) {
    return CachedNetworkImage(imageUrl: url);
  } else {
    return Image.file(File(url)); // 本地文件
  }
}
```

---

## 4. 消息状态流转

### 4.1 状态枚举

```dart
enum MessageStatus {
  sending,   // 发送中（乐观更新后的初始状态）
  sent,      // 已发送（服务器确认）
  delivered, // 已送达（对方客户端确认）
  read,      // 已读（对方已读回执）
  failed,    // 发送失败
}
```

### 4.2 状态流转图

```
发送流程:
┌─────────┐    成功    ┌─────────┐    送达回执    ┌───────────┐    已读回执    ┌─────────┐
│ sending │ ─────────▶ │  sent   │ ────────────▶ │ delivered │ ────────────▶ │  read   │
└─────────┘            └─────────┘               └───────────┘               └─────────┘
     │
     │ 失败/超时
     ▼
┌─────────┐
│ failed  │ ──── 重试 ────▶ sending
└─────────┘

接收流程:
┌───────────────┐
│ 直接 delivered │  （收到的消息，无需 sending 状态）
└───────────────┘
```

### 4.3 UI 状态显示

```dart
// message_bubble.dart
Widget _buildStatusIndicator(MessageStatus status) {
  switch (status) {
    case MessageStatus.sending:
      return SizedBox(
        width: 12, height: 12,
        child: CircularProgressIndicator(strokeWidth: 1.5),
      );
    case MessageStatus.sent:
      return Icon(Icons.check, size: 14, color: Colors.grey);
    case MessageStatus.delivered:
      return Icon(Icons.done_all, size: 14, color: Colors.grey);
    case MessageStatus.read:
      return Icon(Icons.done_all, size: 14, color: Colors.blue);
    case MessageStatus.failed:
      return Icon(Icons.error_outline, size: 14, color: Colors.red);
  }
}
```

---

## 5. 失败重试机制

### 5.1 关键文件

- `lib/features/im_v2/presentation/pages/mixins/chat_message_actions_mixin.dart`
- `lib/features/im_v2/presentation/providers/messages_provider.dart`
- `lib/features/im_v2/data/services/send_coordinator.dart`

### 5.2 流程

```dart
// 1. 用户长按失败消息，选择"重试"
case MessageMenuAction.retry:
  await onRetryMessage(message.id);
  break;

// 2. 调用重试逻辑
Future<void> onRetryMessage(String messageId) async {
  showSnackBar('正在重试...');
  final actions = ref.read(messageActionsProvider);
  final result = await actions.resendMessage(messageId);

  if (result.isSuccess) {
    showSnackBar('重试成功');
  } else {
    showSnackBar('重试失败: ${result.error}');
  }
}

// 3. MessageActions.resendMessage
Future<Result<void>> resendMessage(String messageId) async {
  // 从数据库读取原消息
  final dbMessage = await _messagesDao.getById(messageId);
  if (dbMessage == null) return Result.failure('消息不存在');

  // 调用 SendCoordinator 重发
  return _sendCoordinator.resendMessage(messageId);
}

// 4. SendCoordinator.resendMessage
Future<Result<void>> resendMessage(String messageId) async {
  // 更新状态为 sending
  await _queue.enqueue([
    UpdateMessageStatus(messageId: messageId, newStatus: MessageStatus.sending)
  ]);

  // 重新发送
  // ...
}
```

---

## 6. EventBus 事件

### 6.1 相关事件

```dart
// 消息相关事件
class MessageReceived extends ImEvent {
  final ImMessage message;
}

class MessageStatusUpdated extends ImEvent {
  final String messageId;
  final MessageStatus newStatus;
}

class FileUploadProgress extends ImEvent {
  final String messageId;
  final double progress;
  final String stage; // 'compressing', 'uploading', 'sending'
}
```

### 6.2 UI 监听

```dart
// 在 ChatDetailPage 中监听
ref.listen(messageEventsProvider, (_, event) {
  if (event is MessageReceived) {
    // 新消息，滚动到底部
  } else if (event is MessageStatusUpdated) {
    // 状态更新，UI 自动刷新（通过 Drift watch）
  }
});
```

---

## 7. 注意事项

### 7.1 时间戳处理

- 乐观更新时使用本地时间
- 收到服务器确认后，时间戳可能被服务器时间覆盖
- 这是可接受的行为，确保消息顺序与服务器一致

### 7.2 消息 ID 唯一性

- 使用 UUID 或 XMPP 标准 ID 生成器
- 确保发送和确认使用相同 ID
- `InsertMode.replace` 依赖 ID 匹配

### 7.3 离线消息

- 发送时如果离线，立即标记为 `failed`
- 用户可在恢复连接后手动重试

---

**最后更新**: 2025-12-01
**维护者**: IM 开发组
