# AriseEdx

> 🎓 现代化教育应用 - 基于Flutter的跨平台学习管理系统

AriseEdx是一个采用Clean Architecture架构的现代化教育应用，提供课程管理、即时通讯、在线学习等功能。

## ✨ 主要功能

- 📚 **课程管理** - 课程浏览、学习进度跟踪
- 💬 **即时通讯（IM）** - 基于XMPP协议的实时消息系统
- 👥 **班级管理** - 班级、成员和权限管理
- 📅 **日程安排** - 课程日程和学习计划
- 🏠 **首页工作台** - 个性化学习仪表盘

## 🛠️ 技术栈

- **Flutter** 3.30.0 - 跨平台UI框架
- **Riverpod** - 状态管理和依赖注入
- **GoRouter** - 声明式路由管理
- **Dio** - HTTP网络请求
- **Drift** - 类型安全的本地数据库
- **XMPP** - 即时通讯协议（whixp库）

## 🚀 快速开始

### 环境要求
- Flutter 3.30.0 或更高版本
- Dart 3.5.0 或更高版本

### 安装依赖
```bash
flutter pub get
```

### 运行应用
```bash
flutter run
```

### 测试账号
- **管理员**: `admin@ariseedx.com` / `admin123`
- **教师**: `teacher@ariseedx.com` / `teacher123`
- **学生**: `student@ariseedx.com` / `student123`

## 📖 完整文档

完整的项目文档请查看：**[docs/README.md](../docs/README.md)**

包含以下内容：
- 🏗️ 架构设计和开发规范
- 📡 API文档和接口说明
- 🎯 功能模块实现指南
- 📚 学习资料和技术研究

## 🏗️ 项目结构

```
arise_edx/
├── lib/
│   ├── core/          # 核心功能（网络、存储、错误处理等）
│   ├── features/      # 功能模块（auth、im、course等）
│   └── shared/        # 共享组件和工具
├── test/              # 单元测试和集成测试
└── docs/              # 完整项目文档
```

## 📝 开发指南

- [快速开始指南](./knowledge/QUICK_START.md) - 新手入门
- [开发规范](./knowledge/guides/DEVELOPMENT_GUIDE.md) - 代码规范和最佳实践
- [架构设计](./knowledge/architecture/ARCHITECTURE.md) - 项目架构说明

## 🤝 贡献

详见项目文档中的开发规范和Git工作流指南。

## 📄 许可证

Copyright © 2024 AriseEdx Team
