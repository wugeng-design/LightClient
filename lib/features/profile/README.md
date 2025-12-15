# Profile 模块

个人中心模块，显示用户信息和设置项。

## 目录结构

```
profile/
├── di/                    # 依赖注入
├── presentation/
│   ├── pages/
│   │   ├── profile_page.dart    # 个人中心主页
│   │   └── feedback_page.dart   # 问题反馈
│   ├── providers/               # 状态管理
│   └── widgets/                 # UI 组件
└── README.md
```

## 主要功能

- 显示用户头像、昵称、角色
- 设置项列表
  - 修改密码（复用 auth 模块）
  - 问题反馈
  - 关于我们
- 退出登录

## 数据流

```
ProfilePage
  → ref.watch(profileProvider)
  → ref.watch(authProvider) // 获取用户信息
```

## 相关页面

- `ChangePasswordPage` - 复用 auth 模块
- `FeedbackPage` - 问题反馈（本模块）

## Figma 设计稿

- [个人中心](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1282-10228&m=dev)
- [问题反馈](https://www.figma.com/design/11pWTp5EP0VITwCsLNwhbK/?node-id=1282-10322&m=dev)
