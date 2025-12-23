# Project Context

## Purpose

AriseEdx - 教育平台 Flutter 应用，为学生和教师提供课程学习、即时通讯、班级管理等功能。

**核心目标:**
- 独立开发者友好：AI 辅助但保持开发者掌控力
- 代码规模可控：遵循 300 行/文件红线
- 架构清晰：Clean Architecture 三层分离

## Tech Stack

- **框架**: Flutter 3.30 + Dart 3.8
- **状态管理**: Riverpod 2.6+
- **数据库**: Drift (SQLite)
- **即时通讯**: whixp (XMPP Native) + Strophe.js (Web)
- **路由**: GoRouter 14.6+
- **网络**: Dio
- **存储**: flutter_secure_storage + shared_preferences

## Project Conventions

### Code Style

- **文件命名**: 小写 + 下划线 (`user_profile.dart`)
- **类命名**: 大驼峰 (`UserProfile`)
- **变量命名**: 小驼峰 (`userName`)
- **布尔值前缀**: `is`, `has`, `can`
- **私有成员**: 下划线前缀 (`_privateField`)

### Architecture Patterns

**Clean Architecture 三层:**
```
Presentation (Pages/Widgets/Providers)
    ↓
Domain (Entities/UseCases/Repository Interfaces)
    ↓
Data (Repository Impl/DataSources/Models)
```

**依赖规则:**
- 外层依赖内层，内层不依赖外层
- Feature 模块之间不直接依赖
- 通过 Shared 模块共享数据

**模块职责:**
- `Auth`: 认证基础设施 (完整 Clean Architecture)
- `Shared`: 共享业务数据 (User/Course/Class)
- `Feature`: UI 展示层 (仅 Presentation)

### Testing Strategy

- **单元测试**: Domain 层 UseCase、Entity
- **Widget 测试**: Presentation 层组件
- **集成测试**: 跨层功能流程
- **覆盖率目标**: 核心业务 >90%

### Git Workflow

- **分支策略**:
  - `main`: 生产环境
  - `develop`: 开发分支
  - `feature/xxx`: 功能分支
  - `fix/xxx`: Bug 修复

- **Commit 格式**:
  ```
  <type>(<scope>): <subject>

  Types: feat, fix, docs, style, refactor, test, chore
  ```

## Domain Context

### 用户角色
- **学生**: 学习课程、查看资料、参与讨论
- **教师**: 发布课程、批改作业、管理班级
- **管理员**: 平台管理、用户管理、全局权限

### IM 权限规则
- 学生不能主动发起聊天，但可回复管理员发起的会话
- 教师只能和管理员聊天
- 管理员可以和任何人聊天
- 群管理只有管理员有权限

### 响应式断点
- 移动端: < 840dp (Tab 导航)
- 桌面端: ≥ 840dp (侧边栏导航)

## Important Constraints

### 规模控制红线 (强制)

| 指标 | 红线 |
|------|------|
| 单文件行数 | < 300 行 |
| 单函数行数 | < 50 行 |
| 单类方法数 | < 15 个 |
| PR 改动文件 | < 10 个 |
| 新增 vs 删除 | < 2:1 |

### 禁止事项
- 不生成超过 300 行的文件而不拆分
- 不跳过文档更新步骤
- 不假设用户已理解，要确认
- 不硬编码可配置的值
- 不遗漏 i18n 和主题适配

## External Dependencies

### 后端 API
- 认证: `/api/auth/*`
- 用户: `/api/users/*`
- 课程: `/api/courses/*`
- 班级: `/api/classes/*`

### XMPP 服务器
- ejabberd 部署
- WebSocket: `ws://domain:5280/ws`
- TCP: `port 5222`

### 设计资源
- Figma 设计稿 (53 页)
- 详见 `openspec/changes/ui-review/reference/FIGMA_PAGE_INDEX.md`  todo by hzy
