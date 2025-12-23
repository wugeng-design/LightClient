# Capability: 测试质量保障

## Overview

定义项目测试质量标准、覆盖率要求、测试编写规范。

本规格适用于所有代码变更，是质量门禁的基准标准。

**适用范围**: 全项目
**优先级**: P0 (强制执行)
**所有者**: Test Lead
**最后更新**: 2025-12-23

---

## Requirements

### Requirement: 代码覆盖率标准
新增代码 SHALL 达到最低覆盖率要求，分层设定不同标准。

#### Scenario: 核心业务逻辑覆盖率
- **GIVEN** 新增核心业务逻辑代码 (Domain/Data 层)
- **WHEN** 运行 `flutter test --coverage` 并统计覆盖率
- **THEN** Domain 层覆盖率不低于 **90%**
- **AND** Data 层覆盖率不低于 **85%**
- **AND** 覆盖正常流程、边界情况、异常情况

#### Scenario: UI 层覆盖率
- **GIVEN** 新增 UI 代码 (Presentation 层 - Provider, Widget)
- **WHEN** 运行覆盖率检查
- **THEN** Provider 覆盖率不低于 **70%**
- **AND** Widget 测试覆盖关键组件
- **AND** 覆盖状态变化、用户交互

#### Scenario: 工具类覆盖率
- **GIVEN** 新增工具类代码 (Core/Shared 层)
- **WHEN** 运行覆盖率检查
- **THEN** 覆盖率不低于 **85%**
- **AND** 覆盖所有 public 方法
- **AND** 覆盖边界值、异常输入

#### Scenario: 项目整体覆盖率目标
- **GIVEN** 当前覆盖率基线为 14%
- **THEN** 阶段目标如下:
  - **Week 2** (测试基础设施完成): ≥ 60%
  - **Month 4** (核心功能覆盖): ≥ 80%
  - **Month 6** (全面测试体系): ≥ 90%

---

### Requirement: 测试类型完整性
功能实现 SHALL 包含对应的测试类型，遵循测试金字塔原则。

#### Scenario: 业务逻辑需要单元测试
- **GIVEN** 实现新的业务逻辑 (UseCase, Repository, Service 等)
- **WHEN** 提交代码审查
- **THEN** 必须包含单元测试
- **AND** 测试文件命名为 `{源文件名}_test.dart`
- **AND** 测试覆盖正常流程、边界情况、异常情况
- **AND** 使用 Mock 隔离外部依赖 (网络、数据库、XMPP 等)

#### Scenario: UI 组件需要 Widget 测试
- **GIVEN** 实现新的 UI 组件 (StatelessWidget, StatefulWidget)
- **WHEN** 提交代码审查
- **THEN** 必须包含 Widget 测试
- **AND** 测试覆盖组件渲染
- **AND** 测试覆盖用户交互 (tap, scroll, input 等)
- **AND** 测试覆盖状态变化

#### Scenario: 关键流程需要集成测试
- **GIVEN** 实现跨层的关键流程 (如消息接收: XMPP → Processor → DB → UI)
- **WHEN** 提交代码审查
- **THEN** 必须包含集成测试
- **AND** 测试覆盖端到端的完整流程
- **AND** 可使用 Mock 外部依赖 (XMPP 服务器、网络请求)

#### Scenario: E2E 测试覆盖核心用户路径 (可选)
- **GIVEN** 实现核心用户流程 (如登录 → 发消息 → 查看消息)
- **WHEN** 功能稳定后
- **THEN** 应补充 E2E 测试覆盖
- **AND** 使用 Patrol 或 integration_test 框架
- **Note**: E2E 测试为可选，优先级低于单元测试和集成测试

---

### Requirement: 测试命名和组织规范
测试 SHALL 遵循统一的命名和组织规范，便于维护和查找。

#### Scenario: 测试文件命名规范
- **GIVEN** 为源文件 `foo_service.dart` 编写测试
- **WHEN** 创建测试文件
- **THEN** 文件名必须为 `foo_service_test.dart`
- **AND** 位于对应的 `test/` 镜像目录
- **Example**:
  - 源文件: `lib/features/im_v2/domain/usecases/send_message_usecase.dart`
  - 测试文件: `test/features/im_v2/unit/domain/usecases/send_message_usecase_test.dart`

#### Scenario: 测试用例描述规范
- **GIVEN** 编写测试用例
- **WHEN** 定义 `test()` 或 `testWidgets()` 描述
- **THEN** 描述必须使用中文，以 "应该/应当/必须" 开头
- **AND** 清晰说明测试意图和期望结果
- **Example**:
  ```dart
  test('应该在用户未登录时返回错误', () {});
  test('应该在收到新消息时更新未读数', () {});
  testWidgets('应该在点击发送按钮时禁用输入框', (tester) async {});
  ```

#### Scenario: 测试分组规范
- **GIVEN** 一个测试文件包含多个测试用例
- **WHEN** 组织测试结构
- **THEN** 使用 `group()` 按功能分组
- **AND** 分组名称清晰描述测试范围
- **Example**:
  ```dart
  group('SendMessageUseCase', () {
    group('正常流程', () {
      test('应该成功发送文本消息', () {});
      test('应该成功发送图片消息', () {});
    });

    group('异常情况', () {
      test('应该在网络错误时返回失败', () {});
      test('应该在消息为空时返回错误', () {});
    });
  });
  ```

#### Scenario: 测试目录结构
- **GIVEN** 项目源代码目录结构
- **THEN** 测试目录结构应镜像源代码结构
- **AND** 按测试类型分类:
  ```
  test/
  ├── features/im_v2/
  │   ├── unit/              # 单元测试
  │   │   ├── domain/
  │   │   ├── data/
  │   │   └── presentation/
  │   ├── integration/       # 集成测试
  │   └── widget/            # Widget 测试
  ├── helpers/               # 测试辅助工具
  │   ├── test_data_factory.dart
  │   └── mock_*.dart
  └── integration_test/      # E2E 测试 (可选)
  ```

---

### Requirement: CI/CD 集成和质量门禁
代码提交 SHALL 自动触发测试并强制通过，作为合并的前置条件。

#### Scenario: Pull Request 必须通过测试
- **GIVEN** 创建 Pull Request
- **WHEN** CI (GitHub Actions) 运行测试
- **THEN** 所有测试必须通过才能合并
- **AND** 覆盖率不低于基线 (当前: 60%)
- **AND** 无 `@skip` 或 `@ignore` 的测试 (除非有合理说明)
- **AND** PR 页面显示测试结果和覆盖率

#### Scenario: 主分支保护
- **GIVEN** 尝试合并到主分支 (main/master)
- **WHEN** 检查 CI 状态
- **THEN** 测试未通过则无法合并
- **AND** 覆盖率低于门禁则无法合并
- **AND** 显示失败的测试用例和覆盖率差距

#### Scenario: 覆盖率门禁检查
- **GIVEN** 测试运行完成
- **WHEN** 生成覆盖率报告
- **THEN** 如果整体覆盖率低于 60%，CI 构建失败
- **AND** 显示当前覆盖率 vs 门禁要求
- **AND** 显示未覆盖的关键文件

---

### Requirement: Change 归档前测试检查
Change 归档前 SHALL 满足所有测试要求，确保质量可追溯。

#### Scenario: 归档前测试检查清单
- **GIVEN** 准备归档 Change (执行 `openspec archive <change-id>`)
- **THEN** 必须满足以下条件:
  1. 所有测试任务已完成 (`tasks.md` 中标记 `[x]`)
  2. 新增代码覆盖率达标 (见 "代码覆盖率标准")
  3. CI 测试全部通过
  4. 无 `@skip` 或 `@ignore` 的测试 (除非有合理说明)
  5. 手工回归测试通过 (如有手工测试清单)

#### Scenario: 测试不达标时的处理
- **GIVEN** Change 测试不达标
- **WHEN** 尝试归档
- **THEN** 应推迟归档时间
- **AND** 在 `tasks.md` 中补充缺失的测试任务
- **AND** 完成测试任务后再归档

---

### Requirement: 测试数据管理
测试 SHALL 使用隔离的测试数据，不影响生产环境和其他测试。

#### Scenario: 使用测试数据工厂
- **GIVEN** 需要用户数据进行测试
- **WHEN** 调用 `TestDataFactory.createUser()`
- **THEN** 返回可预测的测试数据
- **AND** 数据符合业务规则 (如 JID 格式、必填字段)
- **AND** 数据不连接真实数据库或服务器

#### Scenario: 测试数据清理
- **GIVEN** 测试运行完成
- **WHEN** `tearDown()` 或 `tearDownAll()` 执行
- **THEN** 所有测试数据被清理
- **AND** 不影响其他测试用例
- **AND** 不残留临时文件或数据库记录

#### Scenario: Mock 外部依赖
- **GIVEN** 测试需要外部依赖 (网络、数据库、XMPP 服务器)
- **WHEN** 编写测试
- **THEN** 必须使用 Mock 对象隔离依赖
- **AND** 使用 `mockito`, `fake_async`, `http_mock_adapter` 等工具
- **AND** Mock 行为可预测、可重复

---

### Requirement: IM 模块测试策略 (特殊规定)
IM 模块测试 SHALL 采用务实的分级策略，平衡质量和人力投入。

#### Scenario: Level 1 单元测试 (必须)
- **GIVEN** IM 模块的核心业务逻辑
- **WHEN** 编写测试
- **THEN** 优先编写单元测试，不依赖 XMPP 服务器
- **AND** 覆盖消息状态、会话排序、未读数计算、JID 处理等逻辑
- **AND** 覆盖率 ≥ 70%

#### Scenario: Level 2 Mock 集成测试 (推荐)
- **GIVEN** IM 模块的跨层流程
- **WHEN** 有时间和资源
- **THEN** 补充 Mock 集成测试
- **AND** Mock XMPP 连接，测试消息接收/发送完整流程
- **AND** 可模拟异常场景 (网络错误、超时、重复消息)

#### Scenario: Level 3 手工测试清单 (短期)
- **GIVEN** 真实 XMPP 功能测试成本高 (需搭建测试服务器)
- **WHEN** 发版前需验证 IM 功能
- **THEN** 使用 `docs/testing/IM_MANUAL_TEST.md` 手工测试清单
- **AND** 清单包含核心场景和异常场景
- **AND** 测试结果记录在文档中

#### Scenario: Level 4 真实 XMPP 测试 (长期规划)
- **GIVEN** 有专职 QA 团队和测试环境
- **WHEN** 搭建 XMPP 测试服务器 (ejabberd/Prosody)
- **THEN** 可运行 `test/vendor/whixp/functional/` 下的功能测试
- **Note**: 当前阶段 (人手有限) 暂不实施

---

### Requirement: 测试文档完整性
项目 SHALL 维护完整的测试文档，便于团队协作和知识传递。

#### Scenario: 测试文档目录结构
- **GIVEN** 查看 `docs/testing/` 目录
- **THEN** 应包含以下文档:
  - `TESTING_GUIDE.md` - 测试编写指南 (单元/Widget/集成/E2E)
  - `MOCK_GUIDE.md` - Mock 工具使用指南
  - `IM_MANUAL_TEST.md` - IM 手工测试清单 (短期使用)
- **AND** 文档格式清晰，示例代码可运行

#### Scenario: 测试辅助工具文档
- **GIVEN** 查看 `test/helpers/` 目录
- **THEN** 应包含:
  - `test_data_factory.dart` - 测试数据工厂
  - `mock_*.dart` - Mock 辅助类 (如 `mock_xmpp_connection.dart`)
- **AND** 每个工具类有使用说明注释

---

### Requirement: 性能测试要求 (关键模块)
关键模块 SHALL 包含性能测试，确保性能指标符合要求。

#### Scenario: IM 模块性能基线
- **GIVEN** IM 模块代码变更
- **WHEN** 运行性能测试
- **THEN** 符合以下基线:
  - 消息列表滚动帧率 > 55 FPS (10,000条消息)
  - 会话列表加载时间 < 500ms (1,000个会话)
  - 后台内存占用 < 100MB (长时间运行)
- **AND** 使用 Flutter DevTools 测量

#### Scenario: 性能回归检测
- **GIVEN** 代码重构或优化
- **WHEN** 运行性能测试
- **THEN** 性能不应低于重构前基线
- **AND** 如有性能下降，需说明原因和改进计划

---

## Implementation Notes

### 测试金字塔

```
        E2E (5%)
       集成测试 (25%)
      单元测试 (70%)
```

**原则**:
- 单元测试最多 - 快速、隔离、易维护
- 集成测试适量 - 验证跨层协作
- E2E 测试最少 - 慢、脆弱、成本高

### 测试工具栈

| 工具 | 用途 | 版本 |
|------|------|------|
| flutter_test | 单元测试、Widget 测试 | SDK 内置 |
| mockito | Mock 对象生成 | ^5.4.4 |
| build_runner | Mock 代码生成 | ^2.8.0 |
| fake_async | 时间控制 | ^1.3.1 |
| http_mock_adapter | 网络 Mock | ^0.6.1 |
| patrol | E2E 测试 (可选) | ^3.11.2 |
| integration_test | E2E 测试 SDK | SDK 内置 |
| lcov | 覆盖率报告 | 系统安装 |

### 覆盖率计算

```bash
# 生成覆盖率数据
flutter test --coverage

# 生成 HTML 报告
genhtml coverage/lcov.info -o coverage/html

# 查看报告
open coverage/html/index.html
```

### CI 配置

参考: `.github/workflows/test.yml`

关键步骤:
1. 运行测试: `flutter test`
2. 生成覆盖率: `flutter test --coverage`
3. 上传覆盖率: Codecov / Artifact
4. 门禁检查: 覆盖率 < 60% → 失败

---

## References

- 测试基础设施 Change: `openspec/changes/add-test-infrastructure/`
- 测试团队工作计划: `openspec/TEAM_PLAN.md`
- IM 测试策略讨论: (见上下文对话)

---

**Last Updated**: 2025-12-23
**Owner**: Test Lead
**Status**: Active
