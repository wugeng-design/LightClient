# IM 状态同步问题：数据库为 null 导致 UI 显示 "Please connect IM first"

> **问题**: XMPP 连接成功，底层有日志，但上层 UI 显示 "请先连接 IM"

**日期**: 2026-01-08
**文件**: `lib/features/im_v2/presentation/providers/conversation_provider.dart`
**严重程度**: 🔴 高 - 导致用户无法使用 IM 功能

---

## 🐛 问题现象

### 用户报告

```
重新登录以后，底层有打印，但上层UI打印 Please connect IM first
```

### 日志证据

**✅ 底层成功**:
```
✅ ImModuleManager: 初始化成功
✅ 已连接: user8@lightim.walkinlight.ai/mobile
✅ ImModuleManager: 连接成功
收到 EventBus 事件 - ConnectionState.connected
状态更新为 connected
connectedJid = user8@lightim.walkinlight.ai/mobile
```

**❌ UI 层失败**:
```
ConversationListNotConnectedState 显示：
"请先连接 IM" (Please connect IM first)
```

---

## 🔍 问题根因

### 错误调用链

```
1. 用户打开会话列表页
   ↓
2. ConversationListPage.build()
   ↓
3. ref.watch(conversationProvider)
   ↓
4. conversationProvider 内部访问数据库
   ↓
5. ref.watch(appDatabaseRequiredProvider)
   ↓
6. appDatabaseRequiredProvider 检查数据库
   ↓
7. ref.watch(appDatabaseProvider)
   ↓
8. appDatabaseProvider 返回 manager.database
   ↓
9. manager.database == null  ❌
   ↓
10. 抛出 StateError('数据库未初始化：IM 未连接')
   ↓
11. UI 捕获错误，显示 ConversationListNotConnectedState
```

### 核心问题代码

**File**: `lib/features/im_v2/presentation/providers/conversation_provider.dart`

```dart
// Line 84-87: appDatabaseProvider 不会响应数据库状态变化
final appDatabaseProvider = Provider<AppDatabase?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);  // ❌ 问题所在
  return manager.database as AppDatabase?;
});
```

**问题分析**:
1. `imModuleManagerProvider` 是 `Provider` 类型（单例）
2. `ref.watch(imModuleManagerProvider)` 只在 provider 首次创建时触发一次
3. 之后 `manager._database` 在内部被设置（`manager.initialize()` 调用时）
4. **但 `appDatabaseProvider` 不会重新计算**，因为 `imModuleManagerProvider` 没有通知变化
5. 导致 `appDatabaseProvider` 永远返回初始值 `null`

### 时序图

```
时间线          imModuleManagerProvider    manager._database    appDatabaseProvider
───────────────────────────────────────────────────────────────────────────────
T0: App 启动    创建 manager                null                 null
T1: 读取        (返回 manager)              null                 null ✓
T2: Auth 登录   (same manager)              null                 null ✓
T3: initialize  (same manager)              AppDatabase(...)     null ❌ 未更新！
T4: connect     (same manager)              AppDatabase(...)     null ❌
T5: UI 访问     (same manager)              AppDatabase(...)     null ❌ 读到旧值
```

**关键**: `appDatabaseProvider` 在 T1 读取一次后，缓存了 `null` 值，之后永远不会更新。

---

## 🎯 根本原因

### Riverpod 响应式原理

**Riverpod Provider 类型**:

| Provider 类型 | 何时重新计算 | 适用场景 |
|--------------|------------|---------|
| `Provider` | 依赖的 Provider 重建时 | 无状态对象 |
| `StateProvider` | `state` 被修改时 | 简单可变状态 |
| `StreamProvider` | Stream 发出新值时 | 响应流式数据 |
| `ChangeNotifierProvider` | `notifyListeners()` 调用时 | 复杂状态对象 |

### 当前实现问题

```dart
// imModuleManagerProvider 是 Provider（永不重建）
final imModuleManagerProvider = Provider<ImModuleManager>((ref) {
  final manager = ImModuleManager(...);  // 创建一次
  // ... 初始化监听器
  return manager;  // 永远返回同一个实例
});

// appDatabaseProvider 依赖 imModuleManagerProvider
final appDatabaseProvider = Provider<AppDatabase?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);  // ❌ 只在 manager 重建时触发
  return manager.database;  // ❌ manager._database 变化不会触发重新计算
});
```

**核心矛盾**:
- `ImModuleManager` 内部状态（`_database`）会变化
- 但 `Provider` 不支持内部状态变化通知
- 导致 `appDatabaseProvider` 读到过期的 `null` 值

---

## ✅ 解决方案

### 方案 A：使用 StreamProvider（推荐）

**优点**:
- 符合现有架构（ImModuleManager 已有 `stateStream`）
- 响应式，实时同步状态
- 无需修改 ImModuleManager

**实现**:

```dart
// conversation_provider.dart:84-87

/// 数据库 Provider（响应式版本）
///
/// Phase R27.1: 修复状态同步问题
/// 监听 ImModuleManager.stateStream，当状态变化时重新获取数据库
final appDatabaseProvider = StreamProvider<AppDatabase?>((ref) async* {
  final manager = ref.watch(imModuleManagerProvider);

  // 首先返回当前数据库状态
  yield manager.database as AppDatabase?;

  // 然后监听状态变化，每次状态变化都重新获取数据库
  await for (final state in manager.stateStream) {
    yield manager.database as AppDatabase?;
  }
});

/// 数据库 Provider（非空版本）- 需要适配 StreamProvider
final appDatabaseRequiredProvider = Provider<AppDatabase>((ref) {
  final dbAsync = ref.watch(appDatabaseProvider);

  // StreamProvider 返回 AsyncValue
  return dbAsync.when(
    data: (db) {
      if (db == null) {
        throw StateError('数据库未初始化：IM 未连接');
      }
      return db;
    },
    loading: () => throw StateError('数据库正在初始化'),
    error: (err, stack) => throw err,
  );
});
```

**影响范围**: 需要修改所有使用 `appDatabaseProvider` 的代码

---

### 方案 B：扩展 ImModuleManager 支持状态通知（较复杂）

**优点**:
- 更符合 Riverpod 最佳实践
- 可以细粒度通知变化

**实现**:

```dart
// im_module_manager.dart - 让 ImModuleManager 继承 ChangeNotifier

class ImModuleManager extends ChangeNotifier {
  // ... 现有代码

  dynamic _database;
  dynamic get database => _database;

  Future<bool> initialize(...) async {
    // ...
    _database = dbDeps.database;
    notifyListeners();  // ✅ 通知订阅者
    // ...
  }

  Future<void> shutdown() async {
    _database = null;
    notifyListeners();  // ✅ 通知订阅者
    // ...
  }
}

// im_module_provider.dart - 使用 ChangeNotifierProvider
final imModuleManagerProvider = ChangeNotifierProvider<ImModuleManager>((ref) {
  final manager = ImModuleManager(...);
  // ...
  return manager;
});

// conversation_provider.dart - 保持不变
final appDatabaseProvider = Provider<AppDatabase?>((ref) {
  final manager = ref.watch(imModuleManagerProvider);  // ✅ 现在会响应变化
  return manager.database as AppDatabase?;
});
```

**影响范围**: 需要修改 ImModuleManager 类结构

---

### 方案 C：添加数据库状态 StreamController（最简单）

**优点**:
- 最小改动
- 不改变 ImModuleManager 结构

**实现**:

```dart
// im_module_manager.dart - 添加数据库状态流

class ImModuleManager {
  // 数据库状态流
  final _databaseController = StreamController<dynamic>.broadcast();
  Stream<dynamic> get databaseStream => _databaseController.stream;

  dynamic _database;
  dynamic get database => _database;

  Future<bool> initialize(...) async {
    // ...
    _database = dbDeps.database;
    _databaseController.add(_database);  // ✅ 发送数据库变化事件
    // ...
  }

  Future<void> shutdown() async {
    _database = null;
    _databaseController.add(null);  // ✅ 发送数据库关闭事件
    // ...
  }

  void dispose() {
    _databaseController.close();
    // ...
  }
}

// conversation_provider.dart - 使用 StreamProvider
final appDatabaseProvider = StreamProvider<AppDatabase?>((ref) async* {
  final manager = ref.watch(imModuleManagerProvider);

  // 首先返回当前值
  yield manager.database as AppDatabase?;

  // 监听数据库流
  await for (final db in manager.databaseStream) {
    yield db as AppDatabase?;
  }
});
```

**影响范围**: 小改动 + 需要适配 StreamProvider

---

## 🚀 推荐方案：方案 C（最简单）

### 实施步骤

1. **修改 ImModuleManager**:
   - 添加 `_databaseController` 和 `databaseStream`
   - 在 `initialize()` 时 `_databaseController.add(_database)`
   - 在 `shutdown()` 时 `_databaseController.add(null)`
   - 在 `dispose()` 时 `_databaseController.close()`

2. **修改 conversation_provider.dart**:
   - 将 `appDatabaseProvider` 改为 `StreamProvider`
   - 监听 `manager.databaseStream`

3. **修改所有使用 appDatabaseProvider 的地方**:
   - 处理 `AsyncValue<AppDatabase?>` 类型
   - 或使用 `.value` 获取当前值（可能抛出异常）

4. **测试**:
   - 重新登录，验证 UI 正常显示会话列表
   - 登出，验证 UI 显示 "请先连接 IM"
   - 网络断开重连，验证状态同步正确

---

## 🧪 验证方法

### 测试用例

```dart
// 测试 1: 初始状态 - 应该返回 null
test('appDatabaseProvider 初始返回 null', () {
  final container = ProviderContainer();
  final db = container.read(appDatabaseProvider);
  expect(db.value, isNull);
});

// 测试 2: 初始化后 - 应该返回数据库实例
test('initialize 后 appDatabaseProvider 返回数据库', () async {
  final container = ProviderContainer();
  final manager = container.read(imModuleManagerProvider);

  await manager.initialize(ImModuleInitParams(...));

  // 等待 StreamProvider 更新
  await Future.delayed(Duration(milliseconds: 100));

  final db = container.read(appDatabaseProvider);
  expect(db.value, isNotNull);
  expect(db.value, isA<AppDatabase>());
});

// 测试 3: shutdown 后 - 应该返回 null
test('shutdown 后 appDatabaseProvider 返回 null', () async {
  final container = ProviderContainer();
  final manager = container.read(imModuleManagerProvider);

  await manager.initialize(ImModuleInitParams(...));
  await manager.shutdown();

  // 等待 StreamProvider 更新
  await Future.delayed(Duration(milliseconds: 100));

  final db = container.read(appDatabaseProvider);
  expect(db.value, isNull);
});
```

---

## 📋 检查清单

实施修复前确认：

- [ ] 理解 Riverpod Provider 类型差异
- [ ] 理解 `ref.watch()` 的响应式原理
- [ ] 确认 ImModuleManager 状态变化时机
- [ ] 确认所有使用 appDatabaseProvider 的地方
- [ ] 编写单元测试验证修复
- [ ] 手动测试登录/登出/重连场景

---

## 📚 相关文档

- **Riverpod 官方文档**: https://riverpod.dev/docs/concepts/providers
- **StreamProvider 文档**: https://riverpod.dev/docs/providers/stream_provider
- **Phase R27 架构文档**: `docs/architecture/phase_r27_responsive_architecture.md`

---

## 🔗 相关文件

- `lib/features/im_v2/presentation/providers/conversation_provider.dart:84-99`
- `lib/features/im_v2/presentation/providers/im_module_provider.dart:79-248`
- `lib/features/im_v2/data/coordinators/im_module_manager.dart:369-370`
- `lib/features/im_v2/presentation/widgets/business/conversation_list_states.dart:130-164`
- `lib/features/im_v2/presentation/pages/conversation_list_page.dart:50,93`

---

**最后更新**: 2026-01-08
**问题严重程度**: 🔴 高
**修复优先级**: P0 (立即修复)
**预计工作量**: 2-4 小时
