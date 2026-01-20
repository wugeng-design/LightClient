# 教学反馈模块

> 更新: 2025-01-14
> 状态: ✅ 已实现
> 模块路径: `lib/features/workspace/`

---

## 概述

教学反馈模块允许学生和教师提交教学过程中遇到的问题，管理员和高级教师可查看和管理反馈列表。

## 功能清单

| 功能 | 状态 | 角色 | 说明 |
|------|------|------|------|
| 提交教学反馈 | ✅ | 学生/教师 | 选择类型、描述问题 |
| 查看反馈列表 | ✅ | 管理员/高级教师 | 分页展示所有反馈 |
| 反馈详情 | ✅ | 管理员/高级教师 | 查看完整反馈内容 |
| 状态管理 | ✅ | 系统 | 待处理/处理中/已完成/已关闭 |

## 反馈类型

```dart
enum TeachingFeedbackType {
  courseContent,      // 课程内容
  teacherAndTeaching, // 老师及授课
  learningEffect,     // 学习效果
  courseOperation,    // 课程运营
  serviceAndSupport,  // 服务与支持
  otherSuggestion,    // 其他建议
}
```

## 反馈状态流转

```
pending → processing → completed
                    ↘ closed
```

| 状态 | 说明 |
|------|------|
| `pending` | 待处理 - 新提交的反馈 |
| `processing` | 处理中 - 管理员已开始处理 |
| `completed` | 已完成 - 问题已解决 |
| `closed` | 已关闭 - 无需处理或取消 |

## 关键文件

### 表现层
| 文件 | 说明 |
|------|------|
| `presentation/pages/teaching_feedback_page.dart` | 教学反馈提交页面 |
| `presentation/pages/feedback_list_page.dart` | 反馈列表页面 |

### 领域层
| 文件 | 说明 |
|------|------|
| `domain/entities/feedback_item.dart` | 反馈实体定义 |
| `domain/repositories/teaching_feedback_repository.dart` | 仓库接口 |

### 数据层
| 文件 | 说明 |
|------|------|
| `data/repositories/teaching_feedback_repository_impl.dart` | 仓库实现 |
| `data/models/teaching_feedback_dto.dart` | 数据传输对象 |

## FeedbackItem 实体

```dart
class FeedbackItem {
  final int id;
  final TeachingFeedbackType? teachingType;
  final String description;
  final String submitterName;
  final String? submitterEmail;
  final int submittedAt;
  final List<String> images;
  final String? logUrl;
  final FeedbackStatus status;
}
```

## 用户角色权限

| 角色 | 提交反馈 | 查看列表 | 管理反馈 |
|------|----------|----------|----------|
| 学生 | ✅ | ❌ | ❌ |
| 教师 | ✅ | ❌ | ❌ |
| 高级教师 | ✅ | ✅ | ❌ |
| 管理员 | ✅ | ✅ | ✅ |

## Figma 设计稿

| Node ID | 名称 | 说明 | 链接 |
|---------|------|------|------|
| 1282:10322 | 问题反馈 | 反馈表单空白 | [Figma](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1282-10322&m=dev) |
| 1282:10358 | 问题反馈 | 反馈表单已填写 | [Figma](https://www.figma.com/design/vXH8BvOQRuSUy2YmCefpXX/?node-id=1282-10358&m=dev) |

## API 依赖

| API | 方法 | 说明 |
|-----|------|------|
| `/api/v1/teaching-feedbacks` | POST | 提交教学反馈 |
| `/api/v1/teaching-feedbacks` | GET | 获取反馈列表 |
| `/api/v1/teaching-feedbacks/:id` | GET | 获取反馈详情 |
| `/api/v1/teaching-feedbacks/:id/status` | PUT | 更新反馈状态 |

## 表单验证规则

| 字段 | 规则 |
|------|------|
| 反馈类型 | 必填 |
| 问题描述 | 必填，最大 500 字符 |
| 截图 | 暂不支持（已隐藏） |

---

## 与问题反馈的区别

| 维度 | 问题反馈 | 教学反馈 |
|------|----------|----------|
| 入口位置 | 个人中心 | 学习/工作台 |
| 提交角色 | 所有用户 | 学生和教师 |
| 反馈类型 | App 功能问题 | 教学过程问题 |
| 模块路径 | `lib/features/profile/` | `lib/features/workspace/` |

---

## 相关文档

- [工作台模块概览](./README.md)
- [课程列表模块](./course-list.md)
- [资料中心模块](./resource-center.md)
