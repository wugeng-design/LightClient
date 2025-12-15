/// Web平台数据库连接
///
/// Phase 16: 使用 JID 作为隔离标识（与 Native 一致）
///
/// 架构设计：
/// - Web端使用内存数据库作为临时缓存
/// - 服务器（XMPP MAM）是主要数据源
/// - 刷新页面后从服务器重新加载数据
///
/// 为什么选择内存数据库？
/// 1. 简单高效：无需额外配置（sqlite3.wasm文件）
/// 2. 符合Web特性：刷新页面重新加载是正常行为
/// 3. 对齐业界：微信/WhatsApp/Telegram Web端都是服务器为主
/// 4. 架构一致：上层代码（Repository/Provider）完全相同
///
/// 如需IndexedDB持久化，参考文档：docs/journey/im-v1/implementation/DRIFT_WEB_SUPPORT.md

import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

/// 打开数据库连接（Web平台）
///
/// [userBareJid] 用户的 XMPP bareJid（Web端使用内存数据库，仅用于日志标识）
LazyDatabase openDatabaseConnection({String? userBareJid}) {
  return LazyDatabase(() async {
    try {
      // 尝试加载WASM SQLite3
      // 注意：如果sqlite3.wasm文件不存在，会抛出异常
      // 由于我们使用内存数据库作为临时缓存，可以优雅降级
      final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('/sqlite3.wasm'));
      
      // 使用内存数据库
      // 优点：简单、快速、无需配置
      // 说明：数据在内存中，刷新后从服务器重新加载
      return WasmDatabase.inMemory(sqlite3);
    } catch (e) {
      // WASM文件不存在或加载失败时的fallback
      // 注意：这会导致数据库操作失败，但不会影响从服务器加载数据
      // 由于Web平台主要依赖服务器数据，这是可接受的
      throw Exception(
        '无法加载sqlite3.wasm文件。'
        'Web平台使用内存数据库需要sqlite3.wasm文件。'
        '当前使用服务器数据作为主要数据源，数据库仅用于缓存。'
        '错误详情: $e'
      );
    }
  });
}

