/// 配置项封装
///
/// 管理配置的三层生命周期：
/// - Layer 1: 编译时默认值 [defaultValue]
/// - Layer 2: 持久化存储 [key] (SharedPreferences)
/// - Layer 3: 运行时值 [_stored]
///
/// ## 定义配置项
///
/// ```dart
/// static final environment = ConfigEntry<Environment>(
///   key: 'debug_runtime_env',        // 存储 Key
///   defaultValue: Environment.production, // 编译时默认值
///   parse: Environment.fromKey,      // String → T
///   serialize: (e) => e.key,         // T → String
/// );
/// ```
///
/// ## 读取配置
///
/// ```dart
/// final env = EnvironmentConfig.environment.value;  // 当前值
/// final isCustom = EnvironmentConfig.environment.isOverridden; // 是否覆盖了默认值
/// ```
///
/// ## 修改配置
///
/// ```dart
/// // 仅内存修改（重启后失效）
/// EnvironmentConfig.environment.set(Environment.staging);
///
/// // 持久化修改（下次启动仍生效）
/// await EnvironmentConfig.environment.save(Environment.staging);
///
/// // 恢复默认值
/// await EnvironmentConfig.environment.clear();
/// ```
library;

import 'package:shared_preferences/shared_preferences.dart';

/// 配置项基类（用于批量操作）
abstract class ConfigEntryBase {
  /// 持久化存储的 Key
  String get key;

  /// 从 SharedPreferences 加载
  void load(SharedPreferences prefs);

  /// 重置为默认值
  void reset();
}

/// 泛型配置项封装
class ConfigEntry<T> implements ConfigEntryBase {
  @override
  final String key;

  /// 编译时/代码中定义的默认值
  final T defaultValue;

  /// 字符串 → T 的解析函数
  final T Function(String) parse;

  /// T → 字符串的序列化函数
  final String Function(T) serialize;

  /// 运行时存储值
  T? _stored;

  /// 是否已从存储加载
  bool _loaded = false;

  ConfigEntry({
    required this.key,
    required this.defaultValue,
    required this.parse,
    required this.serialize,
  });

  /// 当前值（优先运行时值，否则默认值）
  T get value => _stored ?? defaultValue;

  /// 是否已从存储加载
  bool get isLoaded => _loaded;

  /// 是否使用了存储值（非默认）
  bool get isOverridden => _stored != null;

  /// 从 SharedPreferences 加载
  @override
  void load(SharedPreferences prefs) {
    _loaded = true;
    final str = prefs.getString(key);
    if (str != null) {
      try {
        _stored = parse(str);
      } catch (_) {
        // 解析失败，使用默认值
        _stored = null;
      }
    }
  }

  /// 设置运行时值（不持久化，仅当前会话有效）
  void set(T newValue) {
    _stored = newValue;
  }

  /// 设置并持久化到存储
  Future<void> save(T newValue) async {
    _stored = newValue;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, serialize(newValue));
  }

  /// 重置为默认值（不清除持久化）
  @override
  void reset() {
    _stored = null;
    _loaded = false;
  }

  /// 清除持久化存储（恢复到默认值）
  Future<void> clear() async {
    reset();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  @override
  String toString() =>
      'ConfigEntry<$T>(key: $key, value: $value, isOverridden: $isOverridden)';
}
