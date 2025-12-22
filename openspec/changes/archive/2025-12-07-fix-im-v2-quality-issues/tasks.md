# Tasks: IM v2 质量问题修复

## 1. P0 - 立即修复（分层 & 数据一致性）

### 1.1 修复 Core → Domain 依赖违反
- [ ] 1.1.1 在 `core/` 创建 `im_event_base.dart`，定义 `IMEvent` 基类
- [ ] 1.1.2 修改 `domain/events/im_event.dart` 继承自 Core 层基类
- [ ] 1.1.3 更新 `core/event_bus.dart` 导入改为 Core 层
- [ ] 1.1.4 运行 `dart analyze` 确保无错误

### 1.2 修复级联删除事务问题
- [ ] 1.2.1 修改 `groups_dao.dart:deleteGroup()` 添加 `transaction()` 包装
- [ ] 1.2.2 编写单元测试验证事务回滚

### 1.3 统一 JID 规范化
- [ ] 1.3.1 修改 `conversation_sync_meta_dao.dart` 使用 `JidHelper.normalizeBareJid()`
- [ ] 1.3.2 修改 `mam_sync_tasks_dao.dart` 使用 `JidHelper.normalizeBareJid()`
- [ ] 1.3.3 全局搜索 `.toLowerCase()` 用于 JID 的地方，统一替换

## 2. P1 - 本周完成（群角色 & 大文件拆分）

### 2.1 审查群成员角色不显示问题
- [ ] 2.1.1 检查服务器返回的 MUC presence stanza 格式
- [ ] 2.1.2 验证 `ParsedPresence.isSelfPresence` 判断逻辑（status code 110）
- [ ] 2.1.3 验证 `mucAffiliation` 解析是否正确（owner/admin/member/none）
- [ ] 2.1.4 检查 `PersistenceQueue.UpdateGroupMyRole` 执行是否成功
- [ ] 2.1.5 检查 `GroupsDao.markGroupJoined()` SQL 是否正确更新 `myRole`
- [ ] 2.1.6 添加日志追踪完整的角色更新链路

### 2.2 拆分 MamSyncManager（819行）
- [ ] 2.2.1 提取 `MamTaskCreator` - 负责创建时间片任务
- [ ] 2.2.2 提取 `MamPageFetcher` - 负责分页请求和响应处理
- [ ] 2.2.3 提取 `MamRetryHandler` - 负责失败重试和退避策略
- [ ] 2.2.4 提取 `MamNetworkMonitor` - 负责网络状态监听
- [ ] 2.2.5 `MamSyncManager` 保留协调职责，组合以上组件
- [ ] 2.2.6 每个文件控制在 200 行以内

### 2.3 拆分 DataSyncCoordinator（615行）
- [ ] 2.3.1 分析当前职责，识别可拆分的逻辑
- [ ] 2.3.2 提取独立的同步处理器
- [ ] 2.3.3 每个文件控制在 200 行以内

## 3. P2 - 下周完成（Presentation 层拆分）

### 3.1 拆分 chat_message_list_mixin（724行）
- [ ] 3.1.1 提取 `MessageScrollMixin` - 滚动相关逻辑
- [ ] 3.1.2 提取 `MessageLoadingMixin` - 分页加载逻辑
- [ ] 3.1.3 提取 `MessageSelectionMixin` - 多选相关逻辑
- [ ] 3.1.4 每个 mixin 控制在 200 行以内

### 3.2 拆分 group_members_page（706行）
- [ ] 3.2.1 提取 `GroupMemberListWidget` - 成员列表 UI
- [ ] 3.2.2 提取 `GroupMemberActionsWidget` - 成员操作 UI
- [ ] 3.2.3 提取 `GroupMemberSearchWidget` - 搜索功能
- [ ] 3.2.4 页面保留组合逻辑，控制在 200 行以内

### 3.3 拆分 usecase_providers（526行）
- [ ] 3.3.1 按功能域拆分为多个 provider 文件
  - `message_usecase_providers.dart`
  - `group_usecase_providers.dart`
  - `contact_usecase_providers.dart`
- [ ] 3.3.2 每个文件控制在 150 行以内

## 4. P3 - 后续优化

### 4.1 评估 JID 对象封装
- [ ] 4.1.1 设计 `Jid` 类型安全封装类
- [ ] 4.1.2 评估迁移工作量
- [ ] 4.1.3 如果工作量可接受，创建单独的 change proposal

### 4.2 评估 AudioMessageSender 合并
- [ ] 4.2.1 分析 `AudioMessageSender` 和 `MediaMessageSender` 代码重复度
- [ ] 4.2.2 设计合并方案
- [ ] 4.2.3 待语音消息 UI 开发时一并实施

### 4.3 优化 MAM 同步逻辑
- [ ] 4.3.1 增加 stanzaId 去重检查
- [ ] 4.3.2 使用消息时间戳范围判断是否需要同步
- [ ] 4.3.3 降低同步优先级，不阻塞实时消息

## 5. 文档更新

- [ ] 5.1 更正 `IM_LAYER_ANALYSIS_DOMAIN.md` 中的错误分析
  - MessageEdited/MessageRetracted 事件已存在
  - CreateGroupUseCase 已完整实现
- [ ] 5.2 更新 `IM_LAYER_ANALYSIS_SUMMARY.md` 移除已确认不存在的问题
