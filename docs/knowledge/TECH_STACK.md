# 技术栈共享资源

## 🚀 核心技术栈

### 前端框架
- **Flutter**: 3.30.0-1.0.pre.525 (master channel)
- **Dart**: 3.8.0 (build 3.8.0-149.0.dev)
- **UI框架**: Material Design 3

### 状态管理和路由
- **Riverpod**: ^2.6.1 - 状态管理和依赖注入
- **GoRouter**: ^14.2.7 - 声明式路由管理

### 网络和存储
- **Dio**: ^5.7.0 - HTTP客户端
- **SharedPreferences** - 本地存储
- **flutter_secure_storage** - 安全存储

### 响应式设计
- **responsive_framework**: ^1.4.0 - 响应式框架
- **auto_size_text**: ^3.0.0 - 自适应文字

## 🏗️ 平台配置

### Android配置
- **compileSdk**: 35 (Android 15)
- **minSdk**: 30 (Android 11) - 覆盖~70%用户
- **targetSdk**: 35 (Android 15)

### iOS配置
- **最低系统版本**: 13.0
- **构建工具**: Xcode 15.x
- **Swift版本**: 5.10+
- **架构**: 设备 arm64；模拟器 x86_64/arm64

## 🎨 设计系统

### 响应式断点
使用840dp作为统一断点。

详见 [开发规范指南 - 响应式设计](./guides/DEVELOPMENT_GUIDE.md#响应式设计)

### 设计理念
- **极简二分法** - 简洁明了的设计风格
- **响应式布局** - 适配不同设备尺寸
- **权限控制** - 基于角色的访问控制

## 📋 使用说明

### 引用方式
在其他文档中引用此技术栈信息：
```markdown
详见 [技术栈共享资源](../shared/tech-stack.md)
```

### 更新原则
- 技术栈变更时，只需更新此文件
- 其他文档通过引用保持同步
- 确保版本信息的一致性

---
**最后更新**: 2025-01-23
