/// 文件缓存服务
///
/// Phase 16: 使用 StorageManager 统一目录管理
/// 缓存目录按 JID 隔离: im/{jidHash}/cache/files/
///
/// 职责：
/// - 管理文件下载缓存
/// - 提供缓存大小限制（LRU 清理）
/// - 自动清理过期文件
library;

import 'dart:convert' show utf8;
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dio/dio.dart';

import 'package:arise_edx/core/storage/storage_manager.dart';
import '../../../../core/logging/im_logger.dart';
import '../upload/upload_types.dart';

/// 文件缓存服务
///
/// 使用示例：
/// ```dart
/// final cache = FileCacheService(userBareJid: 'user@example.com');
///
/// // 下载文件到缓存
/// final localPath = await cache.downloadFile(
///   'https://example.com/file.pdf',
///   onProgress: (received, total) {
///     print('进度: ${(received / total * 100).toStringAsFixed(1)}%');
///   },
/// );
/// ```
class FileCacheService {
  /// 最大缓存大小（默认500MB）
  static const int kMaxCacheSize = 500 * 1024 * 1024;

  /// 文件过期时间（默认30天）
  static const Duration kCacheExpiration = Duration(days: 30);

  /// Dio 实例
  final Dio _dio;

  /// 当前用户 ID（用于目录隔离）
  /// v21: 从 bareJid 改为 userId，与 StorageManager 保持一致
  final int userId;

  /// StorageManager 实例
  final StorageManager _storageManager;

  /// 缓存目录
  Directory? _cacheDir;

  FileCacheService({
    required this.userId,
    Dio? dio,
    StorageManager? storageManager,
  })  : _dio = dio ?? Dio(),
        _storageManager = storageManager ?? StorageManager();

  /// 获取缓存目录
  Future<Directory> get cacheDirectory async {
    if (_cacheDir != null && _cacheDir!.existsSync()) {
      return _cacheDir!;
    }

    _cacheDir = await _storageManager.getImFileCacheDirectory(userId);
    imLog('缓存目录: ${_cacheDir!.path}', tag: 'FileCache');

    return _cacheDir!;
  }

  /// 获取文件的缓存路径
  Future<String> getCachedFilePath(String url, {String? fileName}) async {
    final dir = await cacheDirectory;
    final name = fileName ?? _extractFileName(url);
    return '${dir.path}/$name';
  }

  /// 检查文件是否已缓存
  Future<bool> isFileCached(String url, {String? fileName}) async {
    final path = await getCachedFilePath(url, fileName: fileName);
    return File(path).existsSync();
  }

  /// 获取缓存文件路径（如果存在）
  ///
  /// 返回 null 表示文件未缓存
  Future<String?> getCachedFile(String url, {String? fileName}) async {
    final path = await getCachedFilePath(url, fileName: fileName);
    final file = File(path);

    if (file.existsSync()) {
      await _updateFileAccessTime(file);
      return path;
    }
    return null;
  }

  /// 下载文件到缓存
  ///
  /// [url] 文件URL
  /// [fileName] 文件名（可选）
  /// [onProgress] 进度回调
  ///
  /// 返回本地文件路径
  Future<String> downloadFile(
    String url, {
    String? fileName,
    UploadProgressCallback? onProgress,
  }) async {
    final localPath = await getCachedFilePath(url, fileName: fileName);
    final file = File(localPath);

    // 如果文件已存在，直接返回
    if (file.existsSync()) {
      imLog('文件已缓存 $localPath', tag: 'FileCache');
      await _updateFileAccessTime(file);
      return localPath;
    }

    // 下载前检查缓存空间
    await _ensureCacheSpace();

    try {
      imLog('开始下载 $url', tag: 'FileCache');

      await _dio.download(
        url,
        localPath,
        onReceiveProgress: onProgress,
      );

      imLogSuccess('下载完成 $localPath', tag: 'FileCache');
      await _updateFileAccessTime(File(localPath));
      return localPath;
    } catch (e) {
      imLogError('下载失败', tag: 'FileCache', error: e);
      // 清理不完整的下载
      if (file.existsSync()) {
        try {
          await file.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// 删除缓存文件
  Future<void> deleteCachedFile(String url, {String? fileName}) async {
    final path = await getCachedFilePath(url, fileName: fileName);
    final file = File(path);

    if (file.existsSync()) {
      await file.delete();
      imLog('删除缓存 $path', tag: 'FileCache');
    }
  }

  /// 清理所有缓存
  Future<void> clearCache() async {
    final dir = await cacheDirectory;
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
      await dir.create(recursive: true);
      imLog('已清理所有缓存', tag: 'FileCache');
    }
  }

  /// 获取当前缓存大小
  Future<int> getCacheSize() async {
    final dir = await cacheDirectory;
    if (!dir.existsSync()) return 0;

    int totalSize = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        totalSize += await entity.length();
      }
    }
    return totalSize;
  }

  /// 清理过期文件
  Future<int> cleanExpiredFiles() async {
    final dir = await cacheDirectory;
    if (!dir.existsSync()) return 0;

    int cleanedCount = 0;
    final now = DateTime.now();

    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        final stat = await entity.stat();
        final age = now.difference(stat.accessed);

        if (age > kCacheExpiration) {
          try {
            await entity.delete();
            cleanedCount++;
          } catch (_) {}
        }
      }
    }

    if (cleanedCount > 0) {
      imLog('清理 $cleanedCount 个过期文件', tag: 'FileCache');
    }
    return cleanedCount;
  }

  /// 确保缓存空间足够（LRU 清理）
  Future<void> _ensureCacheSpace() async {
    final currentSize = await getCacheSize();
    if (currentSize < kMaxCacheSize) return;

    imLogWarn('缓存空间不足，开始清理...', tag: 'FileCache');

    final dir = await cacheDirectory;
    final files = <_CachedFileInfo>[];

    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        final stat = await entity.stat();
        files.add(_CachedFileInfo(
          file: entity,
          size: stat.size,
          accessTime: stat.accessed,
        ));
      }
    }

    // 按访问时间排序（最旧的在前）
    files.sort((a, b) => a.accessTime.compareTo(b.accessTime));

    // 删除最旧的文件，直到缓存大小低于80%阈值
    final targetSize = (kMaxCacheSize * 0.8).toInt();
    int removedSize = 0;
    int removedCount = 0;

    for (final fileInfo in files) {
      if (currentSize - removedSize <= targetSize) break;

      try {
        await fileInfo.file.delete();
        removedSize += fileInfo.size;
        removedCount++;
      } catch (_) {}
    }

    imLogSuccess('清理完成，删除 $removedCount 个文件', tag: 'FileCache');
  }

  /// 更新文件访问时间
  Future<void> _updateFileAccessTime(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } catch (_) {}
  }

  /// 从URL提取文件名
  String _extractFileName(String url) {
    try {
      final uri = Uri.parse(url);
      final pathSegments = uri.pathSegments;
      if (pathSegments.isNotEmpty) {
        return pathSegments.last;
      }
    } catch (_) {}

    // 使用 SHA256 哈希作为文件名
    final bytes = utf8.encode(url);
    final digest = sha256.convert(bytes);
    return 'file_${digest.toString().substring(0, 16)}';
  }
}

/// 缓存文件信息（用于 LRU 排序）
class _CachedFileInfo {
  final File file;
  final int size;
  final DateTime accessTime;

  _CachedFileInfo({
    required this.file,
    required this.size,
    required this.accessTime,
  });
}
