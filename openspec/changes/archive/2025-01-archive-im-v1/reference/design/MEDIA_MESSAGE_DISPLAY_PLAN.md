# 多媒体消息显示技术方案

## 一、当前状态分析

### 已完成

- ✅ `ImMessage` 实体支持多媒体字段
  - `fileUrl` - 文件URL
  - `fileName` - 文件名
  - `mimeType` - MIME类型
  - `fileSize` - 文件大小（字节）
  - `mediaWidth` - 媒体宽度（像素）
  - `mediaHeight` - 媒体高度（像素）
  - `mediaDuration` - 媒体时长（毫秒）
  - `audioWaveform` - 音频波形数据
  - `thumbnailUrl` - 缩略图URL

- ✅ `MessageMapper.toChatCoreMessage()` 已实现消息类型转换
  - `MessageContentType.image` → `ImageMessage`
  - `MessageContentType.video` → `VideoMessage`
  - `MessageContentType.audio` → `AudioMessage`
  - `MessageContentType.file` → `FileMessage`
  - `MessageContentType.text` → `TextMessage`

- ✅ **数据库持久化已完成（2025-11-15新增）**
  - Messages表已添加所有媒体字段（contentType, fileUrl, fileName, fileSize, mimeType等）
  - Drift映射器已更新，支持ImMessage与数据库记录的双向转换
  - 数据库版本升级至v2，包含完整迁移脚本

- ✅ `Builders` 框架已在 Chat 组件中使用
  - `textMessageBuilder` - 富文本消息（@提及、链接等）
  - `systemMessageBuilder` - 系统消息（日期分隔符）
  - `composerBuilder` - 自定义输入框
  - `scrollToBottomBuilder` - 滚动到底部按钮

### 缺失组件

- ✅ 图片消息显示组件（ImageMessageWidget）**[已完成 2025-11-15]**
- ✅ 视频消息显示组件（VideoMessageWidget）**[已完成 2025-11-15]**
- ✅ 音频消息显示组件（AudioMessageWidget）**[已完成 2025-11-15]**
- ✅ 文件消息显示组件（FileMessageWidget）**[已完成 2025-11-15]**
- ✅ Chat 组件中已注册这些 Builder（imageMessageBuilder, etc.）**[已完成 2025-11-15]**

---

## 二、flutter_chat_core 消息类型分析

### 2.1 消息类型继承关系

```
sealed class Message
  ├── TextMessage (text)
  ├── TextStreamMessage (textStream)
  ├── ImageMessage (image)
  ├── VideoMessage (video)
  ├── AudioMessage (audio)
  ├── FileMessage (file)
  ├── SystemMessage (system)
  ├── CustomMessage (custom)
  └── UnsupportedMessage (unsupported)
```

### 2.2 各消息类型关键属性

#### ImageMessage
```dart
const factory Message.image({
  required MessageID id,
  required UserID authorId,
  @EpochDateTimeConverter() DateTime? createdAt,
  MessageStatus? status,

  required String source,        // 图片URL（必须）
  String? text,                  // 图片说明文字
  String? thumbhash,            // ThumbHash占位图
  String? blurhash,             // BlurHash占位图
  double? width,                // 宽度（像素）
  double? height,               // 高度（像素）
  int? size,                    // 文件大小（字节）
  bool? hasOverlay,             // 是否需要遮罩（NSFW等）
  Map<String, dynamic>? metadata,
}) = ImageMessage;
```

#### VideoMessage
```dart
const factory Message.video({
  required MessageID id,
  required UserID authorId,
  @EpochDateTimeConverter() DateTime? createdAt,
  MessageStatus? status,

  required String source,        // 视频URL（必须）
  String? text,                  // 视频说明
  String? name,                  // 视频文件名
  int? size,                     // 文件大小（字节）
  double? width,                 // 宽度（像素）
  double? height,                // 高度（像素）
  Map<String, dynamic>? metadata,
}) = VideoMessage;
```

#### AudioMessage
```dart
const factory Message.audio({
  required MessageID id,
  required UserID authorId,
  @EpochDateTimeConverter() DateTime? createdAt,
  MessageStatus? status,

  required String source,              // 音频URL（必须）
  @DurationConverter() required Duration duration,  // 时长（必须）
  String? text,                        // 说明文字
  int? size,                           // 文件大小（字节）
  List<double>? waveform,              // 波形数据
  Map<String, dynamic>? metadata,
}) = AudioMessage;
```

#### FileMessage
```dart
const factory Message.file({
  required MessageID id,
  required UserID authorId,
  @EpochDateTimeConverter() DateTime? createdAt,
  MessageStatus? status,

  required String source,        // 文件URL（必须）
  required String name,          // 文件名（必须）
  int? size,                     // 文件大小（字节）
  String? mimeType,              // MIME类型
  Map<String, dynamic>? metadata,
}) = FileMessage;
```

---

## 三、Builders API 分析

### 3.1 Builder 函数签名

```dart
// 图片消息 Builder
typedef ImageMessageBuilder = Widget Function(
  BuildContext,
  ImageMessage,
  int index, {
  required bool isSentByMe,
  MessageGroupStatus? groupStatus,
});

// 文件消息 Builder
typedef FileMessageBuilder = Widget Function(
  BuildContext,
  FileMessage,
  int index, {
  required bool isSentByMe,
  MessageGroupStatus? groupStatus,
});

// 视频消息 Builder
typedef VideoMessageBuilder = Widget Function(
  BuildContext,
  VideoMessage,
  int index, {
  required bool isSentByMe,
  MessageGroupStatus? groupStatus,
});

// 音频消息 Builder
typedef AudioMessageBuilder = Widget Function(
  BuildContext,
  AudioMessage,
  int index, {
  required bool isSentByMe,
  MessageGroupStatus? groupStatus,
});
```

### 3.2 Builders 注册示例

```dart
Chat(
  chatController: _chatController,
  currentUserId: currentUserId,
  builders: Builders(
    // 图片消息
    imageMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
      return ImageMessageWidget(
        message: message,
        isSentByMe: isSentByMe,
        groupStatus: groupStatus,
      );
    },
    // 文件消息
    fileMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
      return FileMessageWidget(
        message: message,
        isSentByMe: isSentByMe,
        groupStatus: groupStatus,
      );
    },
    // 音频消息
    audioMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
      return AudioMessageWidget(
        message: message,
        isSentByMe: isSentByMe,
        groupStatus: groupStatus,
      );
    },
    // 视频消息
    videoMessageBuilder: (context, message, index, {required isSentByMe, groupStatus}) {
      return VideoMessageWidget(
        message: message,
        isSentByMe: isSentByMe,
        groupStatus: groupStatus,
      );
    },
    // ... 其他已实现的 builders
  ),
)
```

---

## 四、消息类型与属性对照表

| 消息类型 | flutter_chat_core | ImMessage 属性 | 显示功能要求 |
|---------|------------------|----------------|------------|
| **图片** | `ImageMessage` | fileUrl, mediaWidth, mediaHeight, fileSize | 缩略图显示、点击查看大图、长按保存 |
| **视频** | `VideoMessage` | fileUrl, mediaWidth, mediaHeight, fileName, mediaDuration | 缩略图+播放按钮、点击全屏播放 |
| **音频** | `AudioMessage` | fileUrl, mediaDuration, audioWaveform, fileSize | 波形图显示、播放/暂停、进度条 |
| **文件** | `FileMessage` | fileUrl, fileName, fileSize, mimeType | 文件图标、文件名、大小、点击下载 |

---

## 五、实施路径

### 阶段 1：图片消息（优先级：高）

**预计工时：2-3小时**

**文件结构**：
```
lib/features/im/presentation/widgets/media/
├── image_message_widget.dart      # 图片消息组件
├── image_preview_page.dart        # 全屏预览页面
└── media_utils.dart               # 媒体工具函数
```

**功能要求**：
- 加载网络图片（使用 cached_network_image）
- 显示加载进度和错误状态
- 自适应尺寸（最大宽度 250px）
- 点击进入全屏预览（Hero 动画）
- 全屏预览支持缩放（photo_view）
- 长按保存到相册
- 显示气泡样式（背景色、圆角）
- 显示时间戳和消息状态

**核心代码示例**：
```dart
class ImageMessageWidget extends ConsumerWidget {
  final ImageMessage message;
  final bool isSentByMe;
  final MessageGroupStatus? groupStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatTheme = context.watch<ChatTheme>();
    final backgroundColor = isSentByMe
        ? chatTheme.colors.primary
        : chatTheme.colors.surfaceContainer;

    return ClipRRect(
      borderRadius: chatTheme.shape,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 250),
        decoration: BoxDecoration(color: backgroundColor),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // 图片内容
            GestureDetector(
              onTap: () => _openPreview(context),
              onLongPress: () => _showSaveDialog(context),
              child: Hero(
                tag: 'image_${message.id}',
                child: CachedNetworkImage(
                  imageUrl: message.source,
                  width: message.width?.clamp(100, 250) ?? 200,
                  height: message.height?.clamp(100, 300) ?? 150,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => _buildPlaceholder(),
                  errorWidget: (_, __, ___) => _buildErrorWidget(),
                ),
              ),
            ),
            // 说明文字（如果有）
            if (message.text != null && message.text!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(message.text!),
              ),
            // 时间戳 + 状态
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 4),
              child: TimeAndStatus(
                time: message.createdAt,
                status: message.resolvedStatus,
                showStatus: isSentByMe,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

---

### 阶段 2：文件消息（优先级：高）

**预计工时：1-1.5小时**

**文件结构**：
```
lib/features/im/presentation/widgets/media/
└── file_message_widget.dart       # 文件消息组件
```

**功能要求**：
- 显示文件类型图标（根据 mimeType 或扩展名）
- 显示文件名（可能需要截断）
- 显示文件大小（格式化：KB, MB）
- 点击下载文件
- 显示下载进度
- 下载完成后点击打开文件

**核心代码示例**：
```dart
class FileMessageWidget extends ConsumerWidget {
  final FileMessage message;
  final bool isSentByMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatTheme = context.watch<ChatTheme>();
    return Container(
      constraints: const BoxConstraints(maxWidth: 250),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isSentByMe
            ? chatTheme.colors.primary
            : chatTheme.colors.surfaceContainer,
        borderRadius: chatTheme.shape,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_getFileIcon(message.mimeType), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  _formatFileSize(message.size),
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.download),
            onPressed: () => _downloadFile(context),
          ),
        ],
      ),
    );
  }
}
```

---

### 阶段 3：音频消息（优先级：中）

**预计工时：3-4小时**

**文件结构**：
```
lib/features/im/presentation/widgets/media/
├── audio_message_widget.dart      # 音频消息组件
└── audio_player_controller.dart   # 音频播放器控制器
```

**功能要求**：
- 播放/暂停按钮
- 波形可视化（如果有 waveform 数据）
- 播放进度条（可拖动）
- 当前时间/总时长显示
- 播放速度控制（0.5x, 1x, 1.5x, 2x）
- 全局唯一播放（播放一条时暂停其他）

**核心代码示例**：
```dart
class AudioMessageWidget extends ConsumerStatefulWidget {
  final AudioMessage message;
  final bool isSentByMe;
}

class _AudioMessageWidgetState extends ConsumerState<AudioMessageWidget> {
  late AudioPlayer _player;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 播放/暂停按钮
          IconButton(
            icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
            onPressed: _togglePlayPause,
          ),
          // 波形或进度条
          Expanded(
            child: widget.message.waveform != null
                ? _buildWaveform()
                : _buildProgressBar(),
          ),
          // 时长
          Text(_formatDuration(_duration)),
        ],
      ),
    );
  }
}
```

---

### 阶段 4：视频消息（优先级：中低）

**预计工时：4-5小时**

**文件结构**：
```
lib/features/im/presentation/widgets/media/
├── video_message_widget.dart      # 视频消息组件
└── video_player_page.dart         # 全屏播放页面
```

**功能要求**：
- 显示视频缩略图（首帧或服务器提供）
- 中央播放按钮
- 显示视频时长
- 点击进入全屏播放
- 全屏播放控制（播放/暂停、进度、音量、全屏）
- 支持画中画（可选）

**核心代码示例**：
```dart
class VideoMessageWidget extends StatelessWidget {
  final VideoMessage message;
  final bool isSentByMe;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _openVideoPlayer(context),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 视频缩略图
          Container(
            width: message.width ?? 200,
            height: message.height ?? 150,
            color: Colors.black,
            child: message.metadata?['thumbnailUrl'] != null
                ? Image.network(message.metadata!['thumbnailUrl'])
                : Icon(Icons.videocam, size: 50, color: Colors.white54),
          ),
          // 播放按钮
          Container(
            decoration: BoxDecoration(
              color: Colors.black54,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.play_arrow, size: 50, color: Colors.white),
          ),
          // 时长标签
          Positioned(
            bottom: 8,
            right: 8,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              color: Colors.black54,
              child: Text(
                _formatDuration(message.metadata?['duration']),
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
```

---

## 六、依赖包

### pubspec.yaml 添加

```yaml
dependencies:
  # 图片相关
  cached_network_image: ^3.3.1    # 图片缓存加载
  photo_view: ^0.14.0              # 图片预览缩放
  image_gallery_saver: ^2.0.3      # 保存图片到相册

  # 音频相关
  just_audio: ^0.9.35              # 音频播放
  audio_waveforms: ^1.0.5          # 波形显示

  # 视频相关
  video_player: ^2.8.1             # 视频播放
  chewie: ^1.7.4                   # 视频播放器UI

  # 文件相关
  open_file: ^3.3.2                # 打开文件
  dio: ^5.4.0                      # 文件下载
  path_provider: ^2.1.1            # 文件路径

  # 权限
  permission_handler: ^11.0.1      # 权限请求（存储、麦克风等）
```

---

## 七、注意事项

### 7.1 样式一致性
- 所有媒体消息都需要遵循 ChatTheme 的颜色方案
- 发送消息使用 `chatTheme.colors.primary`
- 接收消息使用 `chatTheme.colors.surfaceContainer`
- 圆角使用 `chatTheme.shape`
- 字体使用 `chatTheme.typography`

### 7.2 性能优化
- 图片使用 cached_network_image 缓存
- 音频/视频播放器懒加载
- 列表滚动时暂停媒体播放
- 使用 BlurHash/ThumbHash 作为占位图

### 7.3 错误处理
- 网络加载失败显示友好错误
- 文件不存在时显示提示
- 播放失败时显示重试按钮

### 7.4 权限处理
- 保存图片需要存储权限
- 音频播放可能需要音频焦点
- 视频全屏需要屏幕方向权限

---

## 八、测试要点

1. **图片消息**
   - 大图片加载性能
   - 小尺寸图片显示正常
   - 加载失败处理
   - 全屏预览缩放
   - 保存到相册功能

2. **文件消息**
   - 各种文件类型图标正确
   - 文件名截断显示
   - 下载进度更新
   - 打开文件功能

3. **音频消息**
   - 播放/暂停切换
   - 进度条拖动
   - 多条音频只能播放一条
   - 波形显示（如有数据）

4. **视频消息**
   - 缩略图显示
   - 全屏播放控制
   - 返回时记住播放位置
   - 网络中断恢复

---

## 九、实施计划

| 阶段 | 内容 | 预计工时 | 优先级 |
|-----|------|---------|-------|
| 1 | 图片消息组件 + 预览页 | 2-3h | 高 |
| 2 | 文件消息组件 | 1-1.5h | 高 |
| 3 | 注册 Builders + 集成测试 | 0.5h | 高 |
| 4 | 音频消息组件 | 3-4h | 中 |
| 5 | 视频消息组件 | 4-5h | 中低 |

**总计：约 11-14 小时**

---

## 十、与上传模块的接口约定

上传模块需要提供给显示模块的数据：

1. **图片上传完成后**
   ```dart
   ImMessage(
     contentType: MessageContentType.image,
     fileUrl: 'https://server.com/uploads/xxx.jpg',
     fileName: 'photo.jpg',
     fileSize: 1234567,
     mimeType: 'image/jpeg',
     mediaWidth: 1920,     // 原图宽度
     mediaHeight: 1080,    // 原图高度
     thumbnailUrl: 'https://server.com/uploads/xxx_thumb.jpg', // 可选
   )
   ```

2. **视频上传完成后**
   ```dart
   ImMessage(
     contentType: MessageContentType.video,
     fileUrl: 'https://server.com/uploads/xxx.mp4',
     fileName: 'video.mp4',
     fileSize: 12345678,
     mimeType: 'video/mp4',
     mediaWidth: 1920,
     mediaHeight: 1080,
     mediaDuration: 30000,  // 毫秒
     thumbnailUrl: 'https://server.com/uploads/xxx_poster.jpg', // 首帧
   )
   ```

3. **音频上传完成后**
   ```dart
   ImMessage(
     contentType: MessageContentType.audio,
     fileUrl: 'https://server.com/uploads/xxx.mp3',
     fileName: 'audio.mp3',
     fileSize: 1234567,
     mimeType: 'audio/mpeg',
     mediaDuration: 180000,  // 毫秒
     audioWaveform: [0.1, 0.3, 0.8, ...], // 波形数据（可选）
   )
   ```

4. **文件上传完成后**
   ```dart
   ImMessage(
     contentType: MessageContentType.file,
     fileUrl: 'https://server.com/uploads/xxx.pdf',
     fileName: 'document.pdf',
     fileSize: 1234567,
     mimeType: 'application/pdf',
   )
   ```

---

*文档版本：1.0*
*创建日期：2025-01-15*
*作者：Claude Code*
