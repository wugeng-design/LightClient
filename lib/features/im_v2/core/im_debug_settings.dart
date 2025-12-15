/// IM 调试设置
///
/// 持久化存储 IM 模块的调试相关设置
/// 使用 SharedPreferences 存储，支持跨会话保持
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:shared_preferences/shared_preferences.dart';

/// IM 调试设置管理器
///
/// 静态类，提供 IM 调试相关的设置读写
/// 设置在 App 启动时加载，修改时立即持久化
class ImDebugSettings {
  static const _keyDestructiveMigration = 'im_debug_destructive_migration';
  static const _keyAutoLoginEnabled = 'im_debug_auto_login_enabled';

  /// 是否在 schema 变化时删库重建（仅 Debug 模式生效）
  ///
  /// - true: 检测到 schema 变化时自动删除旧数据库并重建
  /// - false: 抛出异常，提示手动处理（默认）
  static bool destructiveMigrationEnabled = false;

  /// 是否启用 IM 自动登录（仅 Debug 模式可关闭）
  ///
  /// - true: Auth 登录成功后自动连接 IM（默认）
  /// - false: 需要手动在 Debug 页面连接 IM（方便测试不同账号）
  ///
  /// 详见: docs/knowledge/modules/im/IM_AUTO_LOGIN.md
  static bool autoLoginEnabled = true;

  /// 初始化设置（应在 App 启动时调用）
  static Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    destructiveMigrationEnabled =
        prefs.getBool(_keyDestructiveMigration) ?? false;
    autoLoginEnabled = prefs.getBool(_keyAutoLoginEnabled) ?? true;

    // 抑制 Drift 多实例警告
    //
    // 背景：我们的 appDatabaseProvider 使用缓存机制管理数据库实例，
    // 在用户切换时会先关闭旧实例再创建新实例。由于 Provider 是同步的，
    // close() 是异步的，可能出现短暂的重叠期，触发 Drift 警告。
    //
    // 我们通过 _databaseCache 基于 userBareJid 的键来确保：
    // - 同一用户只有一个数据库实例
    // - 切换用户时串行化处理（方案 B）
    //
    // 因此可以安全地抑制此警告。
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  /// 设置是否启用破坏性迁移
  static Future<void> setDestructiveMigrationEnabled(bool value) async {
    destructiveMigrationEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDestructiveMigration, value);
  }

  /// 设置是否启用 IM 自动登录
  static Future<void> setAutoLoginEnabled(bool value) async {
    autoLoginEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoLoginEnabled, value);
  }
}
