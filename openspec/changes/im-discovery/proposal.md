# Change: IM 会话发现

> 范围: 纯前端
> 优先级: P0
> 更新: 2025-12-23

## Why

支持多种方式发现和加入会话，包括群邀请、班级群创建、MAM 历史发现。

## What Changes (前端)

### 会话发现路径
```
├─ classes加人 ──────→ 群邀请处理
├─ classes接口 ──────→ 新班级群创建
├─ MAM ──────────────→ 发现最近消息
└─ roster/subscription/bookmark 管理
```

### 具体任务

**群邀请处理**
- 群邀请通知接收
- 邀请接受/拒绝 UI
- 自动加入配置

**班级群发现**
- classes 接口对接
- 新班级群创建流程
- 进入班级/踢出班级处理

**MAM 会话发现**
- MAM 查询最近消息
- 新会话自动创建
- 会话列表更新

**XMPP 协议管理**
- roster 联系人管理
- subscription 订阅处理
- bookmark 群组书签同步

## Dependencies (后端/其他端)

- [ ] classes 接口（班级成员变更）
- [ ] XMPP roster/bookmark 支持（已有）

## Owner

- **负责人**: Daniel (前端)
