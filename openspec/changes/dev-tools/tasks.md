# 调试开发工具 - 前端任务

> 更新: 2025-12-23
> 范围: 纯前端

---

## Phase 1: 日志 tag 系统 (P2)
- [ ] 日志分类 tag 定义
- [ ] 日志级别控制
- [ ] 日志输出格式化

## Phase 2: log 过滤工具 (P2)
- [ ] 按 tag 过滤
- [ ] 按级别过滤
- [ ] 按时间范围过滤
- [ ] 关键词搜索

## Phase 3: Claude Skill (P2)
- [ ] 创建 im-debugger Skill
- [ ] IM 日志分析能力
- [ ] 连接问题诊断能力
- [ ] 消息丢失定位能力
- [ ] MAM 同步状态检查能力

## Phase 4: 文档
- [ ] 日志 tag 使用文档
- [ ] 过滤工具使用文档
- [ ] Skill 使用指南

---

## Dependencies (非我方任务)

无外部依赖

---

## 测试覆盖 (必须完成才能归档)

> **重要**: 此 Change 归档前必须完成测试任务。

> **状态**: 待补全 - 等待具体实施方案确定后补充详细测试任务。

### 测试任务占位符

- [ ] 补充单元测试
  - 待补全: 具体测试文件和覆盖范围
  - 参考: `docs/testing/TESTING_GUIDE.md`

- [ ] 补充集成测试 (如需要)
  - 待补全: 跨层流程测试

- [ ] 验证覆盖率达标
  - Run: `flutter test --coverage`
  - 参考: `openspec/specs/testing-quality/spec.md`

- [ ] 手工回归测试
  - 待补全: 关键场景清单

### 归档前检查

在执行 `openspec archive <change-id>` 前，必须：
- [ ] ✅ 所有功能任务已完成
- [ ] ✅ 测试任务已补全并完成
- [ ] ✅ 覆盖率达标 (参考 testing-quality spec)
- [ ] ✅ CI 测试通过

**注意**: 开始实施前，根据具体实施方案补充详细测试任务。参考 `im-refactoring/tasks.md` 的 Phase 7。
