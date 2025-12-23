# Change: 测试基础设施建设

> 范围: 测试工程
> 优先级: P0
> 负责人: Test Lead
> 截止: Week 2
> 状态: Planning

## Why

当前测试系统长期无人维护，存在严重问题：

**现状数据**：
- 依赖路径损坏：`pubspec.yaml` 中 `../../flutter_chat_ui` 应为 `../flutter_chat_ui`
- 测试覆盖率：**14%** (16,555行测试 / 117,690行代码)
- 测试文件比：**4.5%** (24个测试文件 / 536个源文件)
- 可运行性：❌ `flutter test` 无法运行（依赖错误）

**行业标准对比**：
- 覆盖率应达到：60-80%
- 测试/代码比应达到：50-70%

**阻塞影响**：
- 所有测试工作被阻塞，无法验证代码质量
- 16个活跃 Changes 均缺少测试任务
- 无 CI/CD 自动化，依赖人工测试

## What Changes

### 1. 紧急修复 (Day 1-2)

**阻塞问题解决**：
- 修复 `pubspec.yaml:42-44` 依赖路径
- 验证现有24个测试可运行
- 修复失败的测试用例

### 2. 测试工具链搭建 (Day 3-8)

**CI/CD 自动化**：
- GitHub Actions 工作流配置
- 覆盖率报告生成 (lcov + HTML)
- 覆盖率门禁设置 (基线: 60%)

**Mock 工具引入**：
- mockito + build_runner (Mock 对象生成)
- fake_async (时间控制)
- http_mock_adapter (网络 Mock)

**E2E 测试框架**：
- 启用 patrol 框架（已有但注释）
- 配置 integration_test

### 3. 测试规范建立 (Day 9-10)

**文档体系**：
- `docs/testing/TESTING_GUIDE.md` - 测试编写指南
- `docs/testing/MOCK_GUIDE.md` - Mock 使用示例
- `docs/testing/IM_MANUAL_TEST.md` - IM 手工测试清单

**测试辅助工具**：
- `test/helpers/test_data_factory.dart` - 测试数据生成器
- `test/helpers/mock_*.dart` - Mock 辅助类

### 4. IM 测试策略 (务实版)

**基于人力有限的现实考虑**，IM 测试采用分级策略：

- **Level 1 (必须做)**: 单元测试
  - 不需要 XMPP 服务器
  - 补充5个核心单元测试文件
  - 覆盖业务逻辑、状态管理

- **Level 2 (推荐做)**: Mock 集成测试
  - Mock XMPP 连接
  - 测试消息收发流程
  - 可选，Week 2 完成

- **Level 3 (暂不做)**: 真实 XMPP 功能测试
  - 需要搭建测试服务器 (4周成本)
  - 维护成本高，性价比低
  - 改用手工测试清单替代

## Impact

### Affected Specs
- **NEW**: `testing-infrastructure` - 测试基础设施规格
- **NEW**: `testing-quality` - 测试质量标准 (项目级规格)

### Affected Code
- `pubspec.yaml` - 修复依赖路径，添加测试工具依赖
- `.github/workflows/test.yml` - 新增 CI 配置
- `docs/testing/` - 新增测试文档目录
- `test/helpers/` - 新增测试辅助工具

### Affected Changes
影响所有16个活跃 Changes，需要补充测试任务：
- `im-refactoring` (0/41 tasks) - 补充8个测试任务
- `im-lifecycle` (0/23 tasks) - 补充5个测试任务
- `im-connectivity` (0/23 tasks) - 补充5个测试任务
- 其他13个 Changes - 各补充3-5个测试任务

### Breaking Changes
无

## Success Criteria

**Phase 1 验收** (Week 1):
- [ ] ✅ `flutter test` 命令可成功运行所有测试
- [ ] ✅ 所有24个现有测试通过
- [ ] ✅ CI/CD 流水线配置完成

**Phase 2 验收** (Week 2):
- [ ] ✅ 覆盖率报告自动生成 (HTML 可视化)
- [ ] ✅ Mock 工具可正常使用
- [ ] ✅ 测试文档体系完善
- [ ] ✅ IM 核心单元测试补充完成 (5个文件)

**最终目标**:
- 测试覆盖率基线: **60%** (从14%提升)
- 测试可运行性: **100%**
- CI 自动化: **PR 自动测试**

## Estimated Effort

- **总工时**: 80 人时
- **工期**: 2周 (1人全职)
- **复杂度**: 中
- **风险**: 低

## Dependencies

**前置依赖**: 无，可立即开始

**后续依赖**:
- 本 Change 完成后，其他 Changes 才能补充测试任务
- 测试基础设施是后续测试工作的前提

## Rollback Plan

如遇阻塞问题，可回退策略：
1. 依赖修复失败 → 使用 dependency_overrides 临时绕过
2. CI 配置复杂 → 先手工运行测试，CI 后续补充
3. Mock 工具学习成本高 → 先写基础单元测试，Mock 可选

## Notes

**IM 测试策略说明**：
基于"人手有限"的现实，IM 测试不追求完美的真实 XMPP 服务器测试环境（需要4周搭建+持续维护），而是采用"单元测试 + Mock 集成测试 + 手工测试清单"的务实方案，性价比更高。

**参考文档**：
- 测试团队工作计划: `openspec/TEAM_PLAN.md`
- IM 测试难度评估: (见上下文对话)
