# 工作台模块 (Workbench)

> 更新: 2025-01-14
> 模块路径: `lib/features/workspace/`
> Figma: [工作台设计稿](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1294-12150&m=dev)

---

## 概述

工作台模块是教师端的核心功能区域，提供课程管理、教学反馈、资料中心等业务功能。学生端对应位置显示「学习」Tab，展示课程列表。

## 模块结构

```
lib/features/workspace/
├── data/
│   ├── models/              # DTO 数据模型
│   └── repositories/        # 仓库实现
├── domain/
│   ├── entities/            # 业务实体
│   └── repositories/        # 仓库接口
└── presentation/
    ├── mixins/              # 页面 Mixin
    ├── pages/               # 页面组件
    └── widgets/             # UI 组件
```

## 功能模块

| 模块 | 文档 | 状态 | 说明 |
|------|------|------|------|
| 课程列表 | [course-list.md](./course-list.md) | ✅ | 课程展示与管理 |
| 教学反馈 | [teaching-feedback.md](./teaching-feedback.md) | ✅ | 教学问题反馈 |
| 资料中心 | [resource-center.md](./resource-center.md) | ✅ | 文档资料管理 |
| 作业管理 | - | ✅ | 作业创建与批改 |
| 班级管理 | - | ✅ | 班级学员管理 |

## 用户角色视图

### 教师端 (工作台 Tab)
入口：底部导航栏「工作台」

| 功能区块 | 描述 |
|----------|------|
| 课程列表 | 查看授课课程 |
| 班级管理 | 查看班级学员 |
| 作业管理 | 创建/批改作业 |
| 教学反馈 | 提交教学问题 |
| 资料中心 | 查看/下载资料 |

### 学生端 (学习 Tab)
入口：底部导航栏「学习」

| 功能区块 | 描述 |
|----------|------|
| 课程列表 | 查看已报名课程 |
| 资料中心 | 查看/下载资料 |

## 关键页面

| 页面 | 文件 | 说明 |
|------|------|------|
| 工作台主页 | `workspace_page.dart` | 功能入口页 |
| 课程列表 | `course_list_page.dart` | 课程列表页 |
| 课程菜单 | `course_menu_page.dart` | 课程选择页 |
| 班级课程 | `class_course_list_page.dart` | 班级课程管理 |
| 班级选择 | `class_selector_page.dart` | 班级选择器 |
| 作业列表 | `homework_list_page.dart` | 作业列表页 |
| 创建作业 | `create_homework_page.dart` | 作业创建表单 |
| 作业详情 | `homework_detail_page.dart` | 作业详情页 |
| 教学反馈 | `teaching_feedback_page.dart` | 反馈提交页 |
| 反馈列表 | `feedback_list_page.dart` | 反馈管理页 |
| 资料中心 | `resource_center_page.dart` | 资料列表页 |
| 我的课表 | `my_schedule_page.dart` | 个人课表 |
| 团队课表 | `team_schedule_page.dart` | 团队课表 |

## Figma 设计稿索引

| Node ID | 名称 | 说明 |
|---------|------|------|
| 1267:8946 | 教师端 | 分区标题 |
| 1294:12150 | 工作台 | 教师工作台主页 |
| 1295:12269 | 选择班级 | 班级选择器 |
| 1295:12494 | 班级总览 | 班级数据概览 |
| 1295:13296 | 学员详情 | 学员信息详情 |
| 1295:13494 | 课程详情 | 课程管理详情 |
| 1295:13868 | 新建作业 | 创建作业表单 |

## 权限控制

```dart
// lib/features/workspace/presentation/pages/workspace_page.dart
final isTeacher = ref.watch(isTeacherProvider);
final isAdmin = ref.watch(isAdminProvider);
final isSeniorTeacher = ref.watch(isSeniorTeacherProvider);

// 管理员和高级教师可查看反馈列表
final showViewFeedback = isAdmin || isSeniorTeacher;
```

| Provider | 说明 |
|----------|------|
| `isTeacherProvider` | 是否为教师角色 |
| `isAdminProvider` | 是否为管理员 |
| `isSeniorTeacherProvider` | 是否为高级教师/大使 |

## API 端点汇总

| API | 方法 | 说明 |
|-----|------|------|
| `/api/v1/courses` | GET | 获取课程列表 |
| `/api/v1/classes` | GET | 获取班级列表 |
| `/api/v1/classes/:id/students` | GET | 获取班级学员 |
| `/api/v1/homeworks` | GET/POST | 作业增删改查 |
| `/api/v1/teaching-feedbacks` | GET/POST | 教学反馈 |
| `/api/v1/documents` | GET | 获取文档列表 |

## 路由配置

```dart
// lib/app/router/route_names.dart
static const workspace = '/workspace';
static const courseList = '/workspace/courses';
static const classList = '/workspace/classes';
static const resourceCenter = '/workspace/resources';
static const teachingFeedback = '/workspace/feedback';
static const createHomework = '/workspace/homework/create';
```

---

## 相关文档

### 模块文档
- [课程列表](./course-list.md)
- [教学反馈](./teaching-feedback.md)
- [资料中心](./resource-center.md)

### 设计参考
- [Figma 设计稿索引](../../guides/FIGMA_PAGE_INDEX.md)

### OpenSpec 归档
- [工作台模块归档](../../../../openspec/archive/2025-01-workbench/)
