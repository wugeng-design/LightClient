# 文件缓存服务设计

> 创建时间: 2025-11-16
> 状态: 已实现
> 版本: 1.0.0

## 1. 功能概述

### 背景
IM 应用中频繁下载和显示媒体文件（图片、视频、文档），需要智能缓存管理避免重复下载，同时控制存储空间。

### 目标
- 自动缓存下载的文件
- 控制缓存大小（默认 500MB）
- 自动清理过期文件（30天）
- LRU（最近最少使用）清理策略
- 支持依赖注入和测试

### 核心特性
- 下载进度回调
- 缓存命中检查
- 自动清理机制
- 缓存统计信息
- SHA256 稳定哈希命名

## 2. 技术方案

### 类设计

```dart
/// Provider（依赖注入）
final fileCacheServiceProvider = Provider<FileCacheService>((ref) {
  return FileCacheService.instance();
});

class FileCacheService {
  // 配置常量
  static const int kMaxCacheSize = 500 * 1024 * 1024;  // 500MB
  static const Duration kCacheExpiration = Duration(days: 30);

  // 核心方法
  Future<String?> getCachedFilePath(String url);
  Future<String> downloadFile(String url, {onProgress});
  Future<void> cleanExpiredFiles();
  Future<void> enforceCacheLimit();
  Future<CacheStatistics> getCacheStatistics();
  Future<void> clearAllCache();
}
```

### 缓存目录结构

```
Documents/
└── im_file_cache/
    ├── photo_20251116_123456.jpg
    ├── video_abc123.mp4
    ├── file_a1b2c3d4e5f6.pdf
    └── ...
```

## 3. 核心功能实现

### 3.1 文件下载与缓存

```dart
Future<String> downloadFile(
  String url, {
  void Function(int received, int total)? onProgress,
}) async {
  // 1. 检查缓存
  final cachedPath = await getCachedFilePath(url);
  if (cachedPath != null) {
    await _updateFileAccessTime(File(cachedPath));
    return cachedPath;  // 缓存命中
  }

  // 2. 下载到临时文件
  final cacheDir = await cacheDirectory;
  final fileName = _extractFileName(url);
  final localPath = '${cacheDir.path}/$fileName';

  await _dio.download(
    url,
    localPath,
    onReceiveProgress: onProgress,
  );

  // 3. 验证下载完整性
  final file = File(localPath);
  if (!file.existsSync() || file.lengthSync() == 0) {
    throw Exception('下载失败：文件为空');
  }

  // 4. 检查缓存限制
  await enforceCacheLimit();

  return localPath;
}
```

### 3.2 LRU 清理策略

```dart
Future<void> enforceCacheLimit() async {
  final stats = await getCacheStatistics();
  if (stats.totalSize <= kMaxCacheSize) return;

  // 按访问时间排序（最旧的在前）
  final files = await _getCachedFilesInfo();
  files.sort((a, b) => a.accessTime.compareTo(b.accessTime));

  // 删除最旧的文件，直到低于 80% 阈值
  final targetSize = (kMaxCacheSize * 0.8).toInt();
  int currentSize = stats.totalSize;

  for (final fileInfo in files) {
    if (currentSize <= targetSize) break;
    await fileInfo.file.delete();
    currentSize -= fileInfo.size;
  }
}
```

### 3.3 稳定文件命名（SHA256）

```dart
String _extractFileName(String url) {
  try {
    final uri = Uri.parse(url);
    if (uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.last;
    }
  } catch (_) {}

  // 使用 SHA256 生成稳定的文件名
  final bytes = utf8.encode(url);
  final digest = sha256.convert(bytes);
  return 'file_${digest.toString().substring(0, 16)}';
}
```

### 3.4 缓存统计

```dart
class CacheStatistics {
  final int fileCount;
  final int totalSize;
  final DateTime? oldestFile;
  final DateTime? newestFile;
}

Future<CacheStatistics> getCacheStatistics() async {
  final cacheDir = await cacheDirectory;
  int totalSize = 0;
  int fileCount = 0;
  DateTime? oldest, newest;

  await for (final entity in cacheDir.list()) {
    if (entity is File) {
      final stat = await entity.stat();
      totalSize += stat.size;
      fileCount++;
      // 更新时间范围...
    }
  }

  return CacheStatistics(
    fileCount: fileCount,
    totalSize: totalSize,
    oldestFile: oldest,
    newestFile: newest,
  );
}
```

## 4. 依赖注入

### Provider 使用

```dart
// 生产环境
final cacheService = ref.read(fileCacheServiceProvider);

// 测试环境
final mockDio = MockDio();
final testService = FileCacheService.testable(mockDio);
```

### 向后兼容

```dart
// 旧代码（单例模式，已标记为 deprecated）
final service = FileCacheService();

// 新代码（推荐使用 Provider）
final service = ref.read(fileCacheServiceProvider);
```

## 5. UI 组件

### 缓存管理卡片

```dart
class CacheManagementCard extends ConsumerWidget {
  // 显示：
  // - 缓存文件数量
  // - 总缓存大小
  // - 最旧/最新文件时间
  // - 清除缓存按钮
  // - 刷新统计按钮
}
```

### 使用示例

```dart
CacheManagementCard(
  onClearCache: () async {
    await ref.read(fileCacheServiceProvider).clearAllCache();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('缓存已清除')),
    );
  },
)
```

## 6. 错误处理

### 下载失败

```dart
try {
  final path = await cacheService.downloadFile(url);
} catch (e) {
  if (e is DioException) {
    if (e.type == DioExceptionType.connectionTimeout) {
      // 网络超时
    } else if (e.response?.statusCode == 404) {
      // 文件不存在
    }
  }
  // 清理不完整的下载
  await _cleanupFailedDownload(localPath);
}
```

### 存储空间不足

```dart
try {
  await enforceCacheLimit();
} on FileSystemException catch (e) {
  if (e.osError?.errorCode == 28) {
    // ENOSPC: No space left on device
    await _emergencyCleanup();
  }
}
```

## 7. 性能考虑

### 异步操作
- 所有 I/O 操作都是异步的
- 不阻塞主线程
- 支持取消下载

### 内存管理
- 流式下载（不加载整个文件到内存）
- 延迟统计计算
- 及时释放文件句柄

### 并发控制
- 避免同时下载相同文件
- 使用锁机制防止并发清理冲突

## 8. 安全考虑

### 文件验证
- 下载完成后验证文件大小
- 检查文件类型（可选）
- 防止恶意文件覆盖

### 隐私保护
- 缓存目录在应用沙盒内
- 清除缓存时彻底删除
- 不泄露文件元数据

## 9. 使用示例

### 下载并显示图片

```dart
final cacheService = ref.read(fileCacheServiceProvider);
final localPath = await cacheService.downloadFile(
  imageUrl,
  onProgress: (received, total) {
    setState(() {
      progress = received / total;
    });
  },
);
return Image.file(File(localPath));
```

### 检查缓存状态

```dart
final cachedPath = await cacheService.getCachedFilePath(url);
if (cachedPath != null) {
  // 使用缓存
} else {
  // 需要下载
}
```

### 清理缓存

```dart
// 清理过期文件
await cacheService.cleanExpiredFiles();

// 强制清理到限制以下
await cacheService.enforceCacheLimit();

// 完全清除缓存
await cacheService.clearAllCache();
```

## 10. 测试

### 单元测试

```dart
test('should return cached file path', () async {
  final mockDio = MockDio();
  final service = FileCacheService.testable(mockDio);

  // 模拟下载
  when(mockDio.download(any, any))
      .thenAnswer((_) async => Response(...));

  final path = await service.downloadFile('http://example.com/file.jpg');
  expect(path, contains('file.jpg'));
});
```

### 清理测试重置

```dart
tearDown(() {
  FileCacheService.resetInstance();
});
```

## 11. 配置选项

| 参数 | 默认值 | 说明 |
|------|--------|------|
| kMaxCacheSize | 500MB | 最大缓存大小 |
| kCacheExpiration | 30天 | 文件过期时间 |
| 清理阈值 | 80% | 清理后保留的缓存比例 |

## 12. 未来改进

- [ ] 支持缓存优先级（重要文件不删除）
- [ ] 添加缓存预热功能
- [ ] 支持加密缓存
- [ ] 实现缓存压缩
- [ ] 添加缓存迁移功能
- [ ] 支持网络类型感知（WiFi/移动数据）
