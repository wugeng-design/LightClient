# AriseEdx 项目功能模块梳理文档

> **生成时间**: 2026-04-21  
> **分析目标**: 分析项目已有模块的功能以及模块间的互联关系

---

## 目录

1. [核心模块总览](#1-核心模块总览)
2. [Auth认证模块](#2-auth认证模块)
3. [Shared共享模块](#3-shared共享模块)
4. [IM_v2即时通讯模块](#4-im_v2即时通讯模块)
5. [Home首页模块](#5-home首页模块)
6. [Profile个人中心模块](#6-profile个人中心模块)
7. [Workspace工作台模块](#7-workspace工作台模块)
8. [模块互联关系](#8-模块互联关系)

---

## 1. 核心模块总览

### 1.1 模块职责表

| 模块 | 架构层次 | 核心功能 | 文件数 | 状态 |
|-----|---------|---------|--------|------|
| **Auth模块** | 完整Clean Architecture | 认证基础设施、登录登出、Token管理、权限验证 | ~50 | ✅ 核心完成 |
| **Shared模块** | 完整Clean Architecture | 核心业务数据（User/Course/Class）、共享组件 | ~80 | ✅ 完成 |
| **IM_v2模块** | 完整Clean Architecture | 即时通讯、单聊群聊、消息同步、群组管理 | 470 | ✅ 核心完成 |
| **Home模块** | 仅Presentation层 | 首页UI、课程展示、小节列表 | ~30 | ⏳ UI完成 |
| **Profile模块** | 仅Presentation层 | 个人中心、设置、用户信息 | ~20 | ✅ 完成 |
| **Workspace模块** | 仅Presentation层 | 工作台、资源管理 | ~15 | ⏳ 进行中 |

### 1.2 模块分类说明

| 模块类型 | 说明 | 示例模块 |
|---------|------|---------|
| **完整Clean Architecture模块** | 包含Domain、Data、Presentation三层完整架构 | Auth、IM_v2、Shared |
| **仅Presentation层模块** | 只包含UI层，依赖Shared获取业务数据 | Home、Profile、Workspace |

---

## 2. Auth认证模块

### 2.1 模块定位

Auth模块是项目的认证基础设施，负责用户认证、权限验证、会话管理等核心功能。

### 2.2 核心功能

| 功能 | 说明 |
|-----|------|
| **登录登出** | 用户登录、登出流程 |
| **Token管理** | Token存储、刷新、验证 |
| **会话管理** | AuthSession状态管理 |
| **权限验证** | 路由守卫、权限检查 |
| **协议确认** | 用户协议、隐私政策 |

### 2.3 架构结构

```
auth/
├── domain/                # Domain层
│   ├── entities/
│   │   └── auth_session.dart
│   ├── repositories/
│   │   └── auth_repository.dart
│   └── usecases/
│       ├── login_usecase.dart
│       ├── logout_usecase.dart
│       ├── refresh_token_usecase.dart
│       └── ...
├── data/                  # Data层
│   ├── datasources/
│   │   └── auth_remote_datasource.dart
│   └── repositories/
│       └── auth_repository_impl.dart
└── presentation/          # Presentation层
    ├── pages/
    │   ├── login_page.dart
    │   ├── reset_password_page.dart
    │   └── ...
    └── providers/
        └── auth_provider.dart
```

### 2.4 关键数据流

**认证流程**:
```
Login Page → AuthProvider → LoginUseCase → AuthRepository 
→ AuthRemoteDataSource → /api/auth/login
→ SecureStorage (保存Token) → 更新AuthState
```

**启动流程优化**:
```
启动 → SharedPreferences预初始化
→ 检测新安装 → 清理Keychain
→ 初始化AppSettings
→ 初始化Talker日志
→ 初始化IM模块
→ 启动应用
```

---

## 3. Shared共享模块

### 3.1 模块定位

Shared模块是项目的核心业务数据层，为其他Feature模块提供统一的业务数据和共享组件。

### 3.2 核心功能

| 功能 | 说明 |
|-----|------|
| **用户数据** | User实体、UserRepository接口和实现、UserDataSource |
| **课程数据** | Course实体、CourseRepository接口和实现、CourseDataSource |
| **班级数据** | Class实体、ClassRepository接口和实现、ClassDataSource |
| **共享组件** | UnifiedCourseCard等共享Widget |

### 3.3 核心实体

| 实体 | 说明 |
|-----|------|
| **User** | 用户实体（头像、昵称、角色等） |
| **Course** | 课程实体（课程信息、章节等） |
| **Class** | 班级实体（班级信息、成员等） |
| **Lesson** | 小节实体（小节信息、内容等） |

### 3.4 共享组件

| 组件 | 说明 |
|-----|------|
| **UnifiedCourseCard** | 统一课程卡片组件 |
| **VideoPlayer** | 视频播放器组件 |
| **AvatarWidget** | 头像组件 |
| **AgreementDialog** | 协议弹窗组件 |

### 3.5 架构结构

```
shared/
├── domain/                # Domain层
│   ├── entities/
│   │   ├── user.dart
│   │   ├── course.dart
│   │   ├── class.dart
│   │   └── lesson.dart
│   └── repositories/
│       ├── user_repository.dart
│       ├── course_repository.dart
│       └── ...
├── data/                  # Data层
│   ├── datasources/
│   │   ├── user_datasource.dart
│   │   ├── course_datasource.dart
│   │   └── ...
│   ├── models/
│   │   ├── user_dto.dart
│   │   ├── course_dto.dart
│   │   └── ...
│   └── repositories/
│       ├── user_repository_impl.dart
│       ├── course_repository_impl.dart
│       └── ...
└── presentation/          # Presentation层（共享组件）
    ├── widgets/
    │   ├── common/
    │   ├── content/
    │   ├── media/
    │   └── ...
    └── providers/
        └── shared_providers.dart
```

---

## 4. IM_v2即时通讯模块

### 4.1 模块定位

IM_v2模块是项目最大的模块，提供完整的即时通讯功能，基于XMPP协议实现。

### 4.2 模块规模

IM_v2包含470个文件：

| 子模块 | 文件数 | 职责 |
|---------|--------|------|
| **core/** | 29 | 核心基础设施 |
| **data/** | 195 | 数据层实现 |
| **domain/** | 78 | 领域层 |
| **presentation/** | 168 | 表示层 |

### 4.3 核心功能

#### 4.3.1 连接管理

| 功能 | 说明 | XEP |
|-----|------|-----|
| XMPP连接 | 建立XMPP连接 | - |
| 断线重连 | 指数退避重连策略 | - |
| 心跳检测 | 保持连接活跃 | XEP-0199 |
| Token刷新 | 自动刷新IM Token | - |

#### 4.3.2 消息功能

| 功能 | 说明 | XEP |
|-----|------|-----|
| 文本消息 | 发送/接收文本消息 | - |
| 图片/文件/音视频消息 | 多媒体消息 | - |
| 消息编辑 | 编辑已发送消息 | XEP-0308 |
| 消息撤回 | 撤回已发送消息 | XEP-0424 |
| 消息回复 | 回复特定消息 | XEP-0461 |
| 已读回执 | 消息已读标记 | XEP-0333 |
| 送达回执 | 消息送达标记 | XEP-0184 |

#### 4.3.3 会话管理

| 功能 | 说明 |
|-----|------|
| 会话列表 | 显示所有会话 |
| 未读计数 | 实时更新未读消息数 |
| 置顶会话 | 置顶重要会话 |
| 免打扰设置 | 设置会话免打扰 |

#### 4.3.4 群组功能

| 功能 | 说明 | XEP |
|-----|------|-----|
| 群聊 | 多人群组聊天 | XEP-0045 |
| 群成员管理 | 邀请/移除成员、设置管理员 | XEP-0045 |
| 群信息 | 群名称、头像、描述等 | XEP-0045 |
| 群公告 | 发布群公告 | - |

#### 4.3.5 数据同步

| 功能 | 说明 | XEP |
|-----|------|-----|
| MAM历史同步 | 同步历史消息 | XEP-0313 |
| Bookmarks同步 | 同步群组书签 | XEP-0048 |
| 用户信息同步 | 同步用户头像、昵称等 | - |
| 离线消息 | 自动同步离线消息 | - |

#### 4.3.6 推送通知

| 功能 | 说明 |
|-----|------|
| 离线推送 | APNs/FCM推送 |
| 本地通知 | 前台/后台本地通知 |

### 4.4 关键技术亮点

1. **Offline First 设计**：本地数据库作为唯一数据源
2. **EventBus 事件系统**：跨层事件通信
3. **PersistenceQueue 持久化队列**：串行化数据库操作
4. **MessageJourney 消息追踪**：端到端链路追踪
5. **SendCoordinator 发送协调**：统一管理消息发送流程

### 4.5 架构结构

```
im_v2/
├── core/                  # Core层
│   ├── async/
│   ├── config/
│   │   └── im_config.dart
│   ├── events/
│   │   └── event_bus.dart
│   ├── logging/
│   ├── monitoring/
│   └── utils/
│       └── jid_helper.dart
├── domain/                # Domain层
│   ├── entities/
│   │   ├── im_message.dart
│   │   ├── conversation.dart
│   │   └── group.dart
│   ├── repositories/
│   ├── usecases/
│   │   ├── message/
│   │   ├── conversation/
│   │   └── group/
│   └── events/
├── data/                  # Data层
│   ├── module/
│   │   ├── im_module_manager.dart
│   │   └── send_coordinator.dart
│   ├── features/
│   │   ├── messaging/
│   │   ├── sync/
│   │   ├── groups/
│   │   ├── conversations/
│   │   └── media/
│   ├── protocol/
│   │   ├── parsers/
│   │   ├── processors/
│   │   └── receivers/
│   ├── infrastructure/
│   │   ├── database/
│   │   │   └── app_database.dart
│   │   ├── xmpp/
│   │   │   └── xmpp_connection.dart
│   │   └── storage/
│   │       └── persistence_queue.dart
│   └── repositories/
└── presentation/          # Presentation层
    ├── providers/
    ├── pages/
    ├── widgets/
    └── theme/
```

### 4.6 关键数据流

**消息发送流程**:
```
Chat Page → MessagesProvider → SendMessageUseCase
→ MessageRepository → SendCoordinator
→ [保存本地DB → 上传媒体 → 发送XMPP → 更新状态]
→ EventBus → UI刷新
```

**消息接收流程**:
```
XmppConnection → MessageReceiver
→ MessageParser → MessageProcessor
→ PersistenceQueue → EventBus
→ UI刷新
```

---

## 5. Home首页模块

### 5.1 模块定位

Home模块是项目的首页模块，只包含Presentation层，依赖Shared获取业务数据。

### 5.2 核心功能

| 功能 | 说明 |
|-----|------|
| 显示今日/近期小节列表 | 展示用户的课程安排 |
| 小节卡片 | 展示直播/录播/图文/讨论等不同类型的小节 |
| 跳转到课程详情 | 点击课程跳转到课程详情页 |
| 跳转到小节详情 | 点击小节跳转到小节详情页 |

### 5.3 架构结构

```
home/
└── presentation/
    ├── pages/
    │   ├── home_page.dart
    │   ├── course_detail_page.dart
    │   └── lesson_detail_page.dart
    ├── providers/
    │   └── home_provider.dart
    └── widgets/
        ├── course/
        │   └── course_lesson_item.dart
        ├── lesson/
        │   ├── lesson_card.dart
        │   ├── lesson_video_section.dart
        │   └── ...
        └── ...
```

### 5.4 关键数据流

**课程数据获取**:
```
Home Page → HomeProvider → CourseRepository
→ CourseRemoteDataSource → /api/courses
→ 返回Course实体 → UI展示
```

---

## 6. Profile个人中心模块

### 6.1 模块定位

Profile模块是项目的个人中心模块，只包含Presentation层，依赖Shared获取用户数据。

### 6.2 核心功能

| 功能 | 说明 |
|-----|------|
| 个人资料展示 | 展示用户头像、昵称、签名等 |
| 编辑个人资料 | 修改用户头像、昵称等信息 |
| 学习统计 | 展示学习时长、完成课程等统计数据 |
| 设置中心 | 主题切换、语言设置、通知设置等 |

### 6.3 架构结构

```
profile/
└── presentation/
    ├── pages/
    │   ├── edit_profile_page.dart
    │   ├── feedback_page.dart
    │   ├── about_page.dart
    │   ├── agreement_page.dart
    │   └── more_page.dart
    └── providers/
```

---

## 7. Workspace工作台模块

### 7.1 模块定位

Workspace模块是项目的工作台模块，只包含Presentation层，依赖Shared获取业务数据。

### 7.2 核心功能

| 功能 | 说明 |
|-----|------|
| 工作台首页 | 展示常用功能入口 |
| 资源管理 | 文件上传、下载、预览等 |

---

## 8. 模块互联关系

### 8.1 依赖关系图

```
┌───────────────────────────────────────────────────────┐
│                    Feature Modules                    │
│  ┌────────┐  ┌──────────┐  ┌───────────┐ │
│  │ Home  │  │ Workspace│  │ Profile  │ │
│  │Module │  │  Module  │  │  Module  │ │
│  └────────┘  └──────────┘  └───────────┘ │
└──────────────────────┬──────────────────────────┘
                       │
                       ▼
┌───────────────────────────────────────────────────────┐
│              Shared Domain Layer                   │
│  ┌──────────┐  ┌──────────┐  ┌───────────┐ │
│  │  User    │  │  Course  │  │   Class   │ │
│  │Repository│  │Repository│  │ Repository │ │
│  └──────────┘  └──────────┘  └───────────┘ │
└──────────────────────┬──────────────────────────┘
                       │
                       ▼
┌───────────────────────────────────────────────────────┐
│            Auth Infrastructure                    │
│  ┌──────────┐  ┌──────────┐  ┌───────────┐ │
│  │  Login  │  │  Logout  │  │   Token   │ │
│  │ Service │  │  Service │  │  Manager  │ │
│  └──────────┘  └──────────┘  └───────────┘ │
└───────────────────────────────────────────────────────┘
```

### 8.2 依赖规则

1. **Feature模块 → Shared模块**：获取User/Course/Class等业务数据
2. **Feature模块 → Auth模块**：认证状态检查
3. **Auth模块 → Shared模块**：使用统一User实体
4. **禁止Feature间依赖**：Feature模块之间不直接依赖
5. **禁止循环依赖**：确保架构清晰
6. **Feature不实现数据层**：所有业务数据在Shared实现

### 8.3 通信机制

| 机制 | 说明 | 使用场景 |
|-----|------|---------|
| **Riverpod Provider** | 状态管理 | 页面间状态共享、响应式UI更新 |
| **EventBus** | 事件总线 | 跨层事件通信、模块解耦 |
| **GoRouter** | 路由导航 | 页面跳转、参数传递 |

---

## 附录

### A. 参考文档

- [README.md](../README.md) - 项目概览
- [ARCHITECTURE.md](./knowledge/architecture/ARCHITECTURE.md) - 架构设计
- [IM_v2架构概览](./knowledge/modules/im/ARCHITECTURE_OVERVIEW.md) - IM模块架构

### B. 关键文件索引

| 文件 | 说明 |
|-----|------|
| `lib/features/im_v2/core/config/im_config.dart` | IM配置文件 |
| `lib/features/im_v2/data/module/im_module_manager.dart` | IM模块管理 |
| `lib/shared/shared.dart` | Shared层统一入口 |
| `lib/features/auth/presentation/providers/auth_provider.dart` | Auth状态管理 |

---

**报告完成时间**: 2026-04-21  
**报告版本**: v1.0
