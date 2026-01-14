import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 通用安全存储服务
///
/// 提供通用的安全存储能力，支持任意键值对的安全存储
/// 不限于认证数据，可用于任何需要安全存储的场景
class SecureStorageService {
  final FlutterSecureStorage _storage;

  const SecureStorageService(this._storage);

  /// 写入安全数据
  Future<void> write(String key, String value) async {
    await _storage.write(key: key, value: value);
  }

  /// 读取安全数据
  Future<String?> read(String key) async {
    return await _storage.read(key: key);
  }

  /// 删除安全数据
  Future<void> delete(String key) async {
    await _storage.delete(key: key);
  }

  /// 删除所有安全数据
  Future<void> clearAll() async {
    await _storage.deleteAll();
  }

  /// 检查键是否存在
  Future<bool> containsKey(String key) async {
    return await _storage.containsKey(key: key);
  }

  /// 获取所有键
  Future<Map<String, String>> readAll() async {
    return await _storage.readAll();
  }
}

/// 安全存储服务Provider
///
/// iOS 使用 first_unlock_this_device 访问级别：
/// - 设备首次解锁后即可访问
/// - 不会备份到 iCloud
/// - 避免冷启动时 Keychain 不可访问导致崩溃
final secureStorageServiceProvider = Provider<SecureStorageService>((ref) {
  const storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  return SecureStorageService(storage);
});
