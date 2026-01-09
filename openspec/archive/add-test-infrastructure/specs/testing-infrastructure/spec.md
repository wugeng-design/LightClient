## ADDED Requirements

### Requirement: 测试环境可运行性
测试环境 SHALL 能够成功运行所有测试用例，不存在依赖或配置问题。

#### Scenario: 运行所有测试成功
- **GIVEN** 项目依赖已正确配置
- **WHEN** 执行 `flutter test` 命令
- **THEN** 所有测试用例成功运行
- **AND** 无依赖错误或配置错误

#### Scenario: 依赖路径正确
- **GIVEN** pubspec.yaml 中的本地依赖 (flutter_chat_ui, whixp)
- **WHEN** 执行 `flutter pub get`
- **THEN** 所有本地依赖包正确解析
- **AND** 依赖路径使用相对路径 (`../xxx` 而非 `../../xxx`)

---

### Requirement: CI/CD 自动化测试
代码提交 SHALL 自动触发测试流程，并生成测试报告和覆盖率报告。

#### Scenario: PR 触发自动测试
- **GIVEN** 创建或更新 Pull Request
- **WHEN** GitHub Actions 检测到代码变更
- **THEN** 自动运行完整测试套件
- **AND** 在 PR 页面显示测试结果 (通过/失败)

#### Scenario: 覆盖率门禁检查
- **GIVEN** 测试运行完成
- **WHEN** 生成覆盖率报告
- **THEN** 如果覆盖率低于60%，CI 构建失败
- **AND** 显示明确的错误信息 (当前覆盖率 vs 门禁要求)

#### Scenario: 覆盖率报告生成
- **GIVEN** 测试运行完成
- **WHEN** 生成覆盖率数据
- **THEN** 生成 HTML 格式的可视化报告
- **AND** 报告包含文件级、函数级、行级覆盖率数据
- **AND** 报告可在浏览器中查看

#### Scenario: 主分支保护
- **GIVEN** 尝试合并到主分支 (main/master)
- **WHEN** CI 测试未通过
- **THEN** 无法合并 Pull Request
- **AND** 显示阻塞原因 (测试失败/覆盖率不达标)

---

### Requirement: Mock 工具支持
测试 SHALL 支持使用 Mock 对象隔离外部依赖。

#### Scenario: Mock XMPP 连接
- **GIVEN** 需要测试 IM 消息逻辑，但不连接真实 XMPP 服务器
- **WHEN** 使用 mockito 创建 `MockXmppConnection`
- **THEN** 可模拟连接成功/失败场景
- **AND** 可模拟接收 Stanza、发送 Stanza
- **AND** 可验证方法调用次数和参数

#### Scenario: Mock HTTP 请求
- **GIVEN** 需要测试网络请求逻辑
- **WHEN** 使用 http_mock_adapter 拦截 HTTP 请求
- **THEN** 可返回预定义的响应数据
- **AND** 可模拟网络错误 (超时、404、500 等)
- **AND** 不发送真实网络请求

#### Scenario: Mock 时间流动
- **GIVEN** 需要测试时间相关逻辑 (延迟、定时器、超时)
- **WHEN** 使用 fake_async 控制时间
- **THEN** 可快进任意时长 (秒、分、小时)
- **AND** 可验证定时器、Future.delayed 等行为
- **AND** 测试运行不需要等待真实时间

#### Scenario: Mock 代码生成
- **GIVEN** 需要 Mock 某个接口或类
- **WHEN** 使用 `@GenerateMocks([ClassName])` 注解
- **AND** 运行 `flutter pub run build_runner build`
- **THEN** 自动生成 `MockClassName` 类
- **AND** Mock 类包含所有接口方法

---

### Requirement: 测试编写规范
项目 SHALL 提供清晰的测试编写指南，确保测试质量一致性。

#### Scenario: 查看测试编写指南
- **GIVEN** 开发者需要编写测试
- **WHEN** 访问 `docs/testing/TESTING_GUIDE.md`
- **THEN** 文档包含单元测试、Widget 测试、集成测试、E2E 测试指南
- **AND** 每种测试类型有完整的示例代码
- **AND** 说明测试命名规范和组织结构

#### Scenario: 使用测试数据工厂
- **GIVEN** 需要创建测试用的用户数据
- **WHEN** 调用 `TestDataFactory.createUser(id: '123')`
- **THEN** 返回一个合法的 `User` 对象
- **AND** 可自定义用户属性 (id, name, avatar 等)
- **AND** 数据符合业务规则 (JID 格式、必填字段等)

#### Scenario: 查看 Mock 使用指南
- **GIVEN** 开发者需要使用 Mock 工具
- **WHEN** 访问 `docs/testing/MOCK_GUIDE.md`
- **THEN** 文档包含 mockito、fake_async、http_mock_adapter 示例
- **AND** 示例代码可直接运行
- **AND** 说明常见 Mock 场景和最佳实践

---

### Requirement: E2E 测试框架支持
项目 SHALL 支持端到端自动化测试，覆盖关键用户路径。

#### Scenario: Patrol 框架可用
- **GIVEN** 需要编写 E2E 测试
- **WHEN** 查看 `pubspec.yaml` 和 `patrol.yaml`
- **THEN** Patrol 框架已正确配置
- **AND** `integration_test` SDK 已启用
- **AND** 可运行示例 E2E 测试

#### Scenario: 运行 E2E 测试
- **GIVEN** E2E 测试用例已编写
- **WHEN** 执行 `patrol test` 或 `flutter test integration_test/`
- **THEN** 测试在真实设备或模拟器上运行
- **AND** 可与原生控件交互 (权限弹窗、系统对话框等)
- **AND** 测试结果清晰展示 (通过/失败/截图)

---

### Requirement: IM 测试策略 (务实版)
IM 模块测试 SHALL 采用分级策略，平衡测试质量和人力投入。

#### Scenario: Level 1 单元测试覆盖
- **GIVEN** IM 模块的核心业务逻辑 (消息状态、会话排序、未读数计算等)
- **WHEN** 运行 `flutter test test/features/im_v2/unit/`
- **THEN** 单元测试覆盖率 ≥ 70%
- **AND** 测试不依赖 XMPP 服务器
- **AND** 测试运行时间 < 5 秒

#### Scenario: Level 2 Mock 集成测试 (可选)
- **GIVEN** 需要测试跨层流程 (XMPP Stanza → Processor → Database)
- **WHEN** 使用 Mock XMPP 连接编写集成测试
- **THEN** 可测试完整消息接收/发送流程
- **AND** 可模拟异常场景 (网络错误、超时、重复消息等)
- **AND** 测试可控、可重复、快速运行

#### Scenario: Level 3 手工测试清单 (短期)
- **GIVEN** 真实 XMPP 功能测试搭建成本高 (需要测试服务器)
- **WHEN** 发版前需要验证 IM 功能
- **THEN** 使用 `docs/testing/IM_MANUAL_TEST.md` 清单
- **AND** 清单包含核心场景 (发送/接收消息、群聊、在线状态)
- **AND** 清单包含异常场景 (断网重连、弱网环境)
- **AND** 测试结果记录在文档中

#### Scenario: Level 4 真实 XMPP 测试 (长期规划)
- **GIVEN** 有专职 QA 团队和测试环境
- **WHEN** 搭建 XMPP 测试服务器 (ejabberd/Prosody)
- **THEN** 可运行 `test/vendor/whixp/functional/` 下的功能测试
- **AND** 测试覆盖完整 XMPP 协议 (chat, groupchat, roster, presence 等)
- **Note**: 当前阶段 (人手有限) 暂不实施

---

### Requirement: 测试覆盖率目标
项目 SHALL 逐步提升测试覆盖率，最终达到行业标准。

#### Scenario: 基线覆盖率 (Week 2)
- **GIVEN** 测试基础设施建设完成
- **WHEN** 运行 `flutter test --coverage`
- **THEN** 整体覆盖率 ≥ 60% (从当前 14% 提升)
- **AND** IM 模块单元测试覆盖率 ≥ 70%

#### Scenario: 中期覆盖率目标 (Month 4)
- **GIVEN** 核心功能测试补充完成
- **WHEN** 运行覆盖率检查
- **THEN** 整体覆盖率 ≥ 80%
- **AND** 核心业务逻辑 (Domain/Data 层) 覆盖率 ≥ 90%

#### Scenario: 长期覆盖率目标 (Month 6)
- **GIVEN** 全面测试体系建立
- **WHEN** 运行覆盖率检查
- **THEN** 整体覆盖率 ≥ 90%
- **AND** UI 层 (Presentation) 覆盖率 ≥ 70%
- **AND** E2E 测试覆盖关键用户路径

---

### Requirement: 测试文档完整性
项目 SHALL 维护完整的测试文档，便于团队协作和知识传递。

#### Scenario: 测试文档目录结构
- **GIVEN** 查看 `docs/testing/` 目录
- **THEN** 包含以下文档:
  - `TESTING_GUIDE.md` - 测试编写指南
  - `MOCK_GUIDE.md` - Mock 工具使用指南
  - `IM_MANUAL_TEST.md` - IM 手工测试清单
- **AND** 文档格式清晰，示例代码可运行

#### Scenario: 测试辅助工具文档
- **GIVEN** 查看 `test/helpers/` 目录
- **THEN** 包含测试数据工厂 (`test_data_factory.dart`)
- **AND** 包含 Mock 辅助类 (`mock_*.dart`)
- **AND** 每个工具类有使用说明注释
