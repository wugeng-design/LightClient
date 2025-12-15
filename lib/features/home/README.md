# Home 模块

首页模块，显示用户的小节列表和课程入口。

## 目录结构

```
home/
├── di/                    # 依赖注入
├── presentation/
│   ├── pages/
│   │   └── home_page.dart      # 首页
│   ├── providers/              # 状态管理
│   └── widgets/                # UI 组件
└── README.md
```

## 主要功能

- 显示今日/近期小节列表
- 小节卡片（4种类型：直播/录播/图文/讨论）
- 跳转到课程详情
- 跳转到小节详情

## 数据流

```
HomePage
  → ref.watch(homeProvider)
  → lessonRepository.getHomepageLessons()
  → GET /api/v1/lessons/homepage
```

## 相关页面

- `LessonDetailPage` - 小节详情（在本模块或 shared）
- `CourseDetailPage` - 课程详情（在本模块或 shared）

## Figma 设计稿

- [首页布局](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1156-8538&m=dev)
- [小节卡片](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1267-9103&m=dev)
