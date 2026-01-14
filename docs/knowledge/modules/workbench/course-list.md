# 课程列表模块

> 更新: 2025-01-14
> 状态: ✅ 已实现
> 模块路径: `lib/features/workspace/`

---

## 概述

课程列表模块提供学生和教师查看课程的功能，支持多种课程类型展示、筛选和详情查看。

## 功能清单

| 功能 | 状态 | 说明 |
|------|------|------|
| 课程列表展示 | ✅ | 支持分页加载 |
| 课程分类筛选 | ✅ | 按类型筛选 |
| 课程详情 | ✅ | 直播/录播/图文课详情 |
| 班级课程列表 | ✅ | 教师端班级课程管理 |
| 课程选择器 | ✅ | 带选择器的课程列表 |

## 课程类型

| 类型 | 图标 | 说明 |
|------|------|------|
| 直播课 | 🔴 | 实时直播课程 |
| 录播课 | 📹 | 预录制视频课程 |
| 图文课 | 📄 | 图文教程课程 |
| 讨论课 | 💬 | 互动讨论课程 |
| 作业 | 📝 | 课后作业 |

## 关键文件

### 页面层
| 文件 | 说明 |
|------|------|
| `presentation/pages/course_list_page.dart` | 课程列表主页 |
| `presentation/pages/course_menu_page.dart` | 课程菜单入口 |
| `presentation/pages/class_course_list_page.dart` | 班级课程列表 |
| `presentation/pages/class_courses_page.dart` | 班级课程页面 |

### 数据层
| 文件 | 说明 |
|------|------|
| `data/repositories/schedule_repository_impl.dart` | 课程数据仓库实现 |
| `domain/repositories/schedule_repository.dart` | 课程仓库接口 |
| `domain/entities/teaching_schedule.dart` | 教学日程实体 |

## Figma 设计稿

| Node ID | 名称 | 说明 | 链接 |
|---------|------|------|------|
| 1167:14152 | 全部课程 | 课程列表 | [Figma](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1167-14152&m=dev) |
| 1282:9871 | 全部课程(2.0) | 新版课程列表 | [Figma](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1282-9871&m=dev) |
| 1295:12337 | 全部课程 | 带选择器 | [Figma](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1295-12337&m=dev) |
| 1167:13109 | 图文详情 | 图文课详情 | [Figma](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1167-13109&m=dev) |
| 1161:12574 | 直播课详情 | 可进入直播 | [Figma](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1161-12574&m=dev) |
| 1161:12626 | 录播详情 | 录播课详情 | [Figma](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1161-12626&m=dev) |

## 用户角色差异

### 学生端
- 查看已报名课程列表
- 进入课程详情学习
- 查看课程进度

### 教师端
- 查看授课课程列表
- 管理班级课程
- 查看学员学习情况

## API 依赖

| API | 方法 | 说明 |
|-----|------|------|
| `/api/v1/courses` | GET | 获取课程列表 |
| `/api/v1/courses/:id` | GET | 获取课程详情 |
| `/api/v1/classes/:id/courses` | GET | 获取班级课程 |

---

## 相关文档

- [工作台模块概览](./README.md)
- [教学反馈模块](./teaching-feedback.md)
- [资料中心模块](./resource-center.md)
