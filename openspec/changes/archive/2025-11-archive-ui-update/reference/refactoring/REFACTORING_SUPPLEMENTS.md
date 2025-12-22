# 重构补充文档

> 基于 Skills 评估结果，补充 REFACTORING_ROADMAP.md 中缺失的内容
>
> **状态**: 已确认
> **创建日期**: 2025-11-19
> **用途**: 确保清除会话后能独立执行

---

## 一、前置条件清单

### 1.1 全局前置条件

#### Repository 实现状态

**已实现** ✅
- [x] `LessonRepository.getHomepageLessons()`
- [x] `LessonRepository.getLessonDetail(id)`
- [x] `LessonRepository.createAssignment()` - 在 LessonRepository 中
- [x] `LessonRepository.getMyAssignments()` - 在 LessonRepository 中
- [x] `CourseRepository.getCourses()`
- [x] `CourseRepository.getCourseDetail(id)`
- [x] `CourseRepository.getCourseChapters()`
- [x] `ClassRepository.getClasses()`
- [x] `ClassRepository.getClassMembers(classId)`
- [x] `ClassRepository.getClassCourses()`
- [x] `FileRepository` - 文件相关

**待实现** ❌
- [ ] `UserRepository.updateProfile()` - 需要创建
- [ ] `FeedbackRepository.submitFeedback()` - 需要创建

> 已记录到 [DESIGN_COMMUNICATION.md](./DESIGN_COMMUNICATION.md)

#### API 角色值映射

| API 返回值 | 显示身份 | 导航显示 |
|-----------|---------|---------|
| `teacher` | 老师 | 工作台 |
| `senior_teacher` | 老师 | 工作台 |
| `admin` | 管理员 | 工作台 |
| `student` | 学生 | 学习 |
| `class_monitor` | 学生 | 学习 |

**多重身份优先级**: 老师 > 学生 ✅

#### Feature Flag 实现方式

**决定**: 不使用 Feature Flag，直接使用新实现，旧页面直接清理

#### 目标设备和屏幕尺寸

- Mac Chrome
- iPhone 模拟器（不限制尺寸）
- Android 模拟器（不限制尺寸）

**原则**: 最大兼容多种设备，基本控件内容不变形，其它自适应

### 1.2 Phase 1 前置条件

| 项目 | 状态 | 说明 |
|------|------|------|
| UnreadBadge | ✅ 预留接口 | 预留功能占位，后续由 IM 模块传入数据 |
| Badge 显示逻辑 | ✅ 已确认 | 每个会话显示自己的未读数，Tab 上显示总数 |
| Tab 图标资源 | ⚠️ 待确认 | 从 Figma 获取，获取不到先用 Material Icons 占位 |

### 1.3 Phase 2 前置条件

| 项目 | 决定 |
|------|------|
| 首页课时排序 | 按开始时间升序（从最近到最远），数据都是未上的课 |
| 分页策略 | 一次加载全部（暂时） |
| 缓存策略 | 手动下拉刷新 + 后台进前台时自动刷新 |

### 1.4 Phase 3 前置条件

| 项目 | 决定 |
|------|------|
| 作业草稿 | 本地保存草稿，发布后清除 |
| 文件上传限制 | 50MB（通过配置类管理，后续可能由 API 下发） |
| 图片压缩策略 | 使用业内一般策略（通过配置类管理，后续可调） |

---

## 二、细化的验收标准

### 2.1 Phase 1 验收标准

#### 功能验收
- [ ] NavigationConstants 返回 4 个 Tab 配置
- [ ] `getTabItems(context, isTeacher)` 返回正确的 label
  - 老师角色显示: 首页 | 消息 | **工作台** | 我的
  - 学生角色显示: 首页 | 消息 | **学习** | 我的
- [ ] Tab 点击事件正确响应，切换对应页面
- [ ] 返回键保持当前 Tab 位置
- [ ] Hot reload 后 Tab 状态不重置

#### 角色判断验收
- [ ] `RoleUtils.isTeacherRole(['teacher'])` 返回 `true`
- [ ] `RoleUtils.isTeacherRole(['student'])` 返回 `false`
- [ ] `RoleUtils.isTeacherRole(['teacher', 'student'])` 返回 `true` (多重身份优先老师)
- [ ] 登出后重新登录，角色判断仍正确

#### UI 验收
- [ ] MobileLayout 底部导航 4 个 Tab
- [ ] DesktopLayout 侧边栏 4 项
- [ ] Badge 在 Messages Tab 显示未读消息数
- [ ] Tab 选中状态图标/颜色正确变化
- [ ] SafeArea 处理底部安全区域，无溢出

#### 性能验收
- [ ] Tab 切换动画 ≥ 60 FPS
- [ ] 首次加载 ≤ 500ms
- [ ] 内存无泄漏（切换 100 次后检查）

#### 兼容性验收
- [ ] Mac Chrome 正常显示
- [ ] iPhone 模拟器无溢出
- [ ] Android 模拟器无异常

#### 国际化验收
- [ ] 中文显示正确
- [ ] Tab 标签宽度自适应

#### 无障碍验收
- [ ] 导航项有 `semanticLabel`
- [ ] 触摸目标 ≥ 48pt

### 2.2 Phase 2 验收标准

#### 功能验收
- [ ] HomeHeader 显示用户头像
- [ ] HomeHeader 问候语 - **需要 API 支持**（已记录到沟通文档）
- [ ] HomeHeader 显示"全部课程"按钮
  - 点击显示当前列表第一个 lesson 的 Course
  - 如果没有 lesson，拉取所有 Course，显示日期范围最近的
- [ ] LessonCard 列表正确显示课时数据
- [ ] 下拉刷新功能正常
- [ ] 空状态显示引导文案

#### LessonCard 验收
- [ ] 显示课程名、小节名、日期、时间
- [ ] 显示老师和助教信息
- [ ] 4 种课程类型样式正确：
  - [ ] 直播课 - 蓝色标签，"进入直播"按钮
  - [ ] 录播课 - 绿色标签，"去学习"按钮
  - [ ] 图文课 - 橙色标签，"去学习"按钮
  - [ ] 讨论课 - 紫色标签，"去学习"按钮
- [ ] 已过期课程显示"已过期"按钮（灰色）

#### 数据流验收
- [ ] HomeProvider 正确加载数据
- [ ] 加载中显示骨架屏/Loading
- [ ] 错误状态显示重试按钮
- [ ] 点击 LessonCard 跳转到详情页

#### 性能验收
- [ ] 列表滚动流畅 ≥ 60 FPS
- [ ] 图片懒加载正常
- [ ] 大数据量（100+ 课时）无卡顿

### 2.3 Phase 3 验收标准

#### WorkspacePage 老师视图
- [ ] 显示 **3 个功能入口**：
  - [ ] 课程列表（点击跳转）
  - [ ] 新建作业（点击跳转）
  - [ ] 作业列表（点击跳转）
- [ ] ~~班级总览~~ - 不做
- [ ] ~~学员详情~~ - 不做
- [ ] ~~学习统计~~ - 不做

#### WorkspacePage 学生视图
- [ ] 空页面占位即可

#### 作业创建流程
- [ ] ClassSelector 正确显示班级列表
- [ ] CreateHomeworkForm 表单验证正常
- [ ] 本地草稿保存功能
- [ ] 预览页面显示正确
- [ ] 发布成功后返回列表，清除草稿

### 2.4 Phase 4 验收标准

#### ProfilePage 验收
- [ ] ProfileHeader 显示头像、用户名、地区
- [ ] 账号安全设置入口可用
- [ ] 更多功能入口可用（问题反馈等）
- [ ] 登出功能正常

#### 问题反馈页面
- [ ] 问题类型选择器正常
- [ ] 问题描述输入框（限制从配置类读取）
- [ ] 图片选择器（限制从配置类读取）
- [ ] 提交成功反馈

---

## 三、调整后的时间估算

| Phase | 原估算 | 调整后 | 调整原因 |
|-------|--------|--------|---------|
| Phase 0 | 1天 | 1天 | 已完成 ✅ |
| Phase 1 | 1天 | **1.5-2天** | SVG导入、Provider初始化、集成测试 |
| Phase 2 | 2-3天 | **3-4天** | API集成、骨架屏、缓存 |
| Phase 3 | 2-3天 | **3-4天** | 复杂表单、作业流程、多页面 |
| Phase 4 | 1-2天 | **2-3天** | 个人信息编辑、图片上传 |
| Phase 5 | 1天 | 1天 | 清理和重命名 |
| **总计** | **9-11天** | **12-16天** | 含缓冲时间 |

---

## 四、测试计划

### 4.1 单元测试清单

#### Phase 1
```
test/features/navigation/
├── role_utils_test.dart
│   ├── isTeacherRole() - 6种角色组合
│   └── getPrimaryRole() - 多重身份优先级
├── navigation_constants_test.dart
│   ├── getTabItems() - 老师/学生返回值
│   └── getNavItems() - 桌面端配置
└── badge_provider_test.dart
    └── 未读消息计算逻辑
```

#### Phase 2
```
test/features/home/
├── home_provider_test.dart
│   ├── 数据加载成功
│   ├── 数据加载失败
│   └── 刷新逻辑
└── lesson_type_mapping_test.dart
    └── domain → widget 类型映射
```

### 4.2 Widget 测试清单

```
test/shared/widgets/
├── navigation/
│   ├── app_bottom_navigation_bar_test.dart
│   └── app_sidebar_navigation_test.dart
├── lesson/
│   ├── lesson_card_test.dart
│   └── lesson_type_tag_test.dart
└── home/
    └── home_header_test.dart
```

### 4.3 集成测试清单

```
test/integration/
├── navigation_flow_test.dart
│   ├── 完整 4 Tab 往返
│   └── 角色切换后导航变化
├── home_page_flow_test.dart
│   ├── 加载 → 显示 → 点击卡片 → 跳转
│   └── 下拉刷新
└── workspace_flow_test.dart
    └── 老师视图功能入口
```

### 4.4 性能测试清单

| 测试项 | 指标 | 阈值 |
|--------|------|------|
| Tab 切换帧率 | FPS | ≥ 60 |
| 首页加载时间 | ms | ≤ 500 |
| 列表滚动帧率 | FPS | ≥ 60 |
| 内存使用趋势 | MB | 无持续增长 |
| 100+ 课时渲染 | ms | ≤ 1000 |

---

## 五、表单组件实现优先级

### P1 - 阻塞多个页面

| 组件 | 需求场景 | 预计行数 |
|------|---------|---------|
| `AppButton` | 所有页面 | ~150行 |
| `AppTextField` | 登录、表单 | ~200行 |
| `AppPasswordField` | 登录、修改密码 | ~150行 |
| `SectionHeader` | 个人中心、工作台 | ~80行 |
| `SettingsListTile` | 个人中心 | ~100行 |

### P2 - 第二优先级

| 组件 | 需求场景 | 预计行数 |
|------|---------|---------|
| `AppDropdown` | 作业创建、班级选择 | ~200行 |
| `AppDateTimePicker` | 作业创建 | ~250行 |
| `AppTextArea` | 问题反馈、作业要求 | ~150行 |
| `AppImagePicker` | 问题反馈 | ~300行 |

### P3 - 可延后

| 组件 | 需求场景 | 预计行数 |
|------|---------|---------|
| `AppRichTextEditor` | 作业要求(富文本) | ~500行 |
| `AppFileUploader` | 作业创建 | ~400行 |

---

## 六、无障碍(A11y)改进计划

### 第一阶段 - 必做

```dart
// 导航组件 - 添加语义标签
Semantics(
  enabled: true,
  label: '导航到${items[index].label}',
  button: true,
  child: BottomNavigationItem(...),
)

// 图标按钮 - 添加 Tooltip
Tooltip(
  message: '全部课程',
  child: IconButton(...),
)

// 表单输入 - 必须有 labelText
AppTextField(
  labelText: '邮箱地址',
  hintText: '请输入邮箱',
)
```

### 第二阶段 - 重要

- [ ] 使用 `FocusScope` 管理键盘焦点顺序
- [ ] 添加对比度检查 (WCAG AA 标准: ≥ 4.5:1)

### 第三阶段 - 后续

- [ ] ARIA 风格的 live region
- [ ] 动画 `reduceMotion` 支持

---

## 七、i18n 补充清单

### 需要添加的中文文案

```dart
// 首页
'allCourses': '全部课程',
'continueJourney': '继续您的学习之旅~',
'joinLive': '进入直播',
'startLearning': '去学习',
'lessonExpired': '已过期',
'noLessons': '暂无课程',

// 工作台
'courseList': '课程列表',
'createHomework': '新建作业',
'homeworkList': '作业列表',
'noContent': '暂无内容',

// 问题反馈
'feedback': '问题反馈',
'issueType': '问题类型',
'issueDescription': '问题描述',
'descriptionPlaceholder': '请描述问题发生的场景...',
'selectImages': '选择图片',
'submitFeedback': '提交反馈',
```

### 英文翻译

```dart
'allCourses': 'All Courses',
'continueJourney': 'Continue your learning journey~',
'joinLive': 'Join Live',
'startLearning': 'Start Learning',
'lessonExpired': 'Expired',
'noLessons': 'No lessons available',
'courseList': 'Course List',
'createHomework': 'Create Homework',
'homeworkList': 'Homework List',
'noContent': 'No content available',
'feedback': 'Feedback',
'issueType': 'Issue Type',
'issueDescription': 'Issue Description',
'descriptionPlaceholder': 'Please describe the issue...',
'selectImages': 'Select Images',
'submitFeedback': 'Submit Feedback',
```

---

## 八、技术债务补充

### TD-019: 表单组件库缺失

**优先级**: P1
**影响**: 阻塞多个页面实现
**解决方案**: 按本文档第五节优先级实现
**预计工时**: 3-5 天

### TD-020: 无障碍支持不足

**优先级**: P2
**影响**: 可访问性差
**解决方案**: 按本文档第六节计划实现
**预计工时**: 2-3 天

### TD-021: 缺失的 Repository

**优先级**: P1
**影响**: 阻塞 Phase 4
**需要创建**:
- UserRepository.updateProfile()
- FeedbackRepository.submitFeedback()

---

## 九、设计稿关联

| 页面 | Figma Node ID | 链接 |
|------|--------------|------|
| HomePage 布局 | 1156-8538 | [Figma](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1156-8538&m=dev) |
| HomePage 卡片 | 1267-9103 | [Figma](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1267-9103&m=dev) |
| LessonCard 全部课程 | 1167-14152 | [Figma](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1167-14152&m=dev) |
| WorkspacePage | 1294-12150 | [Figma](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1294-12150&m=dev) |
| ProfilePage | 1282-10228 | [Figma](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1282-10228&m=dev) |
| FeedbackPage | 1282-10322 | [Figma](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1282-10322&m=dev) |

> **注意**: 如果 LessonCard 4种类型样式不全，已记录到 [DESIGN_COMMUNICATION.md](./DESIGN_COMMUNICATION.md)

---

## 十、配置类需求

需要创建配置类管理可配置的限制值：

```dart
/// 应用配置类
/// 后续可能由 API 下发
class AppConfig {
  // 文件上传
  static const int maxFileSize = 50; // MB

  // 图片
  static const int maxFeedbackImages = 4;
  static const String imageCompressionQuality = 'medium';

  // 文本
  static const int maxFeedbackChars = 500;
}
```

---

## 十一、确认状态

### 已确认 ✅
- [x] Repository 实现状态
- [x] API 角色值映射
- [x] Feature Flag 方式（不使用，直接清理旧代码）
- [x] Phase 1 前置条件
- [x] Phase 2 分页/缓存策略
- [x] Phase 3 作业创建细节
- [x] 验收标准
- [x] 时间估算
- [x] 设计稿链接

### 待处理 ⚠️
- [ ] 创建 UserRepository（技术债务 TD-021）
- [ ] 创建 FeedbackRepository（技术债务 TD-021）
- [ ] 与后端确认问候语 API（见 DESIGN_COMMUNICATION.md）

---

**文档状态**: 已确认，可执行
**相关文档**: [DESIGN_COMMUNICATION.md](./DESIGN_COMMUNICATION.md)
