/// 存储管理器
///
/// 统一管理应用的目录结构、文件缓存和清理操作
///
/// v21 重构: IM 数据移入用户目录，使用 userId 隔离
/// 一个用户对应一个 IM 账号，不再需要单独的 im/{jidHash} 目录
///
/// 目录结构:
/// ```
/// Documents/
/// ├── users/{userId}/           # 用户数据（按 userId 聚合）
/// │   ├── db/shared.db         # 业务数据库
/// │   ├── cache/               # 业务缓存
/// │   ├── uploads/             # 业务上传
/// │   ├── logs/                # 业务日志
/// │   │
/// │   └── im/                  # IM 数据（内部隔离）
/// │       ├── db/im.db        # IM 数据库
/// │       ├── cache/
/// │       │   ├── images/     # 聊天图片
/// │       │   └── files/      # 聊天文件
/// │       ├── uploads/        # 待发送文件
/// │       └── logs/           # IM 日志
/// │
/// └── hive/                    # Hive 存储
/// ```
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// 存储管理器
class StorageManager {
  /// 缓存的根目录
  Directory? _rootDir;

  /// 获取根目录
  Future<Directory> get rootDirectory async {
    if (_rootDir != null && _rootDir!.existsSync()) {
      return _rootDir!;
    }
    _rootDir = await getApplicationDocumentsDirectory();
    return _rootDir!;
  }

  // ===========================================================================
  // 用户目录管理
  // ===========================================================================

  /// 获取用户根目录
  Future<Directory> getUserDirectory(int userId) async {
    final root = await rootDirectory;
    return Directory('${root.path}/users/$userId');
  }

  /// 获取用户数据库目录
  Future<Directory> getUserDbDirectory(int userId) async {
    final userDir = await getUserDirectory(userId);
    final dbDir = Directory('${userDir.path}/db');
    if (!dbDir.existsSync()) {
      await dbDir.create(recursive: true);
    }
    return dbDir;
  }

  /// 获取用户数据库路径
  Future<String> getUserDbPath(int userId) async {
    final dbDir = await getUserDbDirectory(userId);
    return '${dbDir.path}/shared.db';
  }

  /// 获取用户缓存目录
  Future<Directory> getUserCacheDirectory(int userId) async {
    final userDir = await getUserDirectory(userId);
    final cacheDir = Directory('${userDir.path}/cache');
    if (!cacheDir.existsSync()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  /// 获取用户图片缓存目录
  Future<Directory> getUserImageCacheDirectory(int userId) async {
    final cacheDir = await getUserCacheDirectory(userId);
    final imageDir = Directory('${cacheDir.path}/images');
    if (!imageDir.existsSync()) {
      await imageDir.create(recursive: true);
    }
    return imageDir;
  }

  /// 获取用户文件缓存目录
  Future<Directory> getUserFileCacheDirectory(int userId) async {
    final cacheDir = await getUserCacheDirectory(userId);
    final fileDir = Directory('${cacheDir.path}/files');
    if (!fileDir.existsSync()) {
      await fileDir.create(recursive: true);
    }
    return fileDir;
  }

  /// 获取用户上传目录
  Future<Directory> getUserUploadDirectory(int userId) async {
    final userDir = await getUserDirectory(userId);
    final uploadDir = Directory('${userDir.path}/uploads');
    if (!uploadDir.existsSync()) {
      await uploadDir.create(recursive: true);
    }
    return uploadDir;
  }

  /// 获取用户日志目录
  Future<Directory> getUserLogDirectory(int userId) async {
    final userDir = await getUserDirectory(userId);
    final logDir = Directory('${userDir.path}/logs');
    if (!logDir.existsSync()) {
      await logDir.create(recursive: true);
    }
    return logDir;
  }

  // ===========================================================================
  // IM 目录管理（v21: 使用 userId，位于 users/{userId}/im/ 下）
  // ===========================================================================

  /// 获取 IM 根目录
  ///
  /// v21: IM 数据移入用户目录，路径为 users/{userId}/im/
  Future<Directory> getImDirectory(int userId) async {
    final userDir = await getUserDirectory(userId);
    return Directory('${userDir.path}/im');
  }

  /// 获取 IM 数据库目录
  Future<Directory> getImDbDirectory(int userId) async {
    final imDir = await getImDirectory(userId);
    final dbDir = Directory('${imDir.path}/db');
    if (!dbDir.existsSync()) {
      await dbDir.create(recursive: true);
    }
    return dbDir;
  }

  /// 获取 IM 数据库路径
  Future<String> getImDbPath(int userId) async {
    final dbDir = await getImDbDirectory(userId);
    return '${dbDir.path}/im.db';
  }

  /// 获取 IM 缓存目录
  Future<Directory> getImCacheDirectory(int userId) async {
    final imDir = await getImDirectory(userId);
    final cacheDir = Directory('${imDir.path}/cache');
    if (!cacheDir.existsSync()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  /// 获取 IM 图片缓存目录
  Future<Directory> getImImageCacheDirectory(int userId) async {
    final cacheDir = await getImCacheDirectory(userId);
    final imageDir = Directory('${cacheDir.path}/images');
    if (!imageDir.existsSync()) {
      await imageDir.create(recursive: true);
    }
    return imageDir;
  }

  /// 获取 IM 文件缓存目录
  Future<Directory> getImFileCacheDirectory(int userId) async {
    final cacheDir = await getImCacheDirectory(userId);
    final fileDir = Directory('${cacheDir.path}/files');
    if (!fileDir.existsSync()) {
      await fileDir.create(recursive: true);
    }
    return fileDir;
  }

  /// 获取 IM 上传目录
  Future<Directory> getImUploadDirectory(int userId) async {
    final imDir = await getImDirectory(userId);
    final uploadDir = Directory('${imDir.path}/uploads');
    if (!uploadDir.existsSync()) {
      await uploadDir.create(recursive: true);
    }
    return uploadDir;
  }

  /// 获取 IM 日志目录
  Future<Directory> getImLogDirectory(int userId) async {
    final imDir = await getImDirectory(userId);
    final logDir = Directory('${imDir.path}/logs');
    if (!logDir.existsSync()) {
      await logDir.create(recursive: true);
    }
    return logDir;
  }

  // ===========================================================================
  // Hive 目录管理
  // ===========================================================================

  /// 获取 Hive 存储目录
  Future<Directory> getHiveDirectory() async {
    final root = await rootDirectory;
    final hiveDir = Directory('${root.path}/hive');
    if (!hiveDir.existsSync()) {
      await hiveDir.create(recursive: true);
    }
    return hiveDir;
  }

  // ===========================================================================
  // 清理操作
  // ===========================================================================

  /// 清理用户临时缓存（登出时调用）
  Future<void> clearUserTempCache(int userId) async {
    final cacheDir = await getUserCacheDirectory(userId);
    final tempDir = Directory('${cacheDir.path}/temp');
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  }

  /// 清理用户所有缓存（不含数据库）
  Future<void> clearUserCache(int userId) async {
    final cacheDir = await getUserCacheDirectory(userId);
    if (cacheDir.existsSync()) {
      await cacheDir.delete(recursive: true);
      await cacheDir.create(recursive: true);
    }
  }

  /// 清理用户所有数据
  Future<void> clearUserData(int userId) async {
    final userDir = await getUserDirectory(userId);
    if (userDir.existsSync()) {
      await userDir.delete(recursive: true);
    }
  }

  /// 清理 IM 缓存（不含数据库）
  Future<void> clearImCache(int userId) async {
    final cacheDir = await getImCacheDirectory(userId);
    if (cacheDir.existsSync()) {
      await cacheDir.delete(recursive: true);
      await cacheDir.create(recursive: true);
    }
  }

  /// 清理 IM 所有数据
  ///
  /// 包括:
  /// - IM 数据目录 (数据库、缓存、上传文件)
  /// - whixp 内部数据库
  ///
  /// [userId] 业务用户 ID
  /// [userBareJid] 用于清理 whixp 数据库（可选，如果需要清理 whixp）
  Future<void> clearImData(int userId, {String? userBareJid}) async {
    // 1. 清理 IM 数据目录
    final imDir = await getImDirectory(userId);
    if (imDir.existsSync()) {
      await imDir.delete(recursive: true);
    }

    // 2. 清理 whixp 内部数据库（如果提供了 bareJid）
    if (userBareJid != null) {
      await _clearWhixpDatabase(userBareJid);
    }
  }

  /// 清理 whixp 内部数据库
  ///
  /// whixp 库使用独立的数据库存储 stream management 状态等
  /// 路径格式: {documents}/whixp_{jidSanitized}_{jidHash}
  ///
  /// [userBareJid] 用户的 bareJid（格式: user@domain）
  Future<void> _clearWhixpDatabase(String userBareJid) async {
    final root = await rootDirectory;

    // 构建 whixp 数据库路径（与 XmppUtils.generateWhixpDatabasePath 保持一致）
    final jidHash = userBareJid.hashCode.toRadixString(36);
    final jidSanitized = userBareJid
        .replaceAll('@', '_')
        .replaceAll('/', '_')
        .replaceAll(':', '_')
        .substring(0, userBareJid.length > 20 ? 20 : userBareJid.length);
    final whixpDbPath = '${root.path}/whixp_${jidSanitized}_$jidHash';

    // 删除 whixp 数据库目录
    final whixpDir = Directory(whixpDbPath);
    if (whixpDir.existsSync()) {
      await whixpDir.delete(recursive: true);
    }

    // 同时查找并删除可能的旧格式 whixp 数据库文件
    // whixp 有时会创建 .db 文件而不是目录
    final whixpDbFile = File('$whixpDbPath.db');
    if (whixpDbFile.existsSync()) {
      await whixpDbFile.delete();
    }
  }

  /// 清理所有数据（卸载/重置）
  ///
  /// v21: IM 数据已移入 users/ 目录，删除 users/ 即包含所有用户和 IM 数据
  ///
  /// 包括:
  /// - 用户数据目录（含 IM 数据）
  /// - Hive 存储
  /// - 所有 whixp 内部数据库
  Future<void> clearAllData() async {
    final root = await rootDirectory;

    // v21: users/ 目录现在包含所有用户数据和 IM 数据
    final usersDir = Directory('${root.path}/users');
    if (usersDir.existsSync()) {
      await usersDir.delete(recursive: true);
    }

    final hiveDir = Directory('${root.path}/hive');
    if (hiveDir.existsSync()) {
      await hiveDir.delete(recursive: true);
    }

    // 清理所有 whixp 数据库（以 whixp_ 开头的目录和文件）
    await for (final entity in root.list()) {
      final name = entity.path.split('/').last;
      if (name.startsWith('whixp_')) {
        if (entity is Directory) {
          await entity.delete(recursive: true);
        } else if (entity is File) {
          await entity.delete();
        }
      }
    }
  }

  // ===========================================================================
  // 容量统计
  // ===========================================================================

  /// 获取目录大小
  Future<int> getDirectorySize(Directory dir) async {
    if (!dir.existsSync()) return 0;

    int totalSize = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        totalSize += await entity.length();
      }
    }
    return totalSize;
  }

  /// 获取用户缓存大小
  Future<int> getUserCacheSize(int userId) async {
    final cacheDir = await getUserCacheDirectory(userId);
    return getDirectorySize(cacheDir);
  }

  /// 获取 IM 缓存大小
  Future<int> getImCacheSize(int userId) async {
    final cacheDir = await getImCacheDirectory(userId);
    return getDirectorySize(cacheDir);
  }

  /// 获取总存储使用量
  ///
  /// v21: IM 数据已移入 users/ 目录，usersSize 包含 IM 数据
  Future<StorageUsage> getTotalStorageUsage() async {
    final root = await rootDirectory;

    final usersDir = Directory('${root.path}/users');
    final hiveDir = Directory('${root.path}/hive');

    final usersSize = await getDirectorySize(usersDir);
    final hiveSize = await getDirectorySize(hiveDir);

    return StorageUsage(
      usersSize: usersSize,
      hiveSize: hiveSize,
    );
  }
}

/// 存储使用量统计
///
/// v21: imSize 已移除，IM 数据包含在 usersSize 中
class StorageUsage {
  /// 用户数据大小（包含业务数据和 IM 数据）
  final int usersSize;

  /// Hive 存储大小
  final int hiveSize;

  const StorageUsage({
    required this.usersSize,
    required this.hiveSize,
  });

  /// 总大小
  int get totalSize => usersSize + hiveSize;

  /// 格式化大小
  String formatSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  @override
  String toString() {
    return 'StorageUsage('
        'users: ${formatSize(usersSize)}, '
        'hive: ${formatSize(hiveSize)}, '
        'total: ${formatSize(totalSize)})';
  }
}

/// StorageManager Provider
final storageManagerProvider = Provider<StorageManager>((ref) {
  return StorageManager();
});
