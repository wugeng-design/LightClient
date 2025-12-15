# Workspace 模块

工作台模块，老师和学生看到不同的视图。

## 目录结构

```
workspace/
├── di/                    # 依赖注入
├── presentation/
│   ├── pages/
│   │   ├── workspace_page.dart       # 工作台主页
│   │   ├── course_list_page.dart     # 课程列表
│   │   ├── create_homework_page.dart # 新建作业
│   │   └── homework_list_page.dart   # 作业列表
│   ├── providers/                    # 状态管理
│   └── widgets/                      # UI 组件
└── README.md
```

## 主要功能

### 老师视图
- 课程列表入口
- 新建作业入口
- 作业列表入口

### 学生视图
- 空状态占位（后续扩展）

## 角色判断

```dart
// 老师角色
isTeacher = roles.contains('teacher') ||
            roles.contains('senior_teacher') ||
            roles.contains('admin') ||
            roles.contains('super_admin');

// 学生角色
isStudent = !isTeacher &&
            (roles.contains('student') ||
             roles.contains('class_monitor'));
```

## 数据流

```
WorkspacePage
  → ref.watch(workspaceProvider)
  → 根据角色显示不同视图
```

## Figma 设计稿

- [工作台](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1294-12150&m=dev)
