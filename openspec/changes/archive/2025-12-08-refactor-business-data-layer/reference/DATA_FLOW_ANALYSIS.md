# 业务模块数据流与 API 调用分析

> 生成时间: 2025-12-07
> 更新时间: 2025-12-08
> 用途: 分析页面间数据流、API 调用时机、缓存优化机会

---

## 1. 页面导航关系图

```
┌─────────────────────────────────────────────────────────────────────────┐
│                              MainLayout                                 │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐   │
│  │   HomePage  │  │ WorkspacePg │  │  MessagesP  │  │  ProfilePg  │   │
│  └──────┬──────┘  └──────┬──────┘  └─────────────┘  └──────┬──────┘   │
└─────────┼────────────────┼───────────────────────────────────┼─────────┘
          │                │                                   │
          ▼                ▼                                   ▼
┌─────────────────┐ ┌─────────────────┐              ┌─────────────────┐
│ LessonDetailPg  │ │ CourseListPage  │              │ EditProfilePage │
│ (lessonId)      │ │                 │              │ FeedbackPage    │
└────────┬────────┘ └────────┬────────┘              │ AboutPage       │
         │                   │                       └─────────────────┘
         ▼                   ▼
┌─────────────────┐ ┌─────────────────┐ ┌─────────────────┐
│ CourseDetailPg  │ │ ClassSelectorPg │ │ HomeworkListPg  │
│ (courseId)      │ │                 │ └────────┬────────┘
└────────┬────────┘ └─────────────────┘          │
         │                                       ▼
         ▼                              ┌─────────────────┐
┌─────────────────┐                     │ LessonDetailPg  │
│ LessonDetailPg  │                     │ (lessonId)      │
│ (lessonId)      │                     └─────────────────┘
└─────────────────┘

┌─────────────────────────────────────────────────────────────────────────┐
│                        Workspace 模块分支                                │
│                                                                         │
│  WorkspacePage ──┬──→ CourseListPage ──→ ClassSelector ──→ Course列表   │
│                  ├──→ CreateHomeworkPage ──→ HomeworkDetailPage(预览)   │
│                  └──→ HomeworkListPage ──→ LessonDetailPage             │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 2. API 端点清单

### 2.1 Lesson API

| 端点 | 方法 | 用途 | 返回数据 |
|------|------|------|---------|
| `/api/v1/lessons/homepage` | GET | 首页课时列表 | `List<Lesson>` |
| `/api/v1/lessons/{lessonId}` | GET | 课时详情 | `LessonDetail` |
| `/api/v1/lessons/works` | POST | 创建作业 | - |
| `/api/v1/lessons/myworks` | GET | 我的作业列表 | `List<Lesson>` |

### 2.2 Course API

| 端点 | 方法 | 用途 | 返回数据 |
|------|------|------|---------|
| `/api/v1/courses` | GET | 课程列表 | `List<Course>` |
| `/api/v1/courses/{courseId}` | GET | 课程详情(含章节) | `CourseDetail` |

### 2.3 Class API

| 端点 | 方法 | 用途 | 返回数据 |
|------|------|------|---------|
| `/api/v1/classes` | GET | 班级列表 | `List<ClassInfo>` |
| `/api/v1/classes/{classId}/members` | GET | 班级成员 | `ClassMembers` |
| `/api/v1/classes/{classId}/courses` | GET | 班级课程 | `List<Course>` |

---

## 3. 页面数据流详解

### 3.1 Home 模块

#### HomePage
```
┌─────────────────────────────────────────────────────────────────┐
│ HomePage                                                        │
├─────────────────────────────────────────────────────────────────┤
│ 数据来源: API 请求                                              │
│ API: GET /api/v1/lessons/homepage                               │
│ 触发时机: 页面首次加载 (HomeNotifier 构造函数)                   │
│ 刷新触发: 下拉刷新                                               │
├─────────────────────────────────────────────────────────────────┤
│ 传递给下游:                                                      │
│ • LessonDetailPage.fromLesson(lesson: lesson) ✅                │
│ • CourseDetailPage(courseId: firstLesson.courseId)              │
│ • CourseListPage() - 无参数                                      │
├─────────────────────────────────────────────────────────────────┤
│ ✅ 已优化: 传递完整 Lesson 对象，详情页立即显示基础信息          │
└─────────────────────────────────────────────────────────────────┘
```

#### LessonDetailPage
```
┌─────────────────────────────────────────────────────────────────┐
│ LessonDetailPage                                                │
├─────────────────────────────────────────────────────────────────┤
│ 入参方式:                                                        │
│ • LessonDetailPage.fromLesson(lesson) - 传完整对象 ✅ 推荐      │
│ • LessonDetailPage(lessonId, initialName) - 只传 ID             │
│ 数据来源: API 请求                                              │
│ API: GET /api/v1/lessons/{lessonId}                             │
│ 触发时机: 页面首次加载 (LessonDetailNotifier 构造函数)          │
├─────────────────────────────────────────────────────────────────┤
│ ✅ 已优化: 支持传入完整 Lesson 对象，立即显示基础信息            │
│ ✅ 调用方: HomePage, CourseLessonItem, HomeworkListPage         │
├─────────────────────────────────────────────────────────────────┤
│ 传递给下游:                                                      │
│ • CourseDetailPage(courseId: detail.courseId)                   │
└─────────────────────────────────────────────────────────────────┘
```

#### CourseDetailPage
```
┌─────────────────────────────────────────────────────────────────┐
│ CourseDetailPage                                                │
├─────────────────────────────────────────────────────────────────┤
│ 入参方式:                                                        │
│ • CourseDetailPage.fromCourse(course) - 传完整对象              │
│ • CourseDetailPage(courseId, initialName) - 只传 ID             │
│ 数据来源: API 请求                                              │
│ API: GET /api/v1/courses/{courseId}                             │
│ 触发时机: 页面首次加载 (CourseDetailNotifier 构造函数)          │
├─────────────────────────────────────────────────────────────────┤
│ ✅ 已优化: 切换课程时保留旧数据展示                              │
│ ✅ 支持传入完整 Course 对象（暂无调用方使用）                    │
├─────────────────────────────────────────────────────────────────┤
│ 传递给下游:                                                      │
│ • LessonDetailPage.fromLesson(lesson) ✅                        │
└─────────────────────────────────────────────────────────────────┘
```

### 3.2 Workspace 模块

#### WorkspacePage
```
┌─────────────────────────────────────────────────────────────────┐
│ WorkspacePage                                                   │
├─────────────────────────────────────────────────────────────────┤
│ 数据来源: 无 (纯导航页)                                         │
│ API: 无                                                         │
├─────────────────────────────────────────────────────────────────┤
│ 传递给下游:                                                      │
│ • CourseListPage() - 无参数                                      │
│ • CreateHomeworkPage() - 无参数                                  │
│ • HomeworkListPage() - 无参数                                    │
└─────────────────────────────────────────────────────────────────┘
```

#### HomeworkListPage
```
┌─────────────────────────────────────────────────────────────────┐
│ HomeworkListPage                                                │
├─────────────────────────────────────────────────────────────────┤
│ 数据来源: API 请求                                              │
│ API: GET /api/v1/lessons/myworks                                │
│ 触发时机: 页面首次加载                                          │
├─────────────────────────────────────────────────────────────────┤
│ 传递给下游:                                                      │
│ • LessonDetailPage.fromLesson(lesson) ✅                        │
├─────────────────────────────────────────────────────────────────┤
│ ✅ 已优化: 传递完整 Lesson 对象，详情页立即显示基础信息          │
└─────────────────────────────────────────────────────────────────┘
```

#### CreateHomeworkPage
```
┌─────────────────────────────────────────────────────────────────┐
│ CreateHomeworkPage                                              │
├─────────────────────────────────────────────────────────────────┤
│ 数据来源: 多个 API 请求                                         │
│ API:                                                            │
│ • GET /api/v1/classes (班级列表)                                │
│ • GET /api/v1/classes/{classId}/courses (班级课程)              │
│ • POST /api/v1/lessons/works (提交作业)                         │
│ 触发时机:                                                        │
│ • 班级: 选择班级时请求                                           │
│ • 课程: 选择班级后自动请求                                       │
├─────────────────────────────────────────────────────────────────┤
│ 特殊功能:                                                        │
│ • 草稿保存 (本地存储)                                            │
│ • 草稿恢复                                                       │
└─────────────────────────────────────────────────────────────────┘
```

### 3.3 Profile 模块

#### ProfilePage
```
┌─────────────────────────────────────────────────────────────────┐
│ ProfilePage                                                     │
├─────────────────────────────────────────────────────────────────┤
│ 数据来源: AuthState (authProvider)                              │
│ API: 进入页面时调用 refreshUserInfo()                           │
│ 触发时机: initState → addPostFrameCallback                      │
├─────────────────────────────────────────────────────────────────┤
│ ✅ 已优化: 使用 AuthState 缓存的用户信息                        │
│ ✅ 进入页面时后台刷新，UI 立即显示缓存数据                       │
└─────────────────────────────────────────────────────────────────┘
```

---

## 4. 实体字段对比

### 4.1 Lesson vs LessonDetail

| 字段 | Lesson (列表) | LessonDetail (详情) | 说明 |
|------|--------------|-------------------|------|
| id | ✅ | ✅ | |
| name | ✅ | ✅ | |
| lessonType | ✅ | ✅ | |
| discussMode | ✅ | ✅ | |
| classId | ✅ | ✅ | |
| className | ❌ | ✅ | **详情额外** |
| courseId | ✅ | ✅ | |
| courseName | ✅ | ✅ | |
| chapterId | ✅ | ✅ | |
| chapterName | ✅ (可选) | ✅ | |
| teacher | ✅ | ✅ | |
| seniorTeacher | ✅ | ✅ | |
| assistantTeacher | ✅ | ✅ | |
| startTime | ✅ | ✅ | |
| endTime | ✅ | ✅ | |
| duration | ✅ | ✅ | |
| status | ✅ | ✅ | |
| liveLink | ✅ | ✅ | |
| liveProvider | ✅ | ✅ | |
| **description** | ❌ | ✅ | **详情额外** |
| **sort** | ❌ | ✅ | **详情额外** |
| **attachments** | ❌ | ✅ | **详情额外** |
| **content** | ❌ | ✅ | **详情额外** |
| **remark** | ❌ | ✅ | **详情额外** |

**结论**: 列表页有 ~80% 的字段，详情页只额外需要 5 个字段。

### 4.2 Course vs CourseDetail

| 字段 | Course (列表) | CourseDetail (详情) | 说明 |
|------|--------------|-------------------|------|
| id | ✅ | ✅ | |
| name | ✅ | ✅ | |
| classId | ✅ | ✅ | |
| className | ✅ | ✅ | |
| status | ✅ | ✅ | |
| **description** | ❌ | ✅ | **详情额外** |
| **startDate** | ❌ | ✅ | **详情额外** |
| **endDate** | ❌ | ✅ | **详情额外** |
| **chapters** | ❌ | ✅ | **详情额外** |

**结论**: 列表页字段很少，详情页的 chapters 是关键数据。

---

## 5. 优化状态总结

### 5.1 已完成的优化 ✅

| 场景 | 实现方式 | 状态 |
|------|---------|------|
| HomePage → LessonDetailPage | `LessonDetailPage.fromLesson(lesson)` | ✅ 已实现 |
| HomeworkListPage → LessonDetailPage | `LessonDetailPage.fromLesson(lesson)` | ✅ 已实现 |
| CourseDetailPage → LessonDetailPage | `LessonDetailPage.fromLesson(lesson)` | ✅ 已实现 |
| CourseDetailPage 切换课程 | 保留旧数据展示 | ✅ 已实现 |

### 5.2 必须请求 API 的场景

| 场景 | 原因 |
|------|------|
| LessonDetailPage 加载 | 需要 content, attachments, description |
| CourseDetailPage 加载 | 需要 chapters (课节列表) |
| CreateHomeworkPage 选班级 | 需要获取班级对应的课程列表 |

### 5.3 当前数据传递模式

```dart
// ✅ 已实现: 使用命名构造器传完整对象
Navigator.push(
  MaterialPageRoute(
    builder: (_) => LessonDetailPage.fromLesson(lesson: lesson),
  ),
);

// 详情页支持两种构造方式:
class LessonDetailPage {
  // 推荐: 从完整数据进入
  const LessonDetailPage.fromLesson({required Lesson this.lesson});

  // 兼容: 从 ID 进入
  const LessonDetailPage({required int this.lessonId, this.initialName});
}
```

### 5.4 当前数据流架构

```
┌─────────────────────────────────────────────────────────────────┐
│ 当前数据流 (已优化)                                              │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  列表页 (API) ──传完整对象──→ 详情页                             │
│       │                          │                               │
│       │                          ├─ 立即显示基础信息 ✅           │
│       │                          ├─ 后台请求额外字段              │
│       │                          └─ 更新显示                      │
│                                                                  │
│  已实现:                                                         │
│  • HomePage → LessonDetailPage ✅                               │
│  • HomeworkListPage → LessonDetailPage ✅                       │
│  • CourseDetailPage → LessonDetailPage ✅                       │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 6. API 请求时机汇总表

| 页面 | 触发时机 | API | 可优化 |
|------|---------|-----|--------|
| HomePage | 首次加载/下拉刷新 | /lessons/homepage | - |
| LessonDetailPage | 首次加载/刷新 | /lessons/{id} | ✅ 可接受初始对象 |
| CourseDetailPage | 首次加载/切换课程 | /courses/{id} | ✅ 可接受初始对象 |
| CourseListPage | 首次加载 | /courses | - |
| HomeworkListPage | 首次加载/下拉刷新 | /lessons/myworks | - |
| CreateHomeworkPage | 选择班级 | /classes | - |
| CreateHomeworkPage | 选择班级后 | /classes/{id}/courses | - |
| ProfilePage | 进入页面 | 刷新用户信息 | ✅ 已优化 |

---

## 7. 重构实施记录

### Phase 1: 数据传递优化 ✅ 已完成

1. **LessonDetailPage 支持初始对象** ✅
   - 新增命名构造器 `LessonDetailPage.fromLesson(lesson)`
   - HomePage, HomeworkListPage, CourseLessonItem 已改为传递完整对象
   - Provider 逻辑: 有初始数据时先设置，再后台刷新

2. **CourseDetailPage 支持初始对象** ✅
   - 新增命名构造器 `CourseDetailPage.fromCourse(course)`
   - 切换课程时保留旧数据展示

### Phase 2: Provider 逻辑 ✅ 已完成

```dart
// 已实现: LessonDetailPage 命名构造器
class LessonDetailPage {
  // 推荐: 从完整 Lesson 对象进入，立即显示基础信息
  const LessonDetailPage.fromLesson({required Lesson this.lesson});

  // 兼容: 从 ID 进入，需要加载
  const LessonDetailPage({required int this.lessonId, this.initialName});
}
```

---

## 8. 未涉及的场景

以下场景当前不使用 shared 数据层，保持现状：

- **IM 模块**: 使用 SharedDatabase + XMPP
- **Auth 模块**: 使用独立的 AuthRepository + SecureStorage
- **主题/语言设置**: 使用 SharedPreferences

---

**文档状态**: ✅ 已完成（2025-12-08）
**实施结果**: Phase 1 数据传递优化已全部完成
