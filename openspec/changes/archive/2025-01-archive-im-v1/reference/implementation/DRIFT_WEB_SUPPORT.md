# Drift Web平台支持方案

## 📋 概述

本文档说明IM功能在Web平台的数据库存储方案选择和实现经验。

---

## ✅ 最终方案：内存数据库

### 架构设计

```
服务器端（XMPP MAM）
      ↓ 主要数据源
Web端内存数据库
      ↓ 临时缓存
      UI显示
```

### 实现位置

- `lib/features/im/data/database/database_connection_web.dart`

### 核心代码

```dart
LazyDatabase openDatabaseConnection() {
  return LazyDatabase(() async {
    final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('/sqlite3.wasm'));
    return WasmDatabase.inMemory(sqlite3);
  });
}
```

### 选择理由

| 维度 | 说明 |
|------|------|
| **简单性** | 无需额外配置，不增加应用体积 |
| **符合Web特性** | 刷新页面重新加载是正常用户行为 |
| **业界标准** | 微信Web、WhatsApp Web、Telegram Web都采用类似方案 |
| **架构一致** | Repository/Provider层代码完全平台无关 |
| **数据安全** | 服务器是唯一数据源，本地只是缓存 |

### 行为特性

| 场景 | 行为 |
|------|------|
| 首次连接 | 从服务器加载数据（MAM） |
| 运行中 | 消息保存到内存数据库，正常使用 |
| 刷新页面 | 内存清空，重新从服务器加载 |
| 离线访问 | 不支持（这是Web平台技术约束） |

---

## 🔄 备选方案：IndexedDB持久化

### 何时需要？

仅在以下**强需求**出现时考虑：

- [ ] 需要离线访问历史消息
- [ ] 需要本地全文搜索大量数据
- [ ] 需要显著减少服务器请求

### 实现步骤

1. **下载 sqlite3.wasm 文件**（约1-2MB）
   ```bash
   find ~/.pub-cache -name "sqlite3.wasm" | head -1 | xargs cp -v web/
   ```

2. **修改 database_connection_web.dart**
   ```dart
   import 'package:sqlite3/wasm/vfs/indexed_db.dart';

   LazyDatabase openDatabaseConnection() {
     return LazyDatabase(() async {
       final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('/sqlite3.wasm'));

       // 注册IndexedDB文件系统
       final indexedDb = IndexedDbFileSystem(
         dbName: 'im_database',
         evictionThreshold: 10 * 1024 * 1024, // 10MB
       );
       sqlite3.registerVirtualFileSystem(indexedDb, makeDefault: true);

       // 使用持久化数据库
       return WasmDatabase(
         sqlite3: sqlite3,
         path: 'im_database.db',
         fileSystem: indexedDb,
       );
     });
   }
   ```

3. **测试验证**
   ```bash
   flutter run -d chrome
   # 添加数据 -> 刷新页面 -> 检查数据是否还在
   ```

### 权衡对比

| 方案 | 优点 | 缺点 | 推荐度 |
|------|------|------|--------|
| **内存数据库** | 简单、快速、无额外配置 | 刷新后数据丢失 | ⭐⭐⭐⭐⭐ 推荐 |
| **IndexedDB持久化** | 数据持久化、离线访问 | 配置复杂、增加体积 | ⭐⭐⭐ 按需选择 |

---

## 📚 参考资料

- [Drift Web 支持文档](https://drift.simonbinder.eu/web/)
- [sqlite3.dart Web 支持](https://github.com/simolus3/sqlite3.dart)
- [IndexedDB API](https://developer.mozilla.org/en-US/docs/Web/API/IndexedDB_API)
- [XEP-0313: Message Archive Management](https://xmpp.org/extensions/xep-0313.html)

---

## 💡 经验总结

### 架构设计原则

1. **服务器是唯一真实数据源**
   - Web端本地数据库只是性能缓存
   - 刷新后从服务器恢复是正常行为

2. **平台差异仅在数据库连接层**
   - Native: 文件数据库（持久化）
   - Web: 内存数据库（临时缓存）
   - 上层代码完全一致（Drift抽象层）

3. **简单优于复杂**
   - 优先选择简单方案（内存数据库）
   - 仅在强需求时考虑复杂方案（IndexedDB）

### 关键技术点

- **条件导入**：`database_connection_web.dart` vs `database_connection_native.dart`
- **Drift抽象**：统一的`LazyDatabase`接口
- **MAM协议**：服务器端消息归档管理

---

**文档版本**: 1.0
**最后更新**: 2025-01-08
**决策状态**: ✅ 已选择方案1（内存数据库）
