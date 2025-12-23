# AriseEdx 项目状态

> 更新时间: 2025-12-23
> 目的: 项目概况与文档导航

---

## 项目概况

| 指标 | 数值 |
|------|------|
| Dart 文件数 | 536 |
| 核心模块 | auth, home, im_v2, messages, profile, schedule, workspace |
| 技术栈 | Flutter 3.30 + Dart 3.8 + Riverpod + Drift + whixp |
| 架构 | Clean Architecture (Domain/Data/Presentation) |

---

## 文档导航

### 功能状态
- **[FEATURE_STATUS.md](./FEATURE_STATUS.md)** - 完整的功能清单、完成度、下一步建议

### 变更管理
- **[openspec/PRIORITY.md](../openspec/PRIORITY.md)** - 当前优先级排序
- **[openspec/ROADMAP.md](../openspec/ROADMAP.md)** - Post-MVP 功能规划
- **[openspec/changes/](../openspec/changes/)** - 活跃变更提案

### 知识库
| 分类 | 位置 | 说明 |
|------|------|------|
| 架构 | `docs/knowledge/architecture/` | 项目架构、认证、HTTP |
| IM 模块 | `docs/knowledge/modules/im/` | IM 架构、JID 规范 |
| 开发指南 | `docs/knowledge/guides/` | 开发规范、Figma 索引 |
| 测试 | `docs/knowledge/testing/` | 测试结构、UI 测试 |
| API | `docs/knowledge/api/` | API 参考 |

### 设计文档归档
已完成功能的设计文档归档在 `openspec/archive/`：
- MAM 同步设计
- 乐观媒体上传设计
- 消息搜索优化设计

---

## 代码结构

```
lib/features/im_v2/
├── core/           # 核心工具
├── data/           # 数据层
├── domain/         # 领域层
└── presentation/   # 表现层
```

详细结构见 [IM_ARCHITECTURE.md](./knowledge/modules/im/IM_ARCHITECTURE.md)

---

**注意**: 功能详情、完成度、待办事项请查看 [FEATURE_STATUS.md](./FEATURE_STATUS.md)
