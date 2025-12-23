# IM 生命周期管理 - 前端任务

> 更新: 2025-12-23
> 范围: 纯前端
> Track: A (架构)
> 依赖: im-connectivity, im-refactoring

---

## Phase 1: 前后台切换 (P0)
- [ ] 后台进入检测
- [ ] 前台恢复检测
- [ ] 短时后台快速检测（<30秒）
- [ ] 后台保活策略（iOS/Android 差异）
- [ ] 前台恢复连接触发

## Phase 2: 网络状态处理 (P0)
- [ ] 网络断开检测
- [ ] 网络恢复检测
- [ ] 网络类型切换检测（WiFi↔移动）
- [ ] 断网时标记离线状态
- [ ] 恢复网络时触发重连

## Phase 3: 用户状态处理 (P0)
- [ ] 登录事件 → 建立 IM 连接
- [ ] 登出事件 → 断开 IM 连接
- [ ] 用户切换 → 数据隔离处理

## Phase 4: IM 数据治理 (P1)
- [ ] 用户级数据目录隔离
- [ ] 登出时 IM 数据清理
- [ ] 用户切换时旧数据清理
- [ ] IM 缓存大小限制
- [ ] IM 缓存定期清理

## Phase 5: 测试
- [ ] 前后台切换测试
- [ ] 网络断开/恢复测试
- [ ] 登录/登出数据清理测试
- [ ] 用户切换数据隔离测试
- [ ] 多场景组合测试

---

## 与 im-refactoring UseCase 的对应

| 本 Change 任务 | im-refactoring UseCase |
|---------------|----------------------|
| 前后台切换 | HandleAppLifecycleUseCase |
| 网络状态处理 | HandleNetworkChangeUseCase |
| 用户登录 | ConnectUseCase (已有) |
| 用户登出 | DisconnectUseCase |
| 数据清理 | 新增 CleanupImDataUseCase |

---

## Dependencies (非我方任务)

无外部依赖
