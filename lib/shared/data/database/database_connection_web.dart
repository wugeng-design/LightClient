/// Web平台 Shared 数据库连接
///
/// Web端使用内存数据库作为临时缓存

import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

/// 打开 Shared 数据库连接（Web平台）
///
/// [userId] 用户ID（Web端使用内存数据库，userId仅用于日志标识）
LazyDatabase openSharedDatabaseConnection({required int userId}) {
  return LazyDatabase(() async {
    try {
      final sqlite3 =
          await WasmSqlite3.loadFromUrl(Uri.parse('/sqlite3.wasm'));
      return WasmDatabase.inMemory(sqlite3);
    } catch (e) {
      throw Exception(
        '无法加载sqlite3.wasm文件。Web平台需要此文件。错误详情: $e',
      );
    }
  });
}
