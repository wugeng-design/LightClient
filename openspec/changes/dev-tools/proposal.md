# Change: 调试开发工具

> 范围: 纯前端
> 优先级: P2
> 更新: 2025-12-23

## Why

提供 IM 调试工具，方便开发和问题定位。

## What Changes (前端)

### 功能组成
```
├─ 日志 tag 系统
├─ log 过滤工具
└─ Claude Skill: im-debugger
```

### 具体任务

**日志 tag 系统**
- 日志分类 tag 定义
- 日志级别控制
- 日志输出格式化

**log 过滤工具**
- 按 tag 过滤
- 按级别过滤
- 按时间范围过滤
- 关键词搜索

**Claude Skill: im-debugger**
- IM 日志分析
- 连接问题诊断
- 消息丢失定位
- MAM 同步状态检查

## Dependencies (后端/其他端)

无

## Owner

- **负责人**: Daniel (前端)
