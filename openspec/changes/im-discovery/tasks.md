# IM 会话发现 - 前端任务

> 更新: 2025-12-23
> 范围: 纯前端

---

## Phase 1: 群邀请处理 (P0)
- [ ] 群邀请通知接收
- [ ] 邀请接受/拒绝 UI
- [ ] 自动加入配置

## Phase 2: 班级群发现 (P0)
- [ ] classes 接口对接
- [ ] 新班级群创建流程
- [ ] 进入班级通知处理
- [ ] 踢出班级通知处理

## Phase 3: MAM 会话发现 (P1)
- [ ] MAM 查询最近消息
- [ ] 新会话自动创建
- [ ] 会话列表更新

## Phase 4: XMPP 协议管理 (P1)
- [ ] roster 联系人管理
- [ ] subscription 订阅处理
- [ ] bookmark 群组书签同步

## Phase 5: 测试
- [ ] 群邀请流程测试
- [ ] 班级群发现测试
- [ ] MAM 会话发现测试
- [ ] roster/bookmark 同步测试

---

## Dependencies (非我方任务)

| 依赖项 | 负责方 | 状态 |
|--------|--------|------|
| classes 接口 | 后端 | 待确认 |
| XMPP roster | 服务端 | ✅ 已有 |
| XMPP bookmark | 服务端 | ✅ 已有 |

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
