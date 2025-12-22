# IM 架构改进实施任务清单

> 基于 `docs/knowledge/modules/im/IM_ARCHITECTURE.md` v3.0 拆解
>
> **核心原则**: 增量改进，复用现有组件，不推倒重来
>
> **改进重点**: 安全增强、状态聚合、组件增强

---

## 任务总览

```
总计: 5 个新文件 + 2 个修改文件
预计工时: ~12h

Phase 1: 安全增强 (P0) - 6h
Phase 2: 状态聚合 (P1) - 4h
Phase 3: 组件增强 (P2) - 2h
```

---

## Phase 1: 安全增强 (P0, 6h)

### 1.1 统一错误类型 (1.5h)

**目标**: 创建 ImError + ImErrorCode，替代散落的错误处理

| 任务 | 文件 | 说明 | 状态 |
|------|------|------|------|
| 1.1.1 创建 ImErrorCode 枚举 | `core/im_error.dart` | 10+ 错误码定义 | ⬜ |
| 1.1.2 创建 ImError 类 | `core/im_error.dart` | 包含 userMessage 映射 | ⬜ |
| 1.1.3 单元测试 | `test/.../im_error_test.dart` | 测试错误码映射 | ⬜ |

**验收标准**:
- [ ] `ImErrorCode` 包含 connection/sync/message/database 4类错误
- [ ] `ImError.userMessage` 返回用户友好的中文提示
- [ ] 测试覆盖所有错误码

---

### 1.2 错误脱敏过滤 (1.5h)

**目标**: 防止敏感信息泄露到日志和 UI

| 任务 | 文件 | 说明 | 状态 |
|------|------|------|------|
| 1.2.1 创建 ImErrorFilter | `core/im_error_filter.dart` | 敏感信息正则匹配 | ⬜ |
| 1.2.2 实现 sanitize 方法 | `core/im_error_filter.dart` | 过滤 JID/IP/Token/Password | ⬜ |
| 1.2.3 实现 fromException | `core/im_error_filter.dart` | 异常转 ImError | ⬜ |
| 1.2.4 单元测试 | `test/.../im_error_filter_test.dart` | 测试过滤效果 | ⬜ |

**验收标准**:
- [ ] JID (user@domain.com) 被替换为 [REDACTED]
- [ ] IP 地址被替换为 [REDACTED]
- [ ] password=xxx 被替换为 [REDACTED]
- [ ] kDebugMode 下保留 debugMessage

---

### 1.3 数据库加密配置 (3h)

**目标**: 使用 SQLCipher 加密本地数据库

| 任务 | 文件 | 说明 | 状态 |
|------|------|------|------|
| 1.3.1 添加依赖 | `pubspec.yaml` | sqlcipher_flutter_libs | ⬜ |
| 1.3.2 创建密钥管理 | `data/database/encrypted_database_config.dart` | FlutterSecureStorage 存储密钥 | ⬜ |
| 1.3.3 修改 AppDatabase | `data/database/app_database.dart` | 添加 encrypted() 工厂方法 | ⬜ |
| 1.3.4 修改 Provider | `presentation/providers/conversation_provider.dart` | 使用加密数据库 | ⬜ |
| 1.3.5 集成测试 | `test/.../encrypted_database_test.dart` | 测试加密读写 | ⬜ |

**验收标准**:
- [ ] 密钥安全存储在 FlutterSecureStorage
- [ ] 首次启动自动生成 32 字节随机密钥
- [ ] 数据库文件无法直接用 SQLite 工具打开
- [ ] 用户切换时使用不同密钥

---

## Phase 2: 状态聚合 (P1, 4h)

### 2.1 状态聚合 Provider (2h)

**目标**: 创建 ImSessionState，聚合多个底层状态供 UI 使用

| 任务 | 文件 | 说明 | 状态 |
|------|------|------|------|
| 2.1.1 创建 ImSessionState 枚举 | `presentation/providers/im_session_state_provider.dart` | 6 个状态定义 | ⬜ |
| 2.1.2 创建 connectionStateProvider | 同上 | 包装 XmppReconnectManager | ⬜ |
| 2.1.3 创建 syncProgressProvider | 同上 | 包装 DataSyncCoordinator | ⬜ |
| 2.1.4 创建 imSessionStateProvider | 同上 | 聚合计算最终状态 | ⬜ |
| 2.1.5 单元测试 | `test/.../im_session_state_provider_test.dart` | 测试状态聚合逻辑 | ⬜ |

**验收标准**:
- [ ] 状态优先级正确: error > reconnecting > connecting > syncing > ready
- [ ] 任一底层状态变化时，聚合状态自动更新
- [ ] UI 可以通过 `ref.watch(imSessionStateProvider)` 获取状态

---

### 2.2 UI 适配 (2h)

**目标**: 在关键页面使用 ImSessionState 显示正确的状态

| 任务 | 文件 | 说明 | 状态 |
|------|------|------|------|
| 2.2.1 创建 ImConnectionBanner | `presentation/widgets/im_connection_banner.dart` | 连接状态横幅 | ⬜ |
| 2.2.2 修改 ConversationListPage | `presentation/pages/conversation_list_page.dart` | 添加状态横幅 | ⬜ |
| 2.2.3 创建 SyncProgressIndicator | `presentation/widgets/sync_progress_indicator.dart` | 同步进度条 | ⬜ |

**验收标准**:
- [ ] disconnected: 显示"未连接"+ 连接按钮
- [ ] connecting: 显示"正在连接..."
- [ ] syncing: 显示同步进度条
- [ ] ready: 隐藏横幅
- [ ] error: 显示错误信息 + 重试按钮
- [ ] reconnecting: 显示"正在重连..."

---

## Phase 3: 组件增强 (P2, 2h)

### 3.1 DataSyncCoordinator 增强 (可选)

**目标**: 增强分页策略，提高同步可靠性

| 任务 | 文件 | 说明 | 状态 |
|------|------|------|------|
| 3.1.1 添加自适应批次大小 | `data/coordinators/data_sync_coordinator.dart` | 失败时减小批次 | ⬜ |
| 3.1.2 添加重试计数 | 同上 | 连续失败 3 次后抛出错误 | ⬜ |

---

## 依赖关系

```
Phase 1.1 (ImError) ─┐
                     ├──▶ Phase 2.1 (状态聚合) ──▶ Phase 2.2 (UI 适配)
Phase 1.2 (Filter)  ─┤
                     │
Phase 1.3 (加密)     ─┴──▶ 可独立进行
```

---

## 验收检查清单

### Phase 1 完成标准
- [ ] `dart analyze` 无错误
- [ ] ImError 单元测试通过
- [ ] ImErrorFilter 单元测试通过
- [ ] 加密数据库可正常打开读写

### Phase 2 完成标准
- [ ] 状态聚合逻辑正确（所有组合测试）
- [ ] UI 横幅在各状态下显示正确
- [ ] 同步进度条正确显示进度

### 整体完成标准
- [ ] 初始化流程：连接 → 数据库 → 同步 → ready
- [ ] 错误处理：任意步骤失败显示友好提示
- [ ] 重连：断线后自动重连，UI 显示正确
- [ ] 日志：调试模式显示完整日志，生产模式脱敏

---

## 回滚点

| 阶段 | 回滚方法 |
|------|---------|
| Phase 1.3 (加密) | 移除 sqlcipher 依赖，恢复原 AppDatabase |
| Phase 2.1 (状态) | 删除新 Provider，恢复原直接使用 connectionProvider |
| 全部 | git checkout HEAD~n |

---

## 时间估算

| Phase | 任务 | 预计 | 风险 |
|-------|------|------|------|
| 1.1 | ImError | 1.5h | 🟢 低 |
| 1.2 | ImErrorFilter | 1.5h | 🟢 低 |
| 1.3 | 数据库加密 | 3h | 🟡 中 (SQLCipher 平台兼容性) |
| 2.1 | 状态聚合 | 2h | 🟢 低 |
| 2.2 | UI 适配 | 2h | 🟢 低 |
| 3.1 | Sync 增强 | 2h | 🟢 低 |
| **总计** | | **12h** | |

---

**创建时间**: 2025-12-01
**更新时间**: 2025-12-01
**基于文档**: IM_ARCHITECTURE.md v3.0
