## MODIFIED Requirements

### Requirement: Clean Architecture Compliance

IM v2 模块 SHALL 严格遵循 Clean Architecture 分层规范。

依赖方向：
- Presentation → Domain → Data → Core
- 下层禁止依赖上层

#### Scenario: Core 层无业务依赖
- **WHEN** 检查 Core 层代码导入
- **THEN** 不存在对 Domain/Data/Presentation 层的导入

#### Scenario: Domain 层隔离
- **WHEN** 检查 Domain 层代码导入
- **THEN** 仅允许导入 Core 层和 Dart/Flutter 标准库

---

### Requirement: File Size Limits

单个文件 SHALL 控制在 300 行以内，超过时必须拆分。

#### Scenario: 大文件检测
- **WHEN** 运行代码规模检查
- **THEN** 所有 `.dart` 文件行数 < 300

#### Scenario: 拆分策略
- **WHEN** 文件接近 250 行
- **THEN** 应主动拆分，提取独立职责

---

### Requirement: Database Transaction Safety

涉及多表操作 SHALL 使用事务包装，确保数据一致性。

#### Scenario: 级联删除使用事务
- **WHEN** 删除群组（需同时删除成员记录）
- **THEN** 两个删除操作在同一事务中执行
- **AND** 任一失败则全部回滚

---

### Requirement: JID Normalization

所有 JID 在存储前 SHALL 经过规范化处理（小写化）。

#### Scenario: 存储时规范化
- **WHEN** 保存 JID 到数据库
- **THEN** 使用 `JidHelper.normalizeBareJid()` 处理

#### Scenario: 比较时规范化
- **WHEN** 比较两个 JID
- **THEN** 使用 `JidHelper.equalsBareJid()` 而非 `==`

---

## ADDED Requirements

### Requirement: Group Role Update Tracing

群成员角色更新 SHALL 有完整的日志追踪链路。

#### Scenario: 角色更新日志
- **WHEN** 收到 MUC self-presence（status code 110）
- **THEN** 记录日志：stanza 内容、解析结果、数据库更新结果
- **AND** 可通过日志定位角色不显示问题

---

### Requirement: MAM Sync Optimization

MAM 历史同步 SHALL 避免影响正常消息收发功能。

#### Scenario: 去重检查
- **WHEN** 同步历史消息
- **THEN** 通过 stanzaId 检查是否已存在
- **AND** 跳过重复消息

#### Scenario: 优先级控制
- **WHEN** 同时有实时消息和历史同步
- **THEN** 实时消息优先处理
