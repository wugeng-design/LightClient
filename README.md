# AriseEdx iOS/macOS 应用

> Flutter 多平台应用，支持 iOS 和 macOS

## 目录结构

```
arise_edx-appstore/
├── .buildnumber              # Build 号管理文件（提交到 Git）
├── scripts/                  # 构建和工具脚本
│   ├── build_with_version.sh        # 自动递增并构建
│   ├── increment_build_number.sh    # 递增 Build 号
│   ├── get_build_number.sh          # 获取 Build 号
│   └── verify_build_config.sh       # 验证构建配置
├── docs/                     # 文档
│   └── VERSION_MANAGEMENT.md        # 版本号管理规范
├── ios/                      # iOS 项目
│   └── Flutter/
│       ├── Environments/             # 环境配置
│       │   ├── Debug-Dev.xcconfig
│       │   ├── Profile-Staging.xcconfig
│       │   └── Release-Production.xcconfig
│       ├── Debug.xcconfig
│       ├── Profile.xcconfig
│       └── Release.xcconfig
└── macos/                    # macOS 项目
    └── Flutter/
        ├── Environments/             # 环境配置
        └── Flutter-*.xcconfig
```

## 快速开始

### 构建应用

```bash
# Staging 环境（TestFlight 内测）
scripts/build_with_version.sh staging

# Production 环境（正式发布）
scripts/build_with_version.sh production

# Dev 环境（开发测试）
scripts/build_with_version.sh dev
```

### 验证构建

```bash
# 验证构建配置
scripts/verify_build_config.sh build/ios/iphoneos/Runner.app
```

### Build 号管理

```bash
# 手动递增 Build 号
scripts/increment_build_number.sh staging

# 查看当前 Build 号
scripts/get_build_number.sh staging
```

## 环境配置

| 环境 | Build 号范围 | 构建模式 | Bundle ID |
|------|-------------|----------|-----------|
| **Dev** | 10000-99999 (5位) | Debug | com.light.v1.dev |
| **Staging** | 1000-9999 (4位) | Profile | com.light.v1.staging |
| **Production** | 100-999 (3位) | Release | com.light.v1 |

### 设计原则

- ✅ **显示名称统一**: 所有环境都显示 "Arise Edx"
- ✅ **Bundle ID 区分**: 可同时安装多个环境
- ✅ **Build 号位数**: 一眼识别环境（3/4/5 位）
- ✅ **App Store 友好**: 符合审核规范

## 发布流程

### TestFlight 内测（Staging）

```bash
# 1. 构建
scripts/build_with_version.sh staging

# 2. 验证
scripts/verify_build_config.sh build/ios/iphoneos/Runner.app

# 3. 提交 Build 号
git add .buildnumber
git commit -m "chore: bump staging build to $(scripts/get_build_number.sh staging)"

# 4. Archive（在 Xcode 中）
open ios/Runner.xcworkspace
# Product → Archive (使用 Profile Configuration)
```

### App Store 发布（Production）

```bash
# 1. 切换到 main 分支
git checkout main && git pull

# 2. 构建
scripts/build_with_version.sh production

# 3. 验证
scripts/verify_build_config.sh build/ios/iphoneos/Runner.app

# 4. 提交并打标签
git add .buildnumber
git commit -m "chore: bump production build to $(scripts/get_build_number.sh production)"
git tag -a "v1.0.0+$(scripts/get_build_number.sh production)" -m "Release v1.0.0"
git push && git push --tags

# 5. Archive（在 Xcode 中）
# Product → Archive (使用 Release Configuration)
```

## 详细文档

更多详细信息，请查看：
- [版本号管理规范](docs/VERSION_MANAGEMENT.md)

## 技术栈

- **Framework**: Flutter 3.38.5
- **Language**: Dart 3.10.4
- **iOS Deployment**: 13.0+
- **macOS Deployment**: 10.14+

## 多环境管理

使用 Xcode Build Configuration 和 xcconfig 实现：
- 自动选择环境变量（通过 DART_DEFINES）
- 自动设置 Bundle ID 后缀
- 统一的显示名称
- Build 号位数规则

详细配置说明：[docs/VERSION_MANAGEMENT.md](docs/VERSION_MANAGEMENT.md)
