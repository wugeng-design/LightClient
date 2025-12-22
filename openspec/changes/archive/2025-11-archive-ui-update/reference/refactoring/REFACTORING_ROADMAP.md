# UI重构技术实施路线图

> **创建时间**: 2025-11-19
> **当前分支**: `feature/im-v2`
> **状态**: ✅ Phase 5 已完成 - UI重构完成

---

## 一、项目背景

### 1.1 重构目标

将现有UI从5-Tab结构重构为4-Tab结构，统一数据模型命名，实现完整的首页、工作台、个人中心功能。

### 1.2 核心变更

| 变更项 | 旧 | 新 |
|--------|----|----|
| Tab数量 | 5个 (含Schedule) | 4个 |
| 数据模型 | Course混用 | Class→Course→Chapter→Lesson |
| 导航组件 | TabNavigation | AppBottomNavigationBar |
| 状态管理 | 混合 | 统一Riverpod DI |

### 1.3 约束条件

- IM模块保留入口，不处理内部逻辑
- API层已完成，不需修改
- 需支持i18n国际化
- 需支持暗色主题

---

## 二、模块复用评估

### 2.1 评估图例

| 状态 | 说明 |
|------|------|
| ✅ 复用 | 直接复用，无需修改 |
| ⚠️ 改造 | 复用但需要修改 |
| 🗑️ 删除 | 不复用，将被删除 |
| 🆕 新建 | 需要新创建 |

### 2.2 lib/app/ 模块评估

| 文件/目录 | 状态 | 问题/改造内容 | 技术债 |
|-----------|------|--------------|--------|
| **app.dart** | ✅ 复用 | - | - |
| **initialization.dart** | ✅ 复用 | - | - |
| **splash_screen.dart** | ✅ 复用 | - | - |
| **layout/** | | | |
| ├─ main_layout.dart | ✅ 复用 | - | - |
| ├─ mobile_layout.dart | ⚠️ 改造 | 更新页面引用，集成角色判断 | - |
| └─ desktop_layout.dart | ⚠️ 改造 | 更新页面引用 | - |
| **navigation/** | | | |
| ├─ navigation_constants.dart | ⚠️ 改造 | 5→4 Tab，添加角色判断和Badge | TD-016 |
| ├─ tab_navigation.dart | ⚠️ 改造 | 修复溢出问题 | TD-014 |
| └─ sidebar_navigation.dart | ⚠️ 改造 | 国际化，修复溢出，显示真实用户 | TD-015 |
| **responsive/** | | | |
| └─ responsive_helper.dart | ✅ 复用 | - | - |
| **router/** | | | |
| ├─ app_router.dart | ⚠️ 改造 | 添加新页面路由 | - |
| ├─ route_guards.dart | ✅ 复用 | 有1处TODO | - |
| └─ route_names.dart | ⚠️ 改造 | 添加新路由名称 | - |

### 2.3 lib/core/ 模块评估

| 文件/目录 | 状态 | 问题/改造内容 | 技术债 |
|-----------|------|--------------|--------|
| **core.dart** | ✅ 复用 | 导出文件 | - |
| **error/** | | | |
| ├─ app_error.dart | ✅ 复用 | - | - |
| └─ codes/ | ⚠️ 改造 | 已清理服务器错误 | ✅已完成 |
| **http/** | | | |
| ├─ auth/auth_interceptor.dart | ✅ 复用 | - | - |
| ├─ error/dio_exception_mapper.dart | ✅ 复用 | - | - |
| ├─ http_client.dart | ✅ 复用 | - | - |
| ├─ http_client_factory.dart | ✅ 复用 | - | - |
| └─ network_info.dart | ✅ 复用 | - | - |
| **i18n/** | | | |
| ├─ app_localizations.dart | ⚠️ 改造 | 需要添加新文案 | Phase 0 |
| └─ locale_provider.dart | ✅ 复用 | - | - |
| **logging/** | | | |
| └─ logger.dart | ✅ 复用 | - | - |
| **permissions/** | 🗑️ 删除 | 用 RoleUtils 替代 | Phase 0 |
| **storage/** | | | |
| ├─ app_config_storage.dart | ✅ 复用 | - | - |
| └─ secure_storage_service.dart | ✅ 复用 | - | - |
| **themes/** | | | |
| ├─ core/theme_extension.dart | ✅ 复用 | 课程类型颜色已定义 | - |
| ├─ state/theme_provider.dart | ✅ 复用 | - | - |
| ├─ access/theme_access.dart | ✅ 复用 | - | - |
| ├─ dimensions.dart | ✅ 复用 | - | - |
| ├─ typography.dart | ✅ 复用 | - | - |
| └─ themes.dart | ✅ 复用 | - | - |

### 2.4 lib/features/ 模块评估

| 目录 | 状态 | 问题/改造内容 | 处理时机 |
|------|------|--------------|---------|
| **auth/** | ✅ 复用 | 100%复用，无需修改 | - |
| **course/** | 🗑️ 删除 | 空壳导出文件 | Phase 0 |
| **home/** | 🗑️ 删除 | 被 home 替代 | Phase 5 |
| **home/** | 🆕 新建 | 首页重构 | Phase 2 |
| **messages/** | ✅ 复用 | 消息列表入口 | - |
| **profile/** | 🗑️ 删除 | 被 profile 替代 | Phase 5 |
| **profile/** | 🆕 新建 | 个人中心重构 | Phase 4 |
| **schedule/** | 🗑️ 删除 | 不再需要 | Phase 5 |
| **workspace/** | ⚠️ 改造 | 在现有占位基础上开发 | Phase 3 |

### 2.5 lib/shared/ 模块评估

| 文件/目录 | 状态 | 问题/改造内容 | 技术债 |
|-----------|------|--------------|--------|
| **shared.dart** | ✅ 复用 | 导出文件 | - |
| **data/** | | | |
| ├─ models/ | ✅ 复用 | API响应模型 | - |
| ├─ repositories/ | ✅ 复用 | 数据层实现 | - |
| └─ datasources/ | ✅ 复用 | 数据源实现 | - |
| **di/** | | | |
| └─ shared_dependency_injection.dart | ✅ 复用 | - | - |
| **domain/** | | | |
| ├─ entities/ | ✅ 复用 | Lesson, Course, Class等 | - |
| ├─ enums/ | ✅ 复用 | LessonType等 | - |
| └─ repositories/ | ✅ 复用 | Repository接口 | - |
| **providers/** | ✅ 复用 | - | - |
| **widgets/** | | | |
| ├─ lesson/ | ⚠️ 改造 | 统一LessonType枚举 | TD-013 |
| ├─ navigation/ | ✅ 复用 | - | - |
| ├─ form/ | 🆕 新建 | 表单组件 | TD-002,003 |
| └─ common/ | ⚠️ 改造 | 可能需要添加新组件 | TD-004 |

### 2.6 需要新建的文件

| 文件路径 | 用途 | 创建时机 |
|----------|------|---------|
| lib/shared/utils/role_utils.dart | 角色判断工具 | Phase 1 |
| lib/core/config/app_config.dart | 应用配置类（限制值） | Phase 1 |
| lib/features/home/* | 首页模块 | Phase 2 |
| lib/features/workspace/* | 工作台模块 | Phase 3 |
| lib/features/profile/* | 个人中心模块 | Phase 4 |

### 2.7 统计汇总

| 状态 | 数量 | 说明 |
|------|------|------|
| ✅ 复用 | 35+ | 直接复用 |
| ⚠️ 改造 | 12 | 需要修改 |
| 🗑️ 删除 | 5 | 将被删除 |
| 🆕 新建 | 5+ | 需要创建 |

---

## 三、总体架构

### 3.1 目录结构规划

```
lib/
├── app/
│   ├── navigation/
│   │   ├── navigation_constants.dart     # 更新为4个Tab
│   │   └── navigation_v2.dart            # [新] 新导航逻辑
│   └── layout/
│       ├── mobile_layout.dart            # 保留
│       └── mobile_layout_v2.dart         # [新] 使用新导航
│
├── features/
│   ├── home/                          # [新] 首页重构
│   │   ├── di/
│   │   │   └── home_dependency_injection.dart
│   │   ├── domain/
│   │   │   └── entities/
│   │   ├── presentation/
│   │   │   ├── providers/
│   │   │   │   └── home_provider.dart
│   │   │   ├── pages/
│   │   │   │   ├── home_page.dart
│   │   │   │   ├── lesson_detail_page.dart
│   │   │   │   └── course_detail_page.dart
│   │   │   └── widgets/
│   │   └── README.md
│   │
│   ├── workspace/                        # [新] 工作台/学习
│   │   ├── di/
│   │   ├── presentation/
│   │   │   ├── providers/
│   │   │   ├── pages/
│   │   │   │   ├── workspace_page.dart
│   │   │   │   ├── class_selector_page.dart
│   │   │   │   ├── course_list_page.dart
│   │   │   │   ├── create_homework_page.dart
│   │   │   │   └── homework_list_page.dart
│   │   │   └── widgets/
│   │   └── README.md
│   │
│   ├── profile/                       # [新] 个人中心重构
│   │   ├── di/
│   │   ├── presentation/
│   │   │   ├── providers/
│   │   │   ├── pages/
│   │   │   │   ├── profile_page.dart
│   │   │   │   └── feedback_page.dart
│   │   │   └── widgets/
│   │   └── README.md
│   │
│   ├── auth/                             # 保留现有
│   ├── messages/                         # 保留现有 (IM入口)
│   ├── home/                             # [待删除] Phase 5
│   ├── profile/                          # [待删除] Phase 5
│   └── schedule/                         # [待删除] Phase 5
│
└── shared/
    ├── widgets/
    │   ├── lesson/                       # [已完成] 重命名自course
    │   ├── navigation/
    │   ├── form/                         # [新] 表单组件
    │   └── common/
    └── di/
        └── shared_dependency_injection.dart
```

### 3.2 实现方式

**决定**: 不使用 Feature Flag，直接清理旧代码，使用新实现。

---

## 三、实施阶段

### Phase 0: 准备工作 (1天)

**目标**: 清理旧代码，完善基础设施

| 任务 | 状态 | 产出 |
|------|------|------|
| 0.1 创建 app_config.dart | ⬜ | `lib/core/config/app_config.dart` |
| 0.2 创建 home 目录结构 | ⬜ | `lib/features/home/` |
| 0.3 创建 workspace 目录结构 | ⬜ | `lib/features/workspace/` |
| 0.4 创建 profile 目录结构 | ⬜ | `lib/features/profile/` |
| 0.5 添加各模块 README.md | ⬜ | 模块说明文档 |
| 0.6 扩展 i18n 文案 | ⬜ | `app_localizations.dart` 新增文案 |
| 0.7 验证 Theme 颜色 | ⬜ | 确认课程类型颜色可用 |
| 0.8 清理 core 模块 | ⬜ | 删除无用代码，规范日志 |

**i18n 新增文案清单**:
```dart
// 导航Tab
String get tabStudy => ...;  // "学习" / "Study" (学生看到)

// 课程类型
String get lessonTypeLive => ...;        // "直播课"
String get lessonTypeVideo => ...;       // "录播课"
String get lessonTypeText => ...;        // "图文课"
String get lessonTypeDiscussion => ...; // "讨论课"
String get lessonTypeAssignment => ...; // "作业"

// 角色相关
String get roleTeacher => ...;          // "老师"
String get roleStudent => ...;          // "学生"

// 工作台
String get workspaceEmpty => ...;       // "暂无功能"
String get workspaceClassOverview => ...;  // "班级总览"
String get workspaceStudentDetail => ...;  // "学员详情"
String get workspaceNewHomework => ...;    // "新建作业"
String get workspaceMyHomework => ...;     // "我的作业"

// 状态文案
String get lessonStatusNotStarted => ...; // "未开始"
String get lessonStatusInProgress => ...; // "进行中"
String get lessonStatusCompleted => ...;  // "已完成"
```

**Theme 验证清单**:
- [x] courseLive - 直播课颜色 (#166FFF)
- [x] courseRecorded - 录播课颜色 (#00B65E)
- [x] courseArticle - 图文课颜色 (#E39F00)
- [x] courseDiscussion - 讨论课颜色 (#FD5D60)
- [ ] 暗色主题测试

**Phase 0 清理清单**:
```
立即删除:
□ lib/core/permissions/ (整个目录) - 用 RoleUtils 替代
  - permission_utils.dart
  - permission_widget.dart
  - permission_examples.dart
□ lib/features/course/ (整个目录) - 空壳导出文件

保留使用:
✓ lib/features/workspace/ - 占位页面，在此基础上开发
✓ lib/core/logging/logger.dart - 日志系统

规范项:
✓ 无 print() 调用 - 已全部使用 Logger
□ 确认 Logger 使用规范:
  - Logger.debug() - 调试信息
  - Logger.info() - 重要信息
  - Logger.warning() - 警告
  - Logger.error() - 错误
  - Logger.fatal() - 严重错误

已清理:
✓ server_error_codes.dart - 清空
✓ client_error_codes.dart - 注释未使用
✓ error_messages.dart - 移除服务器错误映射

Phase 5 待删除 (见 Phase 5):
□ lib/features/home/
□ lib/features/profile/
□ lib/features/schedule/
```

**验收标准**:
- [ ] 新目录结构创建完成
- [ ] app_config.dart 配置类创建完成
- [ ] i18n 新文案添加完成
- [ ] Theme 颜色验证通过
- [ ] permissions 目录已删除
- [ ] 无 print() 调用，统一使用 Logger

---

### Phase 1: 导航骨架 (1天)

**目标**: 建立新的4-Tab导航框架

| 任务 | 状态 | 依赖 | 产出 |
|------|------|------|------|
| 1.1 更新 NavigationConstants | ⬜ | 0.* | 4个Tab定义 + 角色判断 |
| 1.2 实现 RoleUtils | ⬜ | 0.* | `lib/shared/utils/role_utils.dart` |
| 1.3 更新 MobileLayout | ⬜ | 1.1, 1.2 | 4-Tab底部导航 + Badge预留 |
| 1.4 更新 DesktopLayout | ⬜ | 1.1, 1.2 | 4项侧边栏 + Badge预留 |
| 1.5 添加消息 Badge 占位 | ⬜ | 1.3, 1.4 | Badge预留接口，后续由IM传入 |
| 1.6 测试导航和角色切换 | ⬜ | 1.5 | 测试报告 |

**NavigationConstants 更新计划**:
```dart
// 旧: 5 个 Tab
static const List<Widget> pages = [
  HomePage(), SchedulePage(), WorkspacePage(), MessagesPage(), ProfilePage()
];

// 新: 4 个 Tab
static List<Widget> getPages(bool isTeacher) => [
  HomePage(),
  MessagesPage(),  // 保留现有
  isTeacher ? WorkspacePage() : StudyPage(),  // 角色判断
  ProfilePage(),
];

// Tab 配置
static List<TabItemData> getTabItems(BuildContext context, bool isTeacher) {
  final l10n = AppLocalizations.of(context);
  return [
    TabItemData(icon: Icons.home_outlined, label: l10n.tabHome),
    TabItemData(icon: Icons.message_outlined, label: l10n.tabMessages, badge: true),
    TabItemData(
      icon: Icons.dashboard_outlined,
      label: isTeacher ? l10n.tabWorkspace : l10n.tabStudy,  // 角色文案
    ),
    TabItemData(icon: Icons.person_outline, label: l10n.tabProfile),
  ];
}
```

**响应式架构** (保持现有设计):
```
MainLayout (保留)
├── ResponsiveHelper.getLayoutMode() ✅ 无需修改
├── TabMode → MobileLayout (更新为4-Tab)
└── SidebarMode → DesktopLayout (更新为4项侧边栏)
```

**验收标准**:
- [ ] 4个Tab正常切换
- [ ] 角色判断正确 (学生看"学习"，老师看"工作台")
- [ ] Badge显示正常
- [ ] IM入口可进入现有消息页

**角色判断逻辑**:
```dart
// lib/shared/utils/role_utils.dart
bool isTeacherRole(List<String> roles) {
  return roles.contains('teacher') ||
         roles.contains('senior_teacher') ||
         roles.contains('admin') ||
         roles.contains('super_admin');
}

bool isStudentOnly(List<String> roles) {
  return !isTeacherRole(roles) &&
         (roles.contains('student') || roles.contains('class_monitor'));
}
```

---

### Phase 2: HomePage 实现 (2-3天)

**目标**: 完整实现首页功能

| 任务 | 状态 | 依赖 | 产出 |
|------|------|------|------|
| 2.1 创建 HomeState | ⬜ | 1.* | 状态定义 |
| 2.2 创建 HomeProvider | ⬜ | 2.1 | StateNotifier |
| 2.3 实现 HomeHeader | ⬜ | 2.2 | 头部组件 |
| 2.4 实现 HomePage | ⬜ | 2.3 | 主页面 |
| 2.5 实现 LessonDetailPage | ⬜ | 2.4 | 小节详情 |
| 2.6 实现 CourseDetailPage | ⬜ | 2.5 | 课程详情 |
| 2.7 实现 CourseSelectorPanel | ⬜ | 2.6 | 课程选择面板 |
| 2.8 替换占位页面 | ⬜ | 2.7 | 集成测试 |

**数据流**:
```
HomePage
  → ref.watch(homeProvider)
  → HomeNotifier.build()
  → lessonRepository.getHomepageLessons()
  → GET /api/v1/lessons/homepage
```

**验收标准**:
- [ ] 首页课时列表正常加载
- [ ] 4种课时类型颜色正确
- [ ] 点击卡片进入LessonDetail
- [ ] 点击"全部课程"进入CourseDetail
- [ ] 加载/错误/空状态处理正确

---

### Phase 3: WorkspacePage 实现 (3-4天)

**目标**: 实现工作台(老师)和学习(学生)页面

| 任务 | 状态 | 依赖 | 产出 |
|------|------|------|------|
| 3.1 创建 WorkspaceProvider | ⬜ | 2.* | StateNotifier |
| 3.2 实现学生空状态 | ⬜ | 3.1 | 学生视图（空页面占位） |
| 3.3 实现老师功能入口 | ⬜ | 3.1 | 老师视图（3个入口） |
| 3.4 实现 CourseListPage | ⬜ | 3.3 | 课程列表 |
| 3.5 实现 CreateHomeworkPage | ⬜ | 3.4 | 新建作业（含草稿保存） |
| 3.6 实现 HomeworkListPage | ⬜ | 3.5 | 作业列表 |
| 3.7 替换占位页面 | ⬜ | 3.6 | 集成测试 |

**老师工作台 3 个功能入口**:
- 课程列表（点击跳转 CourseListPage）
- 新建作业（点击跳转 CreateHomeworkPage）
- 作业列表（点击跳转 HomeworkListPage）

> ~~班级总览~~ 和 ~~学员详情~~ 不做，按钮不显示

**验收标准**:
- [ ] 学生显示空页面占位
- [ ] 老师显示 3 个功能入口
- [ ] 课程列表可进入CourseDetail
- [ ] 新建作业表单可提交 (文件上传用占位)
- [ ] 本地草稿保存功能正常
- [ ] 作业列表显示正确

---

### Phase 4: ProfilePage 实现 (1-2天)

**目标**: 实现个人中心

| 任务 | 状态 | 依赖 | 产出 |
|------|------|------|------|
| 4.1 创建 ProfileProvider | ⬜ | 3.* | StateNotifier |
| 4.2 实现 ProfileHeader | ⬜ | 4.1 | 头部组件 |
| 4.3 实现 SettingsSection | ⬜ | 4.2 | 设置区块 |
| 4.4 实现 ProfilePage | ⬜ | 4.3 | 主页面 |
| 4.5 实现 FeedbackPage | ⬜ | 4.4 | 问题反馈 |
| 4.6 集成修改密码 | ⬜ | 4.5 | 复用现有 |
| 4.7 替换占位页面 | ⬜ | 4.6 | 集成测试 |

**验收标准**:
- [ ] 用户信息正确显示
- [ ] 设置项可点击
- [ ] 修改密码功能正常
- [ ] 问题反馈可提交
- [ ] 登出功能正常

---

### Phase 5: 清理与合并 (0.5天)

**目标**: 移除旧代码，完成重构

| 任务 | 状态 | 依赖 | 产出 |
|------|------|------|------|
| 5.1 全功能测试 | ⬜ | 4.* | 测试报告 |
| 5.2 删除旧导航代码 | ⬜ | 5.1 | 删除文件 |
| 5.3 最终测试 | ⬜ | 5.2 | 完成验收 |

**删除清单**:
```
□ lib/app/navigation/tab_navigation.dart (如有旧版)
□ lib/app/navigation/sidebar_navigation.dart (如有旧版)
□ lib/shared/widgets/course/ (已迁移到lesson)
```

> 注：旧目录已删除，无需重命名步骤

---

## 四、API接口清单

### 4.1 首页相关

| 接口 | 方法 | 路径 | Repository方法 |
|------|------|------|---------------|
| 首页课时 | GET | /api/v1/lessons/homepage | `getHomepageLessons()` |
| 课时详情 | GET | /api/v1/lessons/{id} | `getLessonDetail()` |
| 课程列表 | GET | /api/v1/courses | `getCourses()` |
| 课程详情 | GET | /api/v1/courses/{id} | `getCourseDetail()` |
| 课程章节 | GET | /api/v1/courses/{id}/chapters | `getCourseChapters()` |

### 4.2 工作台相关

| 接口 | 方法 | 路径 | Repository方法 |
|------|------|------|---------------|
| 班级列表 | GET | /api/v1/classes | `getClasses()` |
| 班级成员 | GET | /api/v1/classes/{id}/members | `getClassMembers()` |
| 班级课程 | GET | /api/v1/classes/{id}/courses | `getClassCourses()` |
| 创建作业 | POST | /api/v1/lessons/works | `createAssignment()` |
| 我的作业 | GET | /api/v1/lessons/myworks | `getMyAssignments()` |
| 上传文件 | POST | /api/v1/files/upload | `uploadFile()` |

### 4.3 个人中心相关

| 接口 | 方法 | 路径 | Repository方法 |
|------|------|------|---------------|
| 修改密码 | POST | /api/v1/auth/change-password | `changePassword()` |

---

## 五、测试策略

### 5.1 每Phase测试清单

**Phase 1 测试**:
```
□ Tab切换动画流畅
□ 选中状态正确
□ 角色切换Tab文案
□ Badge显示/隐藏
□ 手势返回正常
```

**Phase 2 测试**:
```
□ 首页列表加载
□ 下拉刷新
□ 空状态显示
□ 错误状态重试
□ 卡片点击跳转
□ LessonDetail内容
□ CourseDetail章节列表
□ 课程切换面板
```

**Phase 3 测试**:
```
□ 学生/老师视图切换
□ 班级选择流程
□ 课程列表显示
□ 新建作业表单
□ 作业列表显示
```

**Phase 4 测试**:
```
□ 用户信息显示
□ 头像加载
□ 设置项点击
□ 问题反馈提交
□ 修改密码流程
□ 登出清理
```

### 5.2 集成测试要点

```dart
// test/integration/navigation_test.dart
void main() {
  testWidgets('should switch between 4 tabs', (tester) async {
    // 测试Tab切换
  });

  testWidgets('should show correct tab label for teacher', (tester) async {
    // 测试老师看到"工作台"
  });

  testWidgets('should show correct tab label for student', (tester) async {
    // 测试学生看到"学习"
  });
}
```

---

## 六、Git提交规范

### 6.1 提交格式

```
<type>(<scope>): <subject>

<body>

<footer>
```

### 6.2 Type定义

| Type | 说明 | 示例 |
|------|------|------|
| feat | 新功能 | feat(home): add lesson card list |
| refactor | 重构 | refactor(nav): migrate to 4-tab |
| fix | 修复 | fix(workspace): role check logic |
| docs | 文档 | docs: update roadmap status |
| chore | 杂项 | chore: remove old navigation |

### 6.3 每Phase提交示例

```bash
# Phase 0
git commit -m "chore: setup feature flag and directory structure"

# Phase 1
git commit -m "feat(nav): implement AppBottomNavigationBar"
git commit -m "feat(nav): add role-based tab label switching"
git commit -m "feat(layout): create MainLayoutV2 with new navigation"

# Phase 2
git commit -m "feat(home): implement HomeProvider with lesson loading"
git commit -m "feat(home): implement HomePage with LessonCard list"
git commit -m "feat(home): implement LessonDetailPage"
git commit -m "feat(home): implement CourseDetailPage"

# Phase 3
git commit -m "feat(workspace): implement WorkspaceProvider"
git commit -m "feat(workspace): implement teacher workspace view"
git commit -m "feat(workspace): implement ClassSelectorPage"
git commit -m "feat(workspace): implement CreateHomeworkPage"

# Phase 4
git commit -m "feat(profile): implement ProfileProvider"
git commit -m "feat(profile): implement ProfilePage"
git commit -m "feat(profile): implement FeedbackPage"

# Phase 5
git commit -m "chore: remove old navigation and schedule module"
git commit -m "refactor: rename v2 directories to final names"
```

---

## 七、进度追踪

### 7.1 当前状态

| Phase | 状态 | 完成度 | 预计完成 |
|-------|------|--------|---------|
| Phase 0 | ⬜ 未开始 | 0% | - |
| Phase 1 | ⬜ 未开始 | 0% | - |
| Phase 2 | ⬜ 未开始 | 0% | - |
| Phase 3 | ⬜ 未开始 | 0% | - |
| Phase 4 | ⬜ 未开始 | 0% | - |
| Phase 5 | ⬜ 未开始 | 0% | - |

### 7.2 状态图例

- ⬜ 未开始
- 🔄 进行中
- ✅ 已完成
- ⏸️ 已暂停
- ❌ 已取消

---

## 八、相关文档

- [重构补充文档](./REFACTORING_SUPPLEMENTS.md) - 详细验收标准、时间估算、测试计划
- [设计沟通清单](./DESIGN_COMMUNICATION.md) - 需要与设计师/后端确认的内容
- [UI架构与数据流](./UI_ARCHITECTURE_AND_DATAFLOW.md)
- [技术债务登记](./TECHNICAL_DEBT.md)
- [开发注意事项](./DEVELOPMENT_NOTES.md)

---

## 九、更新日志

| 日期 | 版本 | 更新内容 |
|------|------|---------|
| 2025-11-19 | v1.0 | 初始版本，完成路线图规划 |
