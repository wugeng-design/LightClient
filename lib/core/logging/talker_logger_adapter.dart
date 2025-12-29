/// Talker 日志适配器 (完整版 - v2.0)
///
/// 功能职责:
/// - 初始化 Talker 实例
/// - 集成 talker_persistent 文件持久化
/// - 提供 Dio 拦截器集成
/// - 让现有 Logger 无缝切换到 Talker
/// - 提供日志导出功能
///
/// 设计模式:
/// - 单例模式: 全局唯一 Talker 实例
/// - 适配器模式: 桥接现有 Logger 和 Talker
///
/// v2.0 新增:
/// - 文件持久化 (talker_persistent 2.0 API)
/// - 日志导出和分享
/// - 7天日志保留

import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:talker_flutter/talker_flutter.dart';
import '../http/talker_http_interceptor.dart';
import 'package:talker_persistent/talker_persistent.dart';

import 'log_config.dart';

/// Talker 日志适配器
class TalkerLoggerAdapter {
  // 私有构造函数
  TalkerLoggerAdapter._();

  /// Talker 单例实例
  static Talker? _instance;

  /// 是否已初始化
  static bool _isInitialized = false;

  /// 获取 Talker 实例
  ///
  /// 使用前必须先调用 [init] 进行初始化
  ///
  /// 抛出: [StateError] 如果未初始化
  static Talker get instance {
    if (_instance == null || !_isInitialized) {
      throw StateError(
        'TalkerLoggerAdapter not initialized. '
        'Call TalkerLoggerAdapter.init() in main.dart first.',
      );
    }
    return _instance!;
  }

  /// 检查是否已初始化
  static bool get isInitialized => _isInitialized;

  /// 初始化 Talker (完整版 v2.0)
  ///
  /// 应该在 main() 函数中调用
  ///
  /// 返回: 配置好的 Talker 实例
  static Future<Talker> init() async {
    if (_isInitialized && _instance != null) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('⚠️ TalkerLoggerAdapter already initialized');
      }
      return _instance!;
    }

    try {
      TalkerHistory? history;

      // 🔥 Step 1: 初始化文件持久化 (如果启用)
      if (LogConfig.enableFilePersistence) {
        final appDir = await getApplicationDocumentsDirectory();
        final logsPath = '${appDir.path}/logs';

        // 初始化 TalkerPersistent
        await TalkerPersistent.instance.initialize(
          path: appDir.path,
          logNames: {'light_logs'},
        );

        // 创建持久化 History
        final config = TalkerPersistentConfig(
          bufferSize: LogConfig.bufferSize,
          flushOnError: LogConfig.flushOnError,
          maxCapacity: LogConfig.maxHistoryItems,
          enableFileLogging: true,
          enableHiveLogging: LogConfig.enableHiveStorage,
          maxFileSize: LogConfig.maxFileSizeMB * 1024 * 1024,
          useIsolate: true,
        );

        history = await TalkerPersistentHistory.create(
          logName: 'light_logs',
          savePath: logsPath,
          config: config,
        );
      }

      // 🔥 Step 2: 创建 Talker 实例
      if (history != null) {
        // 使用持久化 History
        _instance = Talker(
          settings: TalkerSettings(
            maxHistoryItems: LogConfig.maxHistoryItems,
            useConsoleLogs: LogConfig.useConsoleLogs,
            useHistory: true,
          ),
          history: history,
        );
      } else {
        // 使用默认 History (内存)
        _instance = TalkerFlutter.init(
          settings: TalkerSettings(
            maxHistoryItems: LogConfig.maxHistoryItems,
            useConsoleLogs: LogConfig.useConsoleLogs,
            useHistory: true,
          ),
        );
      }

      _isInitialized = true;

      // 🔥 Step 3: 清理过期日志 (后台执行)
      if (LogConfig.enableFilePersistence) {
        // 异步清理，不阻塞初始化
        cleanExpiredLogs().then((count) {
          if (kDebugMode && count > 0) {
            // ignore: avoid_print
            print('🗑️  Auto-cleaned $count expired log file(s)');
          }
        });
        cleanOldExports().then((count) {
          if (kDebugMode && count > 0) {
            // ignore: avoid_print
            print('🗑️  Auto-cleaned $count old export file(s)');
          }
        });
      }

      // 打印配置信息 (仅 Debug)
      if (kDebugMode) {
        // ignore: avoid_print
        print('''
========================================
Talker Logger Adapter v2.0 (Full)
========================================
Environment: ${LogConfig.environmentName}
Max History: ${LogConfig.maxHistoryItems}
Console Logs: ${LogConfig.useConsoleLogs}

File Persistence: ${LogConfig.enableFilePersistence}
Hive Storage: ${LogConfig.enableHiveStorage}
Buffer Size: ${LogConfig.bufferSize}
Retention Days: ${LogConfig.retentionDays}
========================================
        ''');
      }

      return _instance!;
    } catch (e, stackTrace) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('❌ TalkerLoggerAdapter init failed: $e');
        // ignore: avoid_print
        print(stackTrace);
      }
      rethrow;
    }
  }

  /// 添加 Dio 拦截器
  ///
  /// 应该在创建 Dio 实例后立即调用
  ///
  /// 参数:
  /// - [dio]: Dio 实例
  ///
  /// 示例:
  /// ```dart
  /// final dio = Dio();
  /// TalkerLoggerAdapter.addDioInterceptor(dio);
  /// ```
  static void addDioInterceptor(Dio dio) {
    if (!_isInitialized || _instance == null) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('⚠️ TalkerLoggerAdapter not initialized, skipping Dio interceptor');
      }
      return;
    }

    try {
      if (kDebugMode) {
        // ignore: avoid_print
        print('🔧 TalkerDioLogger settings:');
        // ignore: avoid_print
        print('  - printRequestHeaders: ${LogConfig.logRequestHeaders}');
        // ignore: avoid_print
        print('  - printResponseHeaders: ${LogConfig.logResponseHeaders}');
        // ignore: avoid_print
        print('  - printResponseData: ${LogConfig.logResponseBody}');
        // ignore: avoid_print
        print('  - printRequestData: ${LogConfig.logRequestBody}');
      }

      // 使用自定义 HTTP 拦截器（替代 TalkerDioLogger）
      dio.interceptors.add(
        TalkerHttpInterceptor(
          talker: _instance!,
          printRequestHeaders: LogConfig.logRequestHeaders,
          printResponseHeaders: LogConfig.logResponseHeaders,
          printRequestData: LogConfig.logRequestBody,
          printResponseData: LogConfig.logResponseBody,
        ),
      );

      // 🔥 调试：打印当前拦截器列表
      if (kDebugMode) {
        // ignore: avoid_print
        print('✅ Talker Dio interceptor added');
        // ignore: avoid_print
        print('📋 Dio interceptors: ${dio.interceptors.map((i) => i.runtimeType).toList()}');
      }
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('❌ Failed to add Talker Dio interceptor: $e');
      }
    }
  }

  /// 重置实例 (主要用于测试)
  ///
  /// ⚠️ 警告: 不要在生产代码中调用此方法
  @visibleForTesting
  static void reset() {
    _instance = null;
    _isInitialized = false;

    if (kDebugMode) {
      // ignore: avoid_print
      print('🔄 TalkerLoggerAdapter reset');
    }
  }

  /// 清除所有日志
  ///
  /// ⚠️ 警告: 此操作不可逆
  static Future<void> clearLogs() async {
    if (_instance == null || !_isInitialized) {
      return;
    }

    try {
      _instance!.cleanHistory();

      if (kDebugMode) {
        // ignore: avoid_print
        print('🗑️  All logs cleared');
      }
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('⚠️ Failed to clear logs: $e');
      }
    }
  }

  /// 获取日志统计信息
  ///
  /// 返回: 包含日志数量等信息的 Map
  static Map<String, dynamic> getStats() {
    if (_instance == null || !_isInitialized) {
      return {
        'initialized': false,
        'totalLogs': 0,
      };
    }

    final history = _instance!.history;

    return {
      'initialized': true,
      'totalLogs': history.length,
      'environment': LogConfig.environmentName,
      'version': 'v2.0-full',
      'filePersistence': LogConfig.enableFilePersistence,
    };
  }

  /// 导出日志文件
  ///
  /// 将所有日志文件打包成 ZIP 并返回文件路径
  ///
  /// 返回: ZIP 文件路径，失败返回 null
  static Future<String?> exportLogs() async {
    if (!_isInitialized || _instance == null) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('⚠️ TalkerLoggerAdapter not initialized, cannot export logs');
      }
      return null;
    }

    if (!LogConfig.enableFilePersistence) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('⚠️ File persistence disabled, cannot export logs');
      }
      return null;
    }

    try {
      final appDir = await getApplicationDocumentsDirectory();
      final logsDir = Directory('${appDir.path}/logs');
      final exportDir = Directory('${appDir.path}/exports');

      // 检查日志目录是否存在
      if (!await logsDir.exists()) {
        if (kDebugMode) {
          // ignore: avoid_print
          print('⚠️ Logs directory not found');
        }
        return null;
      }

      // 创建导出目录
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }

      // 🔥 Step 1: 收集所有日志文件
      final archive = Archive();
      final logFiles = await logsDir.list(recursive: true).where((file) => file is File).cast<File>().toList();

      if (logFiles.isEmpty) {
        if (kDebugMode) {
          // ignore: avoid_print
          print('⚠️ No log files found');
        }
        return null;
      }

      // 🔥 Step 2: 添加文件到归档
      for (final file in logFiles) {
        final bytes = await file.readAsBytes();
        final relativePath = file.path.replaceFirst('${logsDir.path}/', '');
        archive.addFile(ArchiveFile(relativePath, bytes.length, bytes));
      }

      // 🔥 Step 3: 压缩归档
      final zipEncoder = ZipEncoder();
      final zipBytes = zipEncoder.encode(archive, level: LogConfig.zipCompressionLevel);

      if (zipBytes.isEmpty) {
        if (kDebugMode) {
          // ignore: avoid_print
          print('❌ Failed to compress logs');
        }
        return null;
      }

      // 🔥 Step 4: 写入 ZIP 文件
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.')[0];
      final zipPath = '${exportDir.path}/${LogConfig.exportFilePrefix}_$timestamp.zip';
      final zipFile = File(zipPath);
      await zipFile.writeAsBytes(zipBytes);

      if (kDebugMode) {
        // ignore: avoid_print
        print('✅ Logs exported to: $zipPath (${(zipBytes.length / 1024).toStringAsFixed(2)} KB)');
      }

      return zipPath;
    } catch (e, stackTrace) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('❌ Failed to export logs: $e');
        // ignore: avoid_print
        print(stackTrace);
      }
      return null;
    }
  }

  /// 获取日志文件路径
  ///
  /// 返回日志文件所在目录
  static Future<String?> getLogsPath() async {
    if (!LogConfig.enableFilePersistence) {
      return null;
    }

    try {
      final appDir = await getApplicationDocumentsDirectory();
      return '${appDir.path}/logs';
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('❌ Failed to get logs path: $e');
      }
      return null;
    }
  }

  /// 清理过期日志
  ///
  /// 删除超过指定天数的日志文件
  ///
  /// 返回: 删除的文件数量
  static Future<int> cleanExpiredLogs() async {
    if (!LogConfig.enableFilePersistence) {
      return 0;
    }

    try {
      final appDir = await getApplicationDocumentsDirectory();
      final logsDir = Directory('${appDir.path}/logs');

      if (!await logsDir.exists()) {
        return 0;
      }

      final now = DateTime.now();
      final expiryDate = now.subtract(Duration(days: LogConfig.retentionDays));
      int deletedCount = 0;

      // 遍历所有文件
      final files = await logsDir.list(recursive: true).where((file) => file is File).cast<File>().toList();

      for (final file in files) {
        try {
          final stat = await file.stat();
          final modifiedDate = stat.modified;

          // 如果文件修改时间早于过期时间，则删除
          if (modifiedDate.isBefore(expiryDate)) {
            await file.delete();
            deletedCount++;

            if (kDebugMode) {
              // ignore: avoid_print
              print('🗑️  Deleted expired log: ${file.path}');
            }
          }
        } catch (e) {
          if (kDebugMode) {
            // ignore: avoid_print
            print('⚠️ Failed to delete file ${file.path}: $e');
          }
        }
      }

      if (kDebugMode && deletedCount > 0) {
        // ignore: avoid_print
        print('✅ Cleaned $deletedCount expired log file(s)');
      }

      return deletedCount;
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('❌ Failed to clean expired logs: $e');
      }
      return 0;
    }
  }

  /// 清理导出目录中的旧文件
  ///
  /// 删除超过 3 天的导出 ZIP 文件
  ///
  /// 返回: 删除的文件数量
  static Future<int> cleanOldExports() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final exportDir = Directory('${appDir.path}/exports');

      if (!await exportDir.exists()) {
        return 0;
      }

      final now = DateTime.now();
      final expiryDate = now.subtract(const Duration(days: 3)); // 导出文件保留3天
      int deletedCount = 0;

      final files = await exportDir.list().where((file) => file is File && file.path.endsWith('.zip')).cast<File>().toList();

      for (final file in files) {
        try {
          final stat = await file.stat();
          final modifiedDate = stat.modified;

          if (modifiedDate.isBefore(expiryDate)) {
            await file.delete();
            deletedCount++;

            if (kDebugMode) {
              // ignore: avoid_print
              print('🗑️  Deleted old export: ${file.path}');
            }
          }
        } catch (e) {
          if (kDebugMode) {
            // ignore: avoid_print
            print('⚠️ Failed to delete export ${file.path}: $e');
          }
        }
      }

      if (kDebugMode && deletedCount > 0) {
        // ignore: avoid_print
        print('✅ Cleaned $deletedCount old export file(s)');
      }

      return deletedCount;
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('❌ Failed to clean old exports: $e');
      }
      return 0;
    }
  }
}
