# Archive: IM v2 - 架构重构与 UI 重写

> 归档说明: 此变更在 OpenSpec 引入前完成，后期整理归档

## Why

IM v1 存在以下问题需要重构：
1. 单一 ImProvider 过于庞大 (~1,500+ 行)
2. 协议层与业务层耦合
3. UI 组件需要现代化重写
4. 缺乏权限控制机制

## What Changes

### Phase 11: 架构重构
- 拆分 ImProvider 为多个专职 Provider
- 建立 UseCase 层，明确业务边界
- 引入 Pipeline 架构处理消息流
- 分离协议层 (Parser/Processor)

### UI 重写 (双轨开发)
- **UI 轨道**: 使用 Mock 数据独立开发 UI
- **Repository 轨道**: 重构数据访问层
- 6 个核心页面重写
- 集成 flutter_chat_ui 组件库

### 权限控制
- 学生: 只能回复管理员发起的会话
- 教师: 只能和管理员聊天
- 管理员: 可以和任何人聊天
- 群管理: 仅管理员有权限

### 代码目录重组
```
im_v2/
├── core/           # 配置、工具
├── domain/         # Entity, UseCase, Repository接口
├── data/           # Pipeline, Database, Parser, Processor
└── presentation/   # Provider, Page, Widget
```

## Impact

- **新增代码**: ~13,000 行
- **重构代码**: ~6,000 行
- **Affected code**: `lib/features/im_v2/`
- **Breaking changes**: 无 (新目录)

## Completion

- **完成时间**: 2025-11
- **状态**: ✅ 架构重构完成，由 im_v3 (add-im-v3) 继续增强

## Historical Documents

详细文档已归档至 `docs/journey/im-v2/`:
- `analysis/` - 架构分析 (12 files)
- `design/` - 设计方案 (9 files)
- `ui/` - UI 设计 (4 files)
- `IM_DEVELOPMENT_GUIDE.md` - 开发指南 ⭐
