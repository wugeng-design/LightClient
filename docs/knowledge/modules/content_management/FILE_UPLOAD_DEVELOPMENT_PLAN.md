# 文件上传功能开发计划

**创建日期：** 2025-11-15
**完成日期：** 2025-11-15
**状态：** ✅ P0-P3 已完成，P4 待规划
**预计工时：** 15-24天
**实际工时：** P0-P3 完成

> 📋 **实现详情请查看：** [FILE_UPLOAD_IMPLEMENTATION_SUMMARY.md](./FILE_UPLOAD_IMPLEMENTATION_SUMMARY.md)

---

## 一、现有实现状态

| 功能模块 | 状态 | 完成度 | 详情 |
|---------|------|--------|------|
| **数据结构** | ✅ | 100% | ImMessage实体、数据库表、Drift映射器已完整支持媒体字段 |
| **XEP-0363协议** | ⚠️ | 80% | Native完整，Web只有requestUploadSlot |
| **文件选择器** | ✅ | 100% | FilePicker集成，支持多种格式 |
| **拍照/相册** | ⚠️ | 10% | image_picker已安装但未集成到UI |
| **图片缩略图** | ❌ | 0% | thumbnailUrl字段存在，但无生成逻辑 |
| **视频缩略图** | ❌ | 0% | 无相关依赖或代码 |
| **上传进度显示** | ⚠️ | 30% | 回调存在，但UI未显示 |
| **文件大小限制** | ✅ | 100% | 10MB限制，有完整校验 |
| **文件类型白名单** | ✅ | 100% | 扩展名+MIME类型双重验证 |
| **文件消息渲染** | ⚠️ | 50% | 有RichText，但无专门的FileMessageBubble |

---

## 二、关键文件清单

| 文件路径 | 行号范围 | 功能 | 状态 |
|---------|---------|------|------|
| `domain/entities/im_message.dart` | 45-268 | 消息实体（含文件字段） | ✅ |
| `data/datasources/helpers/file_message_parser.dart` | 1-206 | 文件类型检测 | ✅ |
| `data/datasources/xmpp_datasource_native.dart` | 2062-2264 | Native上传实现 | ✅ |
| `data/datasources/xmpp_datasource_web.dart` | 2627-2744 | Web上传实现 | ⚠️ 部分 |
| `data/repositories/im_repository_impl.dart` | 841-881 | Repository层集成 | ✅ |
| `presentation/providers/im_provider.dart` | 451-562 | sendFileMessage状态管理 | ✅ |
| `presentation/widgets/message/message_input_widget.dart` | 458-568 | 文件选择UI | ✅ |

---

## 三、现有常量配置

```dart
// im_provider.dart 第34-57行
const kMaxMessageLength = 5000;              // 最大消息长度（字符）
const kMinSendInterval = 500;                // 最小发送间隔（毫秒）
const kMaxFileSize = 10 * 1024 * 1024;       // 最大文件大小（10MB）

const kAllowedFileExtensions = [
  // 图片
  'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg',
  // 文档
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'md',
  // 压缩包
  'zip', 'rar', '7z', 'tar', 'gz',
  // 音频
  'mp3', 'm4a', 'wav',
  // 视频
  'mp4', 'mov', 'avi', 'mkv',
];
```

---

## 四、架构设计

```
用户交互层
├── ImagePickerButton (拍照/相册) [待实现]
├── FilePickerButton (文件选择) [已有]
├── UploadProgressIndicator [待实现]
└── FileMessageBubble (显示) [待实现]
    ├── ImageThumbnail
    ├── VideoThumbnail
    ├── AudioWaveform
    └── DocumentPreview

业务逻辑层
├── FileUploadService [待实现]
│   ├── pickImage()
│   ├── pickVideo()
│   ├── compressImage()
│   ├── generateThumbnail()
│   └── uploadWithProgress()
└── ImProvider.sendFileMessage() [已有]

数据层
├── XmppDataSource.requestUploadSlot() [已有]
├── XmppDataSource.uploadFileToHttp() [Native有/Web无]
└── ImMessage (文件字段) [已有]
```

---

## 五、开发迭代计划

### 🚀 第一迭代：核心完善（P0，3-5天）

**目标：** 确保基本文件上传可用，修复关键缺失

#### 1. Web端文件上传实现
- **文件：** `xmpp_datasource_web.dart:2733-2744`
- **工作量：** ~100行代码
- **说明：** 使用JavaScript Fetch API实现HTTP PUT上传

```dart
@override
Future<void> uploadFileToHttp({
  required String putUrl,
  required String filePath,  // Web端为Blob URL
  required String contentType,
  void Function(int sent, int total)? onProgress,
}) async {
  // 1. 从filePath获取Blob数据
  // 2. 使用fetch API上传
  // 3. 监听progress事件更新回调
}
```

#### 2. 上传进度UI显示
- **文件：** `message_bubble.dart` 或新建 `upload_progress_widget.dart`
- **工作量：** ~150行代码
- **说明：** 在发送中的消息气泡显示环形进度条

```dart
class UploadProgressIndicator extends StatelessWidget {
  final double progress;  // 0.0 - 1.0
  final String fileName;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        CircularProgressIndicator(value: progress),
        Text('${(progress * 100).toInt()}%'),
      ],
    );
  }
}
```

#### 3. 拍照/相册集成
- **文件：** `message_input_widget.dart` + 新建 `image_picker_service.dart`
- **工作量：** ~100行代码
- **依赖：** image_picker（已安装）

```dart
class ImagePickerService {
  final ImagePicker _picker = ImagePicker();

  Future<File?> pickFromCamera({int maxWidth = 1920, int quality = 85}) async {
    final XFile? photo = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: maxWidth.toDouble(),
      imageQuality: quality,
    );
    return photo != null ? File(photo.path) : null;
  }

  Future<File?> pickFromGallery() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    return image != null ? File(image.path) : null;
  }

  Future<File?> pickVideo({ImageSource source = ImageSource.gallery}) async {
    final XFile? video = await _picker.pickVideo(source: source);
    return video != null ? File(video.path) : null;
  }
}
```

---

### 📸 第二迭代：媒体上传优化（P1，5-8天）

**目标：** 优化媒体文件上传流程

#### 4. 图片压缩（上传前）
- **新增依赖：** `flutter_image_compress: ^2.1.0`
- **工作量：** ~150行代码

```dart
class ImageProcessor {
  /// 上传前压缩图片（减少上传大小）
  static Future<File> compressForUpload(File file, {int quality = 70, int maxWidth = 1920}) async {
    final result = await FlutterImageCompress.compressAndGetFile(
      file.path,
      '${file.path}_compressed.jpg',
      quality: quality,
      minWidth: maxWidth,
      minHeight: maxWidth,
    );
    return result ?? file;
  }

  /// 获取图片尺寸（用于消息元数据）
  static Future<Size> getImageSize(File file) async {
    final bytes = await file.readAsBytes();
    final image = await decodeImageFromList(bytes);
    return Size(image.width.toDouble(), image.height.toDouble());
  }

  /// 生成缩略图并上传（可选，用于消息预览）
  static Future<Uint8List> generateThumbnail(File file, {int size = 200}) async {
    return await FlutterImageCompress.compressWithFile(
      file.path,
      minWidth: size,
      minHeight: size,
      quality: 80,
    ) ?? Uint8List(0);
  }
}
```

#### 5. 视频压缩和元数据（上传前）
- **新增依赖：** `video_thumbnail: ^0.5.3`, `video_compress: ^3.1.2`
- **工作量：** ~150行代码

```dart
class VideoProcessor {
  /// 上传前压缩视频
  static Future<MediaInfo?> compressForUpload(String videoPath) async {
    return await VideoCompress.compressVideo(
      videoPath,
      quality: VideoQuality.MediumQuality,
      deleteOrigin: false,
    );
  }

  /// 获取视频元数据（时长、分辨率）
  static Future<MediaInfo?> getVideoInfo(String videoPath) async {
    return await VideoCompress.getMediaInfo(videoPath);
  }

  /// 生成视频缩略图（用于消息预览）
  static Future<Uint8List?> generateThumbnail(String videoPath) async {
    return await VideoThumbnail.thumbnailData(
      video: videoPath,
      imageFormat: ImageFormat.JPEG,
      maxWidth: 512,
      quality: 75,
    );
  }
}
```

#### 6. 上传重试机制
- **工作量：** ~100行代码

```dart
class RetryUploader {
  static const int _maxRetries = 3;
  static const List<Duration> _backoffDelays = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 10),
  ];

  static Future<T> withRetry<T>({
    required Future<T> Function() operation,
    required String operationName,
  }) async {
    int attempt = 0;
    Exception? lastException;

    while (attempt < _maxRetries) {
      try {
        return await operation();
      } on Exception catch (e) {
        lastException = e;
        attempt++;

        if (attempt < _maxRetries) {
          final delay = _backoffDelays[attempt - 1];
          Logger.warning('⚠️ $operationName 失败，第${attempt}次重试，等待${delay.inSeconds}秒');
          await Future.delayed(delay);
        }
      }
    }

    Logger.error('❌ $operationName 重试${_maxRetries}次后失败');
    throw lastException ?? Exception('上传失败');
  }
}
```

---

### 🔒 第三迭代：上传安全与大文件（P2，4-6天）

**目标：** 增强上传安全性和大文件处理

#### 7. 文件内容验证（Magic Bytes）
- **工作量：** ~150行代码
- **目的：** 防止文件类型伪造攻击

```dart
class FileValidator {
  static const _magicBytes = {
    'image/jpeg': [0xFF, 0xD8, 0xFF],
    'image/png': [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
    'image/gif': [0x47, 0x49, 0x46, 0x38],
    'image/webp': [0x52, 0x49, 0x46, 0x46],
    'application/pdf': [0x25, 0x50, 0x44, 0x46],
    'application/zip': [0x50, 0x4B, 0x03, 0x04],
    'video/mp4': [0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70],
  };

  /// 验证文件内容是否与声明的MIME类型匹配
  static Future<bool> validateFileContent(File file, String expectedMime) async {
    final expected = _magicBytes[expectedMime];
    if (expected == null) return true; // 未知类型跳过验证

    try {
      final stream = file.openRead(0, expected.length);
      final bytes = await stream.first;

      for (int i = 0; i < expected.length; i++) {
        if (bytes[i] != expected[i]) return false;
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  /// 检测文件真实MIME类型
  static Future<String?> detectMimeType(File file) async {
    final bytes = await file.openRead(0, 16).first;

    for (final entry in _magicBytes.entries) {
      if (_matchesSignature(bytes, entry.value)) {
        return entry.key;
      }
    }
    return null;
  }

  static bool _matchesSignature(List<int> bytes, List<int> signature) {
    if (bytes.length < signature.length) return false;
    for (int i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) return false;
    }
    return true;
  }
}
```

#### 8. 分块上传支持
- **工作量：** ~300行代码
- **适用场景：** 大文件（>10MB）上传，断点续传

```dart
class ChunkedUploader {
  static const int _chunkSize = 5 * 1024 * 1024; // 5MB per chunk

  static Future<void> uploadInChunks({
    required File file,
    required String uploadUrl,
    void Function(int sent, int total)? onProgress,
  }) async {
    final fileSize = await file.length();
    final totalChunks = (fileSize / _chunkSize).ceil();
    int uploadedBytes = 0;

    for (int i = 0; i < totalChunks; i++) {
      final start = i * _chunkSize;
      final end = min(start + _chunkSize, fileSize);

      final chunkBytes = await file.openRead(start, end).toList();
      final flatBytes = chunkBytes.expand((x) => x).toList();

      await _uploadChunk(
        uploadUrl: uploadUrl,
        chunkData: Uint8List.fromList(flatBytes),
        chunkIndex: i,
        totalChunks: totalChunks,
        startByte: start,
        endByte: end,
        totalSize: fileSize,
      );

      uploadedBytes += (end - start);
      onProgress?.call(uploadedBytes, fileSize);
    }
  }

  static Future<void> _uploadChunk({
    required String uploadUrl,
    required Uint8List chunkData,
    required int chunkIndex,
    required int totalChunks,
    required int startByte,
    required int endByte,
    required int totalSize,
  }) async {
    final request = http.MultipartRequest('PUT', Uri.parse(uploadUrl))
      ..headers['Content-Range'] = 'bytes $startByte-${endByte - 1}/$totalSize'
      ..files.add(http.MultipartFile.fromBytes('chunk', chunkData));

    final response = await request.send();
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('分块上传失败: ${response.statusCode}');
    }
  }
}
```

#### 9. 并发上传控制
- **工作量：** ~100行代码
- **目的：** 最多3个并发上传，队列管理

```dart
class UploadQueueManager {
  static const int _maxConcurrent = 3;
  final _queue = <Future<void> Function()>[];
  int _activeCount = 0;

  Future<void> enqueue(Future<void> Function() uploadTask) async {
    final completer = Completer<void>();

    _queue.add(() async {
      try {
        await uploadTask();
        completer.complete();
      } catch (e) {
        completer.completeError(e);
      } finally {
        _activeCount--;
        _processQueue();
      }
    });

    _processQueue();
    return completer.future;
  }

  void _processQueue() {
    while (_activeCount < _maxConcurrent && _queue.isNotEmpty) {
      final task = _queue.removeAt(0);
      _activeCount++;
      task();
    }
  }
}
```

---

### ✨ 第四迭代：上传体验增强（P3，3-5天）

**目标：** 提升上传体验和扩展能力

#### 10. 音频波形生成（上传时）
- **新增依赖：** `audio_waveforms`
- **工作量：** ~150行代码
- **目的：** 上传音频时生成波形数据，存入消息元数据

#### 11. EXIF数据处理
- **工作量：** ~100行代码
- **目的：** 上传前剥离敏感EXIF数据（GPS位置等）

#### 12. 上传取消功能
- **工作量：** ~150行代码
- **目的：** 用户可以取消正在进行的上传

---

### 📥 第五迭代：接收方功能（P4，5-8天）

**目标：** 文件接收和显示（后续实现）

#### 13. 文件消息气泡组件
- **工作量：** ~400行代码
- 图片预览气泡
- 视频预览气泡（缩略图+播放按钮+时长）
- 文档气泡（图标+文件名+大小）

#### 14. 文件下载管理
- **工作量：** ~200行代码
- 下载进度显示
- 本地缓存管理
- 已下载文件查看

#### 15. 媒体预览器
- **工作量：** ~300行代码
- 图片全屏预览
- 视频播放器
- 音频播放器

---

## 六、新增依赖清单

```yaml
# pubspec.yaml 新增依赖
dependencies:
  # 图片处理
  flutter_image_compress: ^2.1.0     # 图片压缩
  cached_network_image: ^3.3.1       # 网络图片缓存

  # 视频处理
  video_thumbnail: ^0.5.3            # 视频缩略图
  video_compress: ^3.1.2             # 视频压缩
  video_player: ^2.8.2               # 视频播放

  # 音频处理（P3阶段）
  just_audio: ^0.9.36                # 音频播放
  audio_waveforms: ^1.0.5            # 音频波形

  # 网络请求
  http: ^1.1.0                       # HTTP请求（分块上传）

  # 已有依赖
  # image_picker: ^1.1.2             # 图片选择器
  # file_picker: ^6.1.1              # 文件选择器
  # path_provider: ^2.1.1            # 文件路径
```

---

## 七、工作量评估

| 迭代 | 优先级 | 任务数 | 代码量 | 工时 |
|------|--------|--------|--------|------|
| 第一迭代：核心完善 | P0 | 3项 | ~350行 | 3-5天 |
| 第二迭代：媒体处理 | P1 | 3项 | ~750行 | 5-8天 |
| 第三迭代：安全性能 | P2 | 3项 | ~550行 | 4-6天 |
| 第四迭代：体验优化 | P3 | 3项 | ~500行 | 3-5天 |
| **总计** | - | **12项** | **~2150行** | **15-24天** |

---

## 八、风险与注意事项

### 技术风险
1. **Web端文件上传** - JavaScript interop可能有兼容性问题
2. **视频处理** - 大视频文件可能导致内存问题
3. **跨平台差异** - iOS/Android权限处理不同

### 安全风险
1. **文件类型伪造** - 必须实现magic bytes验证
2. **恶意文件上传** - 服务端需要额外验证
3. **隐私数据** - EXIF数据可能包含位置信息

### 性能风险
1. **大文件内存** - 超过100MB可能OOM
2. **缩略图生成** - 大量图片可能阻塞UI
3. **并发上传** - 网络带宽限制

### 缓解措施
- 所有媒体处理放在Isolate中执行
- 实现文件大小分级处理策略
- 添加完善的错误处理和用户提示

---

## 九、测试计划

### 单元测试
- FileValidator.validateFileContent()
- ImageProcessor.compressImage()
- RetryUploader.withRetry()

### 集成测试
- 完整文件上传流程（Native + Web）
- 媒体处理管道
- XEP-0363协议合规性

### E2E测试
- 拍照发送图片
- 从相册选择视频
- 文件选择并上传
- 上传失败重试
- 进度显示准确性

---

## 十、后续优化方向

1. **EXIF数据处理** - 剥离或选择性保留
2. **压缩文件预览** - 支持zip/rar内容预览
3. **OCR文字识别** - 图片中的文字提取
4. **AI图片分类** - 自动标签
5. **云存储集成** - 支持多种云存储后端

---

## 十一、参考资源

- [XEP-0363: HTTP File Upload](https://xmpp.org/extensions/xep-0363.html)
- [Flutter Image Picker](https://pub.dev/packages/image_picker)
- [Flutter Image Compress](https://pub.dev/packages/flutter_image_compress)
- [Video Thumbnail](https://pub.dev/packages/video_thumbnail)
- [Flutter File Picker](https://pub.dev/packages/file_picker)

---

**文档维护者：** AI Assistant
**最后更新：** 2025-11-15
