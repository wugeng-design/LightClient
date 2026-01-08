# IM v2 架构检查清单 - 快速参考

> 快速定位常见问题和检查点

**使用场景**:
- ✅ 重构前检查依赖关系
- ✅ 发现架构不一致问题
- ✅ 快速验证 Phase R27 兼容性
- ✅ 定位特定组件位置

---

## 🚀 快速开始

### 我该从哪里开始？

根据你的目标选择：

| 目标 | 从这里开始 |
|------|----------|
| **验证 Phase R27 响应式架构** | [Phase R27 关键检查点](#phase-r27-关键检查点) |
| **检查数据库访问是否正确** | [数据库访问检查](#数据库访问检查) |
| **查找特定组件** | [组件快速索引](#组件快速索引) |
| **检查依赖关系** | [依赖关系速查](#依赖关系速查) |
| **识别待办事项** | [待办事项汇总](#待办事项汇总) |

---

## ⚡ Phase R27 关键检查点

### ✅ 必须验证的 5 个核心点

1. **ImModuleManager 自包含**
   ```bash
   # 检查数据库是否由 ImModuleManager 管理
   grep "manager.database" lib/features/im_v2/presentation/providers/conversation_provider.dart
   ```
   预期: `return manager.database as AppDatabase?;`

2. **响应式架构（监听 Auth）**
   ```bash
   # 检查是否监听 AuthState
   grep "ref.listen.*authProvider" lib/features/im_v2/presentation/providers/im_module_provider.dart
   ```
   预期: 找到 Auth 状态监听代码

3. **无手动初始化（除 im_module_provider）**
   ```bash
   # 检查是否有其他地方调用 initialize
   grep -r "moduleManager\.initialize\|manager\.initialize" lib/features/im_v2/presentation --include="*.dart" | grep -v "im_module_provider.dart" | grep -v "connection_provider.dart"
   ```
   预期: 应该为空（除了这两个文件）

4. **数据库统一访问**
   ```bash
   # 检查所有 DAO Provider 是否依赖 appDatabaseRequiredProvider
   grep "appDatabaseRequiredProvider" lib/features/im_v2/presentation/providers/conversation_provider.dart
   ```
   预期: 找到 8+ 个 DAO Provider

5. **connection_provider 重复初始化保护**
   ```bash
   # 检查是否有状态检查逻辑
   grep "alreadyInitialized" lib/features/im_v2/presentation/providers/connection_provider.dart
   ```
   预期: 找到状态检查代码

---

## 💾 数据库访问检查

### 所有数据库访问点

```bash
# 1. 检查直接访问 AppDatabase 的地方
grep -r "AppDatabase(" lib/features/im_v2 --include="*.dart" | grep -v ".g.dart"

# 预期: 仅在以下位置:
# - im_module_provider.dart (创建数据库)
# - conversation_provider.dart (定义 appDatabaseProvider)
```

### DAO Provider 统一性检查

```bash
# 2. 检查所有 DAO Provider 是否统一模式
grep -A 2 "DaoProvider = Provider" lib/features/im_v2/presentation/providers/conversation_provider.dart

# 预期: 都应该是
# final database = ref.watch(appDatabaseRequiredProvider);
```

---

## 🔍 组件快速索引

### 核心协调器位置

| 组件 | 文件路径 |
|------|---------|
| **ImModuleManager** | `data/coordinators/im_module_manager.dart` |
| **DataSyncOrchestrator** | `data/coordinators/data_sync_orchestrator.dart` |
| **SendCoordinator** | `data/coordinators/send_coordinator.dart` |
| **ReceiveCoordinator** | `data/coordinators/receive_coordinator.dart` |

### 核心 Provider 位置

| Provider | 文件路径 |
|----------|---------|
| **imModuleManagerProvider** | `presentation/providers/im_module_provider.dart:79` |
| **appDatabaseProvider** | `presentation/providers/conversation_provider.dart:84` |
| **connectionProvider** | `presentation/providers/connection_provider.dart:98` |
| **imSessionProvider** | `presentation/providers/im_session_provider.dart` |

### 数据库相关位置

| 组件 | 文件路径 |
|------|---------|
| **AppDatabase** | `data/database/app_database.dart` |
| **PersistenceQueue** | `data/persistence/persistence_queue.dart` |
| **所有 DAO** | `data/database/daos/*.dart` |

---

## 🔗 依赖关系速查

### 正确的依赖方向

```
✅ 正确:
UI → Presentation (Providers) → Domain (UseCases) → Data (Repositories) → Core (工具)

✅ 正确:
Presentation Providers → ImModuleManager → 组件 (EventBus, Database, Connection)

❌ 错误:
Data → Presentation
Domain → Data 或 Presentation
Core → 任何 feature 层
```

### Provider 依赖层次

```
UI Pages/Widgets
  ↓
Business Providers (conversationProvider, messagesProvider)
  ↓
UseCase Providers (sendMessageUseCaseProvider)
  ↓
Repository Providers (messageRepositoryProvider)
  ↓
DAO Providers (messagesDaoProvider)
  ↓
Core Providers (appDatabaseProvider, imModuleManagerProvider)
  ↓
ImModuleManager
```

---

## 🚧 待办事项汇总

### 高优先级（必须完成）

| 任务 | 所属层 | 检查命令 |
|------|--------|---------|
| **验证数据库单例** | Data | 测试多次登录 |
| **验证响应式流程** | Presentation | 测试 Auth 登录 |
| **验证 Debug 保护** | Presentation | 测试登录后 Debug 横幅 |
| **ImEnvironment 清理** | Core | 检查 cleanup() 调用 |

### 中优先级（推荐完成）

| 任务 | 所属层 | 说明 |
|------|--------|------|
| **清理未使用 UseCase** | Domain | 删除未使用的用例 |
| **Provider 循环依赖检查** | Presentation | 分析依赖图 |
| **数据库性能优化** | Data | 添加索引，优化查询 |
| **补充单元测试** | 所有层 | 提升测试覆盖率 |

### 低优先级（可选）

| 任务 | 所属层 | 说明 |
|------|--------|------|
| **优化 UI 组件** | Presentation | 提取公共组件 |
| **补充文档** | 所有层 | 添加注释和示例 |
| **性能优化** | Presentation | 减少 Provider rebuild |

---

## 🔧 常用检查命令

### 1. 查找特定组件的所有使用

```bash
# 查找 ImModuleManager 的所有使用
grep -r "imModuleManagerProvider\|ImModuleManager" lib/features/im_v2 --include="*.dart" | grep -v ".g.dart"
```

### 2. 检查 Provider 命名一致性

```bash
# 列出所有 Provider 定义
grep -r "final.*Provider = " lib/features/im_v2/presentation/providers --include="*.dart"
```

### 3. 查找可能的内存泄漏

```bash
# 查找 StateNotifier 但没有 dispose 的
grep -r "StateNotifier" lib/features/im_v2/presentation --include="*.dart" -A 20 | grep -B 20 "dispose"
```

### 4. 检查死代码

```bash
# 查找 @deprecated 注释
grep -r "@deprecated" lib/features/im_v2 --include="*.dart"

# 查找 TODO 和 FIXME
grep -r "TODO\|FIXME" lib/features/im_v2 --include="*.dart"
```

### 5. 分析文件大小

```bash
# 查找超过 500 行的大文件
find lib/features/im_v2 -name "*.dart" -exec wc -l {} \; | awk '$1 > 500' | sort -rn
```

---

## 📊 统计数据

### 快速统计命令

```bash
# 统计各层文件数
echo "Core: $(find lib/features/im_v2/core -name "*.dart" | wc -l)"
echo "Data: $(find lib/features/im_v2/data -name "*.dart" | wc -l)"
echo "Domain: $(find lib/features/im_v2/domain -name "*.dart" | wc -l)"
echo "Presentation: $(find lib/features/im_v2/presentation -name "*.dart" | wc -l)"

# 统计总代码行数（不含生成文件）
find lib/features/im_v2 -name "*.dart" ! -name "*.g.dart" -exec wc -l {} \; | awk '{sum+=$1} END {print "Total lines:", sum}'

# 统计 Provider 数量
grep -r "final.*Provider = " lib/features/im_v2/presentation/providers --include="*.dart" | wc -l
```

---

## ❓ 常见问题速查

### Q1: 如何验证数据库是否只创建一次？

**检查代码**:
```bash
grep "AppDatabase(" lib/features/im_v2/presentation/providers/im_module_provider.dart
```

**测试方法**:
1. 登录用户 A
2. 记录数据库 hashCode（日志）
3. 登出
4. 登录用户 B
5. 验证新数据库 hashCode 不同
6. 同一用户重新登录，hashCode 应该与步骤 2 相同

---

### Q2: 如何检查是否有循环依赖？

**工具方法**:
```bash
# 使用 Dart 分析器
flutter pub run dependency_validator

# 或手动分析
# 1. 列出所有 Provider
grep -r "final.*Provider = " lib/features/im_v2/presentation/providers --include="*.dart" > providers.txt

# 2. 对每个 Provider，检查它依赖的其他 Provider
# 3. 绘制依赖图，查找环路
```

---

### Q3: 如何找到某个功能的所有相关文件？

**示例：找到消息发送相关的所有文件**

```bash
# 1. 从 UseCase 开始
grep -r "sendMessage" lib/features/im_v2/domain/usecases --include="*.dart"

# 2. 找 Repository 接口
grep -r "sendMessage" lib/features/im_v2/domain/repositories --include="*.dart"

# 3. 找 Repository 实现
grep -r "sendMessage" lib/features/im_v2/data/repositories --include="*.dart"

# 4. 找 Provider
grep -r "sendMessage" lib/features/im_v2/presentation/providers --include="*.dart"

# 5. 找 UI 调用
grep -r "sendMessage" lib/features/im_v2/presentation/pages --include="*.dart"
```

---

### Q4: 如何确认 Phase R27 是否正确实施？

**5 步验证**:

```bash
# Step 1: 检查 Auth 状态监听
grep "ref.listen.*authProvider" lib/features/im_v2/presentation/providers/im_module_provider.dart
# 预期: 找到监听代码

# Step 2: 检查数据库来源
grep "manager.database" lib/features/im_v2/presentation/providers/conversation_provider.dart
# 预期: return manager.database

# Step 3: 检查是否删除了 im_auto_login_provider.dart
ls lib/features/im_v2/presentation/providers/im_auto_login_provider.dart
# 预期: No such file

# Step 4: 检查 connection_provider 保护
grep "alreadyInitialized" lib/features/im_v2/presentation/providers/connection_provider.dart
# 预期: 找到状态检查

# Step 5: 检查 Auth 是否清理了 IM 命令
grep "_connectIm\|moduleManager" lib/features/auth/presentation/providers/auth_provider.dart
# 预期: 应该为空（已删除）
```

---

## 📁 文档导航

| 文档 | 适用场景 |
|------|---------|
| **[总览](./im_v2_architecture_checklist.md)** | 了解整体架构和分层 |
| **[Core 层](./im_v2_checklist_core.md)** | 检查工具类和基础设施 |
| **[Data 层](./im_v2_checklist_data.md)** | 检查数据访问和协调器 |
| **[Domain 层](./im_v2_checklist_domain.md)** | 检查业务逻辑和接口 |
| **[Presentation 层](./im_v2_checklist_presentation.md)** | 检查 Provider 和 UI |
| **[底层依赖分析](./im_v2_bottom_layer_dependency_analysis.md)** | 检查 IM 对 Core/Shared 的依赖 |
| **[快速参考](./im_v2_checklist_quick_reference.md)** | 快速查找和验证（本文档） |

---

## 🎯 检查流程建议

### 方案 A: 全面检查（2-3 小时）

1. 阅读总览文档 (15 分钟)
2. 按层检查 Core → Data → Domain → Presentation (每层 30 分钟)
3. 执行所有验证命令 (30 分钟)
4. 更新待办事项清单 (15 分钟)

### 方案 B: Phase R27 重点检查（30 分钟）

1. 执行 [Phase R27 关键检查点](#phase-r27-关键检查点) 的 5 个验证
2. 测试登录/登出流程
3. 检查日志输出
4. 更新待办事项

### 方案 C: 特定功能检查（15 分钟）

1. 使用 [组件快速索引](#组件快速索引) 找到相关文件
2. 使用 grep 命令查找所有使用
3. 检查依赖关系
4. 验证功能正常

---

**最后更新**: 2026-01-08
**维护**: 随重构进度实时更新
