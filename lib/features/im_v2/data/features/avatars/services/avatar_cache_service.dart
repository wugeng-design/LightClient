/// 头像缓存服务
///
/// 统一管理 IM 模块的头像缓存，每个会话一个文件夹，按尺寸存储
///
/// 目录结构：
/// ```
/// {appDocDir}/im_avatars/
/// ├── user123_at_server/       # 每个会话一个文件夹
/// │   ├── 32.png               # 小尺寸
/// │   ├── 40.png               # 中尺寸
/// │   └── 60.png               # 大尺寸
/// └── room456_at_conference/
///     └── 40.png
/// ```
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// 头像缓存服务
class AvatarCacheService {
  AvatarCacheService._();

  static final AvatarCacheService instance = AvatarCacheService._();

  /// 缓存根目录名
  static const String _cacheDir = 'im_avatars';

  /// 正在下载的任务（避免重复下载）
  final Map<String, Future<String?>> _downloadingTasks = {};

  /// 获取缓存的头像路径
  ///
  /// [bareJid] 用户/群组 bareJid
  /// [size] 目标尺寸（像素）
  ///
  /// 返回本地文件路径，不存在返回 null
  Future<String?> getCachedPath(String bareJid, int size) async {
    final path = await _getFilePath(bareJid, size);
    final file = File(path);
    if (await file.exists()) {
      return path;
    }
    return null;
  }

  /// 下载并缓存头像
  ///
  /// [bareJid] 用户/群组 bareJid
  /// [url] 头像 URL
  /// [size] 目标尺寸（像素）
  ///
  /// 返回本地文件路径，失败返回 null
  Future<String?> downloadAndCache(String bareJid, String url, int size) async {
    // 生成唯一任务键
    final taskKey = '${bareJid}_$size';

    // 如果正在下载，返回现有任务
    if (_downloadingTasks.containsKey(taskKey)) {
      return _downloadingTasks[taskKey];
    }

    // 创建下载任务
    final task = _doDownload(bareJid, url, size);
    _downloadingTasks[taskKey] = task;

    try {
      final result = await task;
      return result;
    } finally {
      _downloadingTasks.remove(taskKey);
    }
  }

  /// 执行下载
  Future<String?> _doDownload(String bareJid, String url, int size) async {
    try {
      // 1. 下载图片
      final response = await http.get(Uri.parse(url)).timeout(
            const Duration(seconds: 10),
          );

      if (response.statusCode != 200) {
        debugPrint('AvatarCacheService: Download failed, status: ${response.statusCode}');
        return null;
      }

      // 2. 确保目录存在
      final filePath = await _getFilePath(bareJid, size);
      final file = File(filePath);
      await file.parent.create(recursive: true);

      // 3. 保存文件
      await file.writeAsBytes(response.bodyBytes);

      debugPrint('AvatarCacheService: Cached avatar at $filePath');
      return filePath;
    } catch (e) {
      debugPrint('AvatarCacheService: Download error: $e');
      return null;
    }
  }

  /// 清除指定会话的所有头像缓存
  ///
  /// [bareJid] 用户/群组 bareJid
  Future<void> clearCache(String bareJid) async {
    try {
      final dir = await _getConversationDir(bareJid);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        debugPrint('AvatarCacheService: Cleared cache for $bareJid');
      }
    } catch (e) {
      debugPrint('AvatarCacheService: Clear cache error: $e');
    }
  }

  /// 清除所有头像缓存
  Future<void> clearAllCache() async {
    try {
      final rootDir = await _ensureRootDir();
      if (await rootDir.exists()) {
        await rootDir.delete(recursive: true);
        await rootDir.create();
        debugPrint('AvatarCacheService: Cleared all cache');
      }
    } catch (e) {
      debugPrint('AvatarCacheService: Clear all cache error: $e');
    }
  }

  /// 获取缓存目录路径（用于调试/清理）
  Future<String> getCacheDirectory() async {
    final rootDir = await _ensureRootDir();
    return rootDir.path;
  }

  /// 获取缓存统计信息
  Future<CacheStats> getCacheStats() async {
    final rootDir = await _ensureRootDir();
    int totalFiles = 0;
    int totalSize = 0;

    if (await rootDir.exists()) {
      await for (final entity in rootDir.list(recursive: true)) {
        if (entity is File) {
          totalFiles++;
          totalSize += await entity.length();
        }
      }
    }

    return CacheStats(
      totalFiles: totalFiles,
      totalSizeBytes: totalSize,
      directory: rootDir.path,
    );
  }

  /// 获取文件路径
  Future<String> _getFilePath(String bareJid, int size) async {
    final dir = await _getConversationDir(bareJid);
    return '${dir.path}/$size.png';
  }

  /// 获取会话缓存目录
  Future<Directory> _getConversationDir(String bareJid) async {
    final rootDir = await _ensureRootDir();
    final safeName = _sanitizeFileName(bareJid);
    return Directory('${rootDir.path}/$safeName');
  }

  /// 确保根目录存在
  Future<Directory> _ensureRootDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final rootDir = Directory('${appDir.path}/$_cacheDir');
    if (!await rootDir.exists()) {
      await rootDir.create(recursive: true);
    }
    return rootDir;
  }

  /// 将 bareJid 转换为安全的文件夹名
  String _sanitizeFileName(String bareJid) {
    return bareJid
        .replaceAll('@', '_at_')
        .replaceAll('/', '_')
        .replaceAll(':', '_')
        .replaceAll('.', '_');
  }
}

/// 缓存统计信息
class CacheStats {
  const CacheStats({
    required this.totalFiles,
    required this.totalSizeBytes,
    required this.directory,
  });

  final int totalFiles;
  final int totalSizeBytes;
  final String directory;

  /// 格式化的大小字符串
  String get formattedSize {
    if (totalSizeBytes < 1024) {
      return '$totalSizeBytes B';
    } else if (totalSizeBytes < 1024 * 1024) {
      return '${(totalSizeBytes / 1024).toStringAsFixed(1)} KB';
    } else {
      return '${(totalSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
  }

  @override
  String toString() {
    return 'CacheStats(files: $totalFiles, size: $formattedSize, dir: $directory)';
  }
}
