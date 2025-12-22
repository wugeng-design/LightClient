# AriseEdx UI架构与数据流规划

> **创建时间**: 2025-11-18
> **状态**: 整体规划完成，待实施
> **API状态**: 已完成

---

## 一、应用架构总览

### 1.1 页面结构 (4个Tab)

```
App
├── Auth Flow (未登录)
│   ├── LoginPage
│   ├── ResetPasswordPage (首次登录会显示这里，其它时候会在Profile里进入)
│   └── SuccessPage (修改完密码，会踢出用户，要求重新登录)
│
└── Main Flow (已登录)
    └── MainLayout
        ├── [Tab 0] HomePage        首页
        ├── [Tab 1] MessagesPage    消息 (IM入口，保留)
        ├── [Tab 2] WorkspacePage   工作台/学习 (角色区分文案)
        └── [Tab 3] ProfilePage     我的
```

### 1.2 角色区分

| 角色 | Tab 2 文案 | Tab 2 功能 |
|-----|-----------|-----------|
| 老师 | 工作台 | 课程列表  新建作业 作业列表 |
| 学生 | 学习 | 暂时为空 |

---

## 二、UI组件树

**数据模型层级**:
班级(Class) → 课程(Course) → 章节(Chapter) → 小节(Lesson)

### 2.1 HomePage (首页)
Implement this design from Figma.
@https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/%E4%BA%91%E6%95%99%E5%9F%B9--2025.11.16-?node-id=1161-12365&m=dev
Implement this design from Figma.
@https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/%E4%BA%91%E6%95%99%E5%9F%B9--2025.11.16-?node-id=1267-9103&m=dev
```
HomePage
├── Scaffold
│   └── CustomScrollView
│       ├── SliverToBoxAdapter
│       │   └── HomeHeader (不可滚动，固定在顶部)
│       │       ├── UserAvatar (50x50)
│       │       ├── Column [问候语]
│       │       │   ├── Text "Hi，{userName}"
│       │       │   └── Text "继续您的学习之旅~"
│       │       └── GestureDetector [全部课程]
│       │           └── Row
│       │               ├── SvgIcon (calendar)
│       │               └── Text "全部课程" (进入最近Lesson所属的CourseDetail)
│       │
│       ├── SliverPadding
│       │   └── SliverList [小节列表]
│       │       └── LessonCard (多个) (小节卡片，点击进入LessonDetail)
│       │           ├── LessonTypeTag (直播课/录播课/图文课/讨论课)
│       │           ├── LessonTitleRow (课程名 | 小节名)
│       │           ├── DateText (日期范围)
│       │           ├── TeacherSection
│       │           │   ├── TeacherInfo (老师)
│       │           │   └── TeacherInfo (助教)
│       │           ├── Divider
│       │           └── ActionBar
│       │               ├── TimeInfo (今日19:00-20:00)
│       │               └── ActionButton (进入直播/去学习/已过期/可进入) 
│       │
│       └── SliverToBoxAdapter [底部提示]
│           └── ViewAllCoursesHint
│
└── BottomNavigationBar (由MainLayout提供)
```

### 2.1.1 LessonDetail (小节详情)

LessonDetail有多种类型，共享相同的页面结构：

```
LessonDetailPage
├── AppBar
│   ├── BackButton
│   ├── Title (课程名)
│   └── TextButton "全部课程" → CourseDetail
│
└── SingleChildScrollView
    └── Card
        ├── LessonTypeTag + LessonTitle
        ├── DateTimeInfo (日期 + 时间)
        ├── Divider
        ├── Section "课程名称" → CourseName
        ├── Section "所属章节" → ChapterInfo
        ├── Section "课程内容" → ContentDescription
        ├── Divider
        ├── Section "大使/老师" → TeacherInfo
        ├── Section "教学备注" → Notes
        └── BottomButton (进入直播/去学习/已过期)
```

**直播课** (node-id=1161-12574, 1206-14963)
- ActionButton: "进入直播"
- 显示直播时间

**录播课** (node-id=1161-12639)
- 显示视频文件: 文件名.mp4, 日期, 大小(点击进入全屏播放)
- ActionButton: "去学习"

**图文课** (node-id=1167-13109, 1206-14891)
- 显示图文内容
- ActionButton: "去学习"

从LessonDetail点击"全部课程"进入该小节所属的CourseDetail


### 2.1.2 CourseDetail (课程详情)

Figma: node-id=1167-14152, 1282-9871

```
CourseDetailPage
├── AppBar
│   ├── BackButton
│   ├── Title (课程名，如"婚后幸福10讲")
│   └── TextButton "其他课程" → CourseSelectorPanel (多课程时显示)
│
└── CustomScrollView
    └── SliverList
        ├── ChapterSection "第一个月" (章节名，Figma示例恰好用了月份)
        │   └── LessonListItem (多个)
        │       ├── LessonTypeTag
        │       ├── LessonTitle
        │       ├── DateRange
        │       └── ActionButton (已过期/去学习/进入直播/可进入)
        │
        ├── ChapterSection "第二个月"
        │   └── LessonListItem (多个)
        │
        └── ChapterSection "第三个月"
            └── ...
```

**课程面板** (CourseSelectorPanel)
- 当用户有多个课程时显示"其他课程"按钮
- 点击弹出BottomSheet显示课程列表
- 如果只有一个课程，隐藏此按钮


### 2.2 WorkspacePage (工作台/学习)

Figma: node-id=1294-12150

```
WorkspacePage (学生视角)
├── Scaffold
│   └── EmptyState (暂时为空，后续可添加学习进度等)

WorkspacePage (老师视角)
├── Scaffold
│   └── SingleChildScrollView
│       └── Column
│           ├── Section "学习统计"
│           │   └── Row (3个图标按钮)
│           │       ├── IconButton "班级总览" (二期)
│           │       ├── IconButton "学员详情" (二期)
│           │       └── IconButton "课程列表" → ClassSelector → CourseDetail
│           │
│           └── Section "作业"
│               └── Row (2个图标按钮)
│                   ├── IconButton "新建作业" → ClassSelector → CreateHomeworkPage
│                   └── IconButton "作业列表" → ClassSelector → HomeworkListPage
```

#### 班级选择器 (ClassSelectorPage)
Figma: node-id=1295-12269

老师可能负责多个班级，点击功能入口时先选择班级。

#### 班级总览 (ClassOverviewPage) - 二期
Figma: node-id=1295-12494
- 显示班级统计数据
- 顶部可切换班级

#### 学员详情 (StudentDetailPage) - 二期
Figma: node-id=1295-13296
- 查看单个学员的学习情况

#### 课程列表 (CourseListPage)
Figma: node-id=1295-13494
- 显示该班级的所有课程
- 点击进入CourseDetail

#### 新建作业 (CreateHomeworkPage)
Figma: node-id=1295-13868

```
CreateHomeworkPage
├── AppBar
│   ├── BackButton
│   └── Title "新建作业"
│
└── SingleChildScrollView
    └── Column
        ├── ClassSelector "关联班级"
        ├── TextField "作业名称" *
        ├── Dropdown "所属章节"
        ├── TextField "作业要求" (这里可能是个富文本编辑器，需要调研实现)
        ├── Dropdown "时区" *
        ├── DateTimePicker "课程时间" *
        ├── Dropdown "老师"
        ├── FileUploader "附件内容"
        │   └── 支持: pdf, ppt, png, jpeg (max 20mb)
        │
        └── BottomButtons
            ├── OutlinedButton "预览"
            └── FilledButton "保存"
```

**技术调研需求**:
- 文件上传组件 (pdf/ppt/png/jpeg, max 20mb)
- 富文本编辑器 (作业要求可能包含图片)
- 视频播放器 (录播课全屏播放)
- 作业预览页面
- 草稿保存功能

#### 作业列表 (HomeworkListPage)
- 参考CourseListPage样式
- 班级选择 → 作业列表



### 2.3 ProfilePage (我的)

```
ProfilePage
├── Scaffold
│   └── SingleChildScrollView
│       └── Column
│           ├── ProfileHeader (固定在顶部)
│           │   ├── UserAvatar (60x60)
│           │   ├── Column
│           │   │   ├── Row [用户名 + 性别图标]
│           │   │   └── Text "地区：{region}"
│           │   └── Icon (箭头)
│           │
│           ├── SettingsSection "账号安全"
│           │   ├── SettingsListTile "修改密码"
│           │   └── ...
│           │
│           └── SettingsSection "更多功能"
│               ├── SettingsListTile "问题反馈" → FeedbackPage
│               └── ...
```

#### 问题反馈 (FeedbackPage)
Figma: node-id=1282-10322

```
FeedbackPage
├── AppBar
│   ├── BackButton
│   ├── Title "问题反馈"
│   └── TextButton "提交"
│
└── SingleChildScrollView
    └── Column
        ├── FormField "问题类型" *
        │   └── Dropdown "请选择"
        │
        └── FormField "问题描述" *
            ├── TextArea (placeholder: "请描述问题发生的场景...")
            ├── ImagePicker (0/4张图片)
            └── CharacterCounter (0/500)
```

### 2.4 共享组件

```
shared/widgets/
├── navigation/
│   ├── AppBottomNavigationBar
│   │   └── BottomNavigationItem (4个)
│   │       ├── SvgIcon
│   │       ├── Text
│   │       └── BadgeDot (可选)
│   └── BadgeDot
│
├── lesson/
│   ├── LessonCard
│   │   ├── LessonTypeTag
│   │   ├── TeacherInfo
│   │   └── LessonActionButton
│   ├── LessonTypeTag
│   └── TeacherInfo
│
├── home/
│   └── HomeHeader
│
├── common/
│   ├── SvgIcon
│   ├── AvatarWidget
│   ├── LoadingWidget
│   └── VideoPlayer (全屏播放录播课)
│
├── form/ [待创建]
│   ├── AppTextField
│   ├── AppPasswordField
│   ├── AppDropdown
│   ├── AppDateTimePicker
│   ├── AppTextArea
│   ├── AppRichTextEditor (作业要求等富文本内容)
│   ├── AppImagePicker (支持多图，如0/4)
│   ├── AppFileUploader (支持pdf/ppt/png/jpeg)
│   └── AppButton
│
└── layout/ [待创建]
    ├── AppNavBar
    ├── SectionHeader
    └── SettingsListTile
```

---

## 三、数据流架构

### 3.1 Riverpod Provider结构

```
┌─────────────────────────────────────────────────────────┐
│                  基础设施 Providers                       │
├─────────────────────────────────────────────────────────┤
│ dioProvider              → Dio HTTP客户端               │
│ sharedPreferencesProvider → SharedPreferences           │
│ networkInfoProvider      → 网络状态检测                  │
└─────────────────────────────────────────────────────────┘
                           │
                           ▼
┌─────────────────────────────────────────────────────────┐
│                  Repository Providers (DI)               │
├─────────────────────────────────────────────────────────┤
│ authRepositoryProvider   → AuthRepository               │
│ courseRepositoryProvider → CourseRepository             │
│ lessonRepositoryProvider → LessonRepository             │
│ classRepositoryProvider  → ClassRepository              │
│ fileRepositoryProvider   → FileRepository               │
└─────────────────────────────────────────────────────────┘
                           │
                           ▼
┌─────────────────────────────────────────────────────────┐
│                  应用状态 Providers                       │
├─────────────────────────────────────────────────────────┤
│                                                          │
│  ┌─────────────────────────────────────────────────┐    │
│  │ authProvider (StateNotifier)                     │    │
│  │   - AuthState { status, accessToken, user... }   │    │
│  │   - login(), logout(), refreshToken()            │    │
│  └─────────────────────────────────────────────────┘    │
│                                                          │
│  ┌─────────────┐   ┌─────────────┐   ┌─────────────┐    │
│  │   Home      │   │  Workspace  │   │   Profile   │    │
│  │  Provider   │   │  Provider   │   │  Provider   │    │
│  │  [待创建]   │   │  [待创建]    │   │  [待创建]   │    │
│  └─────────────┘   └─────────────┘   └─────────────┘    │
│                                                          │
│  ┌─────────────┐                                        │
│  │  IM模块     │   (保留现有实现，不在本次范围)           │
│  └─────────────┘                                        │
│                                                          │
└─────────────────────────────────────────────────────────┘
```

### 3.1.1 DI Provider路径

```dart
// 基础设施
lib/shared/providers/shared_providers.dart

// Repository DI
lib/shared/di/shared_dependency_injection.dart
  - classRepositoryProvider
  - courseRepositoryProvider
  - lessonRepositoryProvider
  - fileRepositoryProvider

lib/features/auth/di/auth_dependency_injection.dart
  - authRepositoryProvider

// 状态管理
lib/features/auth/presentation/providers/auth_provider.dart
  - authProvider (StateNotifierProvider<AuthNotifier, AuthState>)
```

### 3.2 数据流示例 - HomePage

```
┌────────────────────────────────────────────────────────┐
│                    User Action                          │
│                  "打开首页"                              │
└────────────────────┬───────────────────────────────────┘
                     │
                     ▼
┌────────────────────────────────────────────────────────┐
│               HomeProvider.build()                      │
│  ┌──────────────────────────────────────────────────┐  │
│  │ 1. state = HomeState(isLoading: true)            │  │
│  │ 2. final repo = ref.watch(lessonRepositoryProvider) │
│  │ 3. final lessons = await repo.getHomepageLessons() │
│  │ 4. state = HomeState(lessons: [...])             │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────┬───────────────────────────────────┘
                     │
                     ▼
┌────────────────────────────────────────────────────────┐
│           LessonRepository.getHomepageLessons()         │
│  ┌──────────────────────────────────────────────────┐  │
│  │ GET /api/v1/lessons/homepage                     │  │
│  │ Headers: Authorization: Bearer {token}            │  │
│  │ Response: ApiResponse<List<LessonDto>>           │  │
│  │ Map to: List<Lesson> (Domain Entity)             │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────┬───────────────────────────────────┘
                     │
                     ▼
┌────────────────────────────────────────────────────────┐
│                  UI Rebuild                             │
│  ┌──────────────────────────────────────────────────┐  │
│  │ ref.watch(homeProvider) → HomeState              │  │
│  │                                                   │  │
│  │ if (state.isLoading) return LoadingWidget()      │  │
│  │ if (state.error) return ErrorWidget()            │  │
│  │ return ListView(lessons: state.lessons)          │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────┘
```

### 3.3 数据流示例 - 角色切换

**API返回6种角色，前端简化为2种显示模式:**

| 角色 | 前端显示 | 说明 |
|------|---------|------|
| `student` | 学生样式 | 普通学生 |
| `class_monitor` | 学生样式 | 班长，一期和普通学生一样 |
| `teacher` | 老师样式 | 普通老师 |
| `senior_teacher` | 老师样式 | 教务主任级别，前端和teacher一样 |
| `admin` | 老师样式 | 行政人员，可能同时是老师，IM中有组织工作 |
| `super_admin` | 老师样式 | 后台有更多职责，前端和admin一样 |

**前端判断逻辑:**
```dart
// 优先判断是否有老师相关角色
bool isTeacherRole(List<String> roles) {
  return roles.contains('teacher') ||
         roles.contains('senior_teacher') ||
         roles.contains('admin') ||
         roles.contains('super_admin');
}

// 只有纯学生/班长才显示学生界面
bool isStudentOnly(List<String> roles) {
  return !isTeacherRole(roles) &&
         (roles.contains('student') || roles.contains('class_monitor'));
}
```


```
┌────────────────────────────────────────────────────────┐
│              currentUserProvider                        │
│  ┌──────────────────────────────────────────────────┐  │
│  │ User {                                           │  │
│  │   id: "123",                                     │  │
│  │   name: "张老师",                                 │  │
│  │   role: UserRole.teacher,  // 或 UserRole.student│  │
│  │   avatar: "https://...",                         │  │
│  │ }                                                │  │
│  └──────────────────────────────────────────────────┘  │
└────────────────────┬───────────────────────────────────┘
                     │
        ┌────────────┴────────────┐
        │                         │
        ▼                         ▼
┌───────────────┐         ┌───────────────┐
│ NavigationBar │         │ WorkspacePage │
│ Tab 2 Label:  │         │ Content:      │
│ "工作台" / "学习"│        │ 根据角色显示   │
└───────────────┘         └───────────────┘
```

---

## 四、API接口映射

### 4.1 认证相关 (已实现)

| 接口 | 方法 | 路径 | Repository |
|-----|------|------|----------|
| 登录 | POST | /api/v1/auth/login | authRepository |
| 登出 | POST | /api/v1/auth/logout | authRepository |
| 刷新Token | POST | /api/v1/auth/refresh-token | authRepository |
| 获取验证码 | GET | /api/v1/auth/captcha | authRepository |
| 发送邮箱验证码 | POST | /api/v1/auth/send-verification-code | authRepository |
| 重置密码 | POST | /api/v1/auth/reset-password | authRepository |
| 修改密码 | POST | /api/v1/auth/change-password | authRepository |

### 4.2 首页/小节相关

| 接口 | 方法 | 路径 | Repository |
|-----|------|------|----------|
| 首页课时列表 | GET | /api/v1/lessons/homepage | lessonRepository |
| 课时详情 | GET | /api/v1/lessons/{lessonId} | lessonRepository |

### 4.3 课程相关

| 接口 | 方法 | 路径 | Repository |
|-----|------|------|----------|
| 课程列表 | GET | /api/v1/courses | courseRepository |
| 课程详情 | GET | /api/v1/courses/{courseId} | courseRepository |
| 课程章节 | GET | /api/v1/courses/{courseId}/chapters | courseRepository |

### 4.4 班级相关

| 接口 | 方法 | 路径 | Repository |
|-----|------|------|----------|
| 班级列表 | GET | /api/v1/classes | classRepository |
| 班级成员 | GET | /api/v1/classes/{classId}/members | classRepository |
| 班级课程 | GET | /api/v1/classes/{classId}/courses | classRepository |

### 4.5 作业相关

| 接口 | 方法 | 路径 | Repository |
|-----|------|------|----------|
| 创建作业 | POST | /api/v1/lessons/works | lessonRepository |
| 我的作业列表 | GET | /api/v1/lessons/myworks | lessonRepository |

### 4.6 文件相关

| 接口 | 方法 | 路径 | Repository |
|-----|------|------|----------|
| 上传文件 | POST | /api/v1/files/upload | fileRepository |

### 4.7 LessonType 枚举映射

| 值 | 类型 | 说明 |
|---|------|------|
| 1 | video | 录播课 |
| 2 | text | 图文课 |
| 3 | live | 直播课 |
| 4 | discussion | 讨论课 |
| 5 | assignment | 作业 |

---

## 五、实施步骤

### Phase 1: 基础设施 (2天)

**Day 1: 导航系统重构**
```
□ 1.1 删除旧的TabNavigation
□ 1.2 更新NavigationConstants为4个Tab
□ 1.3 集成AppBottomNavigationBar到MobileLayout
□ 1.4 添加角色判断逻辑
□ 1.5 测试导航功能
```

**Day 2: 图标和字体**
```
□ 2.1 创建AppIcons类
□ 2.2 创建SvgIcon组件
□ 2.3 配置Noto Sans SC字体
□ 2.4 更新Typography
□ 2.5 添加flutter_svg依赖
```

### Phase 2: HomePage实现 (3天)

**Day 3: 数据层**
```
□ 3.1 定义HomeCourse实体
□ 3.2 创建CourseDTO模型
□ 3.3 实现HomeRepository
□ 3.4 创建HomeProvider
□ 3.5 Mock数据测试
```

**Day 4: UI实现**
```
□ 4.1 重写HomePage
□ 4.2 优化HomeHeader
□ 4.3 优化CourseCard
□ 4.4 创建CourseActionButton
□ 4.5 添加底部提示组件
```

**Day 5: 完善和测试**
```
□ 5.1 添加加载状态
□ 5.2 添加错误状态
□ 5.3 添加空状态
□ 5.4 集成真实API
□ 5.5 UI细节调整
```

### Phase 3: WorkspacePage实现 (3天)

**Day 6: 学生视角**
```
□ 6.1 创建WorkspaceProvider
□ 6.2 实现学习进度组件
□ 6.3 实现课程分类列表
□ 6.4 API集成
```

**Day 7: 老师视角**
```
□ 7.1 实现教学统计组件
□ 7.2 实现课程管理卡片
□ 7.3 实现学员动态列表
□ 7.4 API集成
```

**Day 8: 角色切换**(不需要，只有student和class_monitor显示为学生样式，其它均为teacher样式)
```
□ 8.1 根据用户角色显示不同内容
□ 8.2 导航Tab文案切换
□ 8.3 完整测试
```

### Phase 4: ProfilePage实现 (2天)

**Day 9: UI实现**
```
□ 9.1 创建ProfileProvider
□ 9.2 实现ProfileHeader
□ 9.3 实现SettingsSection
□ 9.4 实现SettingsListTile
```

**Day 10: 功能实现**
```
□ 10.1 个人信息编辑
□ 10.2 修改密码入口
□ 10.3 问题反馈入口
□ 10.4 登出功能
```

### Phase 5: PC端适配 (2天)

**Day 11: 侧边栏导航**
```
□ 11.1 设计Sidebar布局
□ 11.2 实现NavigationRail
□ 11.3 DesktopLayout更新
```

**Day 12: 内容适配**
```
□ 12.1 HomePage Grid布局
□ 12.2 响应式间距调整
□ 12.3 完整测试
```

---

## 六、资源需求清单

### 6.1 已下载图标

```
✅ navbar/home-filled.svg    (选中状态首页)
✅ navbar/message.svg        (消息)
✅ navbar/study.svg          (学习/工作台)
✅ navbar/profile.svg        (我的)
✅ functional/calendar.svg   (全部课程)
```

### 6.2 待下载/占位图标

```
⚠️ navbar/home.svg           (未选中首页)
⚠️ navbar/message-filled.svg (选中消息)
⚠️ navbar/study-filled.svg   (选中学习/工作台)
⚠️ navbar/profile-filled.svg (选中我的)
⚠️ functional/play.svg       (进入直播)
⚠️ functional/arrow-right.svg (箭头)
⚠️ functional/lock.svg       (修改密码)
⚠️ functional/question.svg   (问题反馈)
⚠️ functional/gender-female.svg (性别)
⚠️ functional/gender-male.svg (性别)
```

### 6.3 字体资源

```
使用 Google Fonts: Noto Sans SC (免版权)
- Regular (400)
- Medium (500)
- SemiBold (600)

dependencies:
  google_fonts: ^6.1.0
```

### 6.4 依赖包

```yaml
dependencies:
  flutter_svg: ^2.0.9
  google_fonts: ^6.1.0
  cached_network_image: ^3.3.0  # 头像缓存
```

---

## 七、需要清理的代码

### 7.1 删除文件

```
□ lib/app/navigation/tab_navigation.dart
□ lib/app/navigation/sidebar_navigation.dart
□ lib/features/schedule/ (整个目录)
```

### 7.2 需要更新的文件

```
□ lib/app/navigation/navigation_constants.dart  → 4个Tab
□ lib/app/layout/mobile_layout.dart             → 新导航栏
□ lib/app/layout/desktop_layout.dart            → 新侧边栏
□ lib/features/home/presentation/pages/home_page.dart → 完整实现
□ lib/features/workspace/presentation/pages/workspace_page.dart → 完整实现
□ lib/features/profile/presentation/pages/profile_page.dart → 完整实现
```

### 7.3 IM模块处理

```
保留入口即可:
□ lib/features/messages/presentation/pages/messages_page.dart
  - 保持IM入口
  - 不处理IM内部逻辑
  - 等待IM重构完成后集成
```

---

## 八、测试检查清单

### 8.1 导航测试

```
□ Tab切换正常
□ 角色文案正确 (老师/学生)
□ Badge显示正常
□ 选中状态图标切换
□ PC端侧边栏正常
```

### 8.2 首页测试

```
□ 课程列表加载
□ 不同课程类型颜色
□ 进入直播按钮可用
□ 去学习按钮可用
□ 滚动到底部提示
□ 下拉刷新 (可选)
```

### 8.3 工作台测试

```
□ 学生: 学习进度显示
□ 学生: 课程分类正确
□ 老师: 教学统计显示
□ 老师: 学员列表显示
```

### 8.4 个人中心测试

```
□ 用户信息显示
□ 设置列表项可点击
□ 修改密码入口
□ 登出功能
```

---

## 九、风险和缓解

| 风险 | 缓解措施 |
|-----|---------|
| Figma图标不全 | 使用Material Icons临时占位，记录清单 |
| API响应格式不符 | 与后端沟通确认，更新DTO |
| 角色判断逻辑复杂 | 统一通过currentUserProvider获取 |
| PC端布局缺设计 | 参考竞品，快速原型迭代 |

---

## 十、国际化 (i18n)

需要考虑多语言，因为是国际化的应用，可能会有老外，英文要支持。

### 10.1 i18n策略

```yaml
dependencies:
  flutter_localizations:
    sdk: flutter
  intl: ^0.18.0
```

### 10.2 需要翻译的内容

- Tab文案: 首页/Home, 消息/Messages, 工作台/Workspace, 学习/Study, 我的/Profile
- 按钮文案: 进入直播/Join Live, 去学习/Start Learning, 已过期/Expired
- 小节类型: 直播课/Live, 录播课/Video, 图文课/Article, 讨论课/Discussion
- 角色相关: 老师/Teacher, 助教/Assistant, 学生/Student
- 表单标签: 问题类型/Issue Type, 问题描述/Description, 作业名称/Homework Name

---

## 十一、下一步行动

**立即开始 (Phase 1)**:
1. 删除Schedule相关代码
2. 更新NavigationConstants
3. 集成新导航组件
4. 创建SvgIcon组件

**本周完成**:
- Phase 1 + Phase 2 (基础 + 首页)

**下周完成**:
- Phase 3 + Phase 4 (工作台 + 个人中心)

---

**需要你确认**:
1. 这个规划是否符合预期？
2. 可以开始Phase 1吗？
3. API接口路径是否正确？

---

## 十二、相关文档

- [重构路线图](./REFACTORING_ROADMAP.md) - 实施阶段和模块评估
- [技术债务登记](./TECHNICAL_DEBT.md) - 技术债务追踪
- [开发注意事项](./DEVELOPMENT_NOTES.md) - 规范约定和注意事项
