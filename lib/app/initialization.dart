import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../core/logging/logger.dart';
import '../core/storage/app_config_storage.dart';

/// 系统级依赖初始化工具
///
/// 负责在应用启动时初始化必要的系统级依赖，
/// 不涉及业务逻辑，只包含系统级组件

class SystemInitializer {
  static bool _initialized = false;
  static String? _hiveInitializedPath;

  /// 初始化系统级依赖
  /// 只包含必要的系统级组件，不涉及业务逻辑
  static Future<void> initialize() async {
    if (_initialized) {
      Logger.warning('SystemInitializer: 已经初始化过了');
      return;
    }

    try {
      Logger.info('SystemInitializer: 开始系统初始化...');

      // 初始化 Hive（whixp 需要）
      await _initializeHive();
      Logger.info('SystemInitializer: Hive 初始化完成');

      // 初始化配置存储
      await AppConfigStorage.init();
      Logger.info('SystemInitializer: 配置存储初始化完成');

      _initialized = true;
      Logger.info('SystemInitializer: 系统初始化完成');
    } catch (e) {
      Logger.error('SystemInitializer: 系统初始化失败', error: e);
      rethrow;
    }
  }

  /// 初始化 Hive
  /// whixp 库需要 Hive 来存储 Stream Management 状态
  static Future<void> _initializeHive() async {
    try {
      // 如果已初始化，直接返回
      if (_hiveInitializedPath != null) {
        Logger.debug('SystemInitializer: Hive 已初始化: $_hiveInitializedPath');
        return;
      }

      // 获取应用目录
      final appDir = await getApplicationDocumentsDirectory();
      final hivePath = '${appDir.path}/hive';

      // 确保目录存在
      final dir = Directory(hivePath);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      // 初始化 Hive
      Hive.init(hivePath);
      _hiveInitializedPath = hivePath;

      // 验证初始化是否成功
      try {
        final testBox = await Hive.openBox('_system_init_test');
        await testBox.put('test', 'value');
        final value = testBox.get('test');
        await testBox.delete('test');
        await testBox.close();
        await Hive.deleteBoxFromDisk('_system_init_test');

        if (value != 'value') {
          throw Exception('Hive 初始化验证失败：无法读写数据');
        }

        Logger.info('SystemInitializer: Hive 初始化成功: $hivePath');
      } catch (e) {
        Logger.error('SystemInitializer: Hive 验证失败: $e');
        rethrow;
      }
    } catch (e) {
      Logger.error('SystemInitializer: Hive 初始化失败: $e');
      rethrow;
    }
  }

  /// 检查初始化状态
  static bool get isInitialized => _initialized;

  /// 重置初始化状态（仅用于测试）
  static void reset() {
    _initialized = false;
  }
}
