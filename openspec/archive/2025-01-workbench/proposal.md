# Change: 工作台模块

> 范围: 前端
> 优先级: P0
> 更新: 2025-01-14
> 状态: ✅ 已归档 (2025-01-14)
> 归档原因: 核心功能已实现

---

## 概述

工作台模块整合了教师端核心业务功能，包括课程列表、教学反馈、资料中心等。

## 功能组成

```
工作台 (Workbench)
├─ 课程列表 (Course List)
│   ├─ 课程展示与筛选
│   ├─ 课程详情（直播/录播/图文）
│   └─ 班级课程管理
├─ 教学反馈 (Teaching Feedback)
│   ├─ 反馈提交表单
│   ├─ 反馈列表管理
│   └─ 状态流转
└─ 资料中心 (Resource Center)
    ├─ 文档列表/文件夹导航
    ├─ 图片预览/缩放
    ├─ PDF 预览
    └─ 文件下载
```

---

## 一、课程列表

### 已完成功能
- [x] 课程列表展示（分页加载）
- [x] 课程分类筛选
- [x] 课程详情（直播/录播/图文）
- [x] 班级课程列表
- [x] 课程选择器

### 关键文件
- `lib/features/workspace/presentation/pages/course_list_page.dart`
- `lib/features/workspace/presentation/pages/course_menu_page.dart`
- `lib/features/workspace/presentation/pages/class_course_list_page.dart`

---

## 二、教学反馈

### 已完成功能
- [x] 反馈提交页面（类型选择、描述输入）
- [x] 反馈列表页面（分页展示、详情弹窗）
- [x] 角色权限控制（学生/教师提交，管理员/高级教师查看）

### 待后续迭代
- [ ] 图片上传（已隐藏）
- [ ] 反馈状态管理（待处理/处理中/已完成/已关闭）

### 关键文件
- `lib/features/workspace/presentation/pages/teaching_feedback_page.dart`
- `lib/features/workspace/presentation/pages/feedback_list_page.dart`
- `lib/features/workspace/domain/entities/feedback_item.dart`

---

## 三、资料中心

### 已完成功能
- [x] 资料列表页面
- [x] 文件夹导航
- [x] 图片预览组件（PhotoView）
- [x] 图片缩放查看
- [x] PDF 预览（pdfrx）
- [x] 文件下载功能
- [x] 下载进度展示
- [x] 空状态/加载状态

### 待后续迭代
- [ ] 资料分类筛选
- [ ] 资料搜索
- [ ] 图片加载优化（缓存）
- [ ] 视频播放器集成
- [ ] Cloudflare 视频适配

### 关键文件
- `lib/features/workspace/presentation/pages/resource_center_page.dart`
- `lib/features/workspace/domain/entities/document.dart`

---

## Technical Notes

- 图片：对象存储私有读需签名 URL
- 视频：需适配 Cloudflare 视频点播（待后端 API）
- 权限：基于 `isTeacherProvider`、`isAdminProvider`、`isSeniorTeacherProvider`

## Owner

- **负责人**: Daniel (前端)

---

## 相关文档

| 文档 | 路径 |
|------|------|
| 模块概览 | `docs/knowledge/modules/workbench/README.md` |
| 课程列表 | `docs/knowledge/modules/workbench/course-list.md` |
| 教学反馈 | `docs/knowledge/modules/workbench/teaching-feedback.md` |
| 资料中心 | `docs/knowledge/modules/workbench/resource-center.md` |

## 代码路径

```
lib/features/workspace/
├── data/
│   ├── models/
│   └── repositories/
├── domain/
│   ├── entities/
│   └── repositories/
└── presentation/
    ├── mixins/
    ├── pages/
    └── widgets/
```
