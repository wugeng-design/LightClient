# AriseEdx - 闭环式教学平台

> Light - 集教学、管理、互动于一体的闭环式教学平台
>
> Flutter 多平台应用，支持 iOS、Android、macOS

## 项目概况

| 指标 | 数值 |
|------|------|
| **Dart 文件数** | 536+ |
| **核心模块** | auth, home, im_v2, messages, profile, schedule, workspace |
| **架构** | Clean Architecture (Domain/Data/Presentation) |
| **状态管理** | Riverpod |
| **数据库** | Drift (SQLite) |
| **IM 通信** | whixp (XMPP) |

## 目录结构

```
arise_edx/
├── .buildnumber              # Build 号管理文件
├── .claude/                  # Claude Code 工作空间配置
│   ├── skills/               # 14个专用 Skills
│   └── rules/                # 开发规则 (设计系统, Worktree)
├── scripts/                  # 构建和工具脚本
│   ├── ci/
│   │   ├── quick_build.sh    # 快速后台打包（主要构建工具）
│   │   ├── generate_secrets.sh  # 生成密钥配置
│   │   └── lib/              # 构建工具库（版本/签名/打包）
│   ├── verify_build_config.sh  # 验证构建配置
│   └── log-filter.sh         # 日志过滤工具
├── openspec/                 # OpenSpec 变更管理
│   ├── changes/              # 活跃变更提案
│   ├── archive/              # 已完成变更
│   └── project.md            # 项目配置
├── docs/                     # 文档中心
│   ├── PROJECT_STATUS.md     # 项目状态与导航
│   ├── FEATURE_STATUS.md     # 功能清单
│   ├── api/                  # API 文档
│   ├── architecture/         # 架构文档
│   └── knowledge/            # 知识库
├── lib/                      # 源代码
│   ├── core/                 # 核心层 (themes, config, utils)
│   ├── shared/               # 共享层 (widgets, services)
│   └── features/             # 功能模块
│       ├── auth/
│       ├── home/
│       ├── im_v2/            # IM 模块 (Clean Architecture)
│       ├── messages/
│       ├── profile/
│       ├── schedule/
│       └── workspace/
├── ios/                      # iOS 项目
├── android/                  # Android 项目
└── macos/                    # macOS 项目
```

## 快速开始

### 开发环境

```bash
# 安装依赖
flutter pub get

# 运行 Dev 环境
flutter run --dart-define=SERVER_ENV=dev

# 运行 Staging 环境
flutter run --dart-define=SERVER_ENV=staging

# 运行 Production 环境（默认）
flutter run --dart-define=SERVER_ENV=prod
# 或简写（prod 是默认值）
flutter run
```

### 构建应用

```bash
# 快速构建（交互式）
scripts/quick_build.sh

# 内测包（显示调试功能）
scripts/quick_build.sh all --release --internal

# 正式发布包（隐藏调试功能）
scripts/quick_build.sh all --release

# 查看构建状态
scripts/quick_build.sh status
```

### 代码生成

```bash
# Drift 数据库代码生成
flutter pub run build_runner build --delete-conflicting-outputs

# 监听文件变化自动生成
flutter pub run build_runner watch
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

### TestFlight 内测
```bash
# 1. 构建内测包（显示调试功能）
scripts/quick_build.sh all --release --internal --upload

# 2. 查看构建状态
scripts/quick_build.sh status
```

### App Store 发布
```bash
# 1. 切换到 main 分支
git checkout main && git pull

# 2. 构建正式包（隐藏调试功能）
scripts/quick_build.sh all --release

# 3. 验证构建配置
scripts/verify_build_config.sh build_output/ios/Runner.ipa

# 4. 提交 Build 号并打版本标签
git add .buildnumber
git commit -m "chore: bump build number for release"
git tag -a "v1.0.0" -m "Release v1.0.0"
git push && git push --tags

# 5. 手动上传到 App Store Connect（或使用 --upload）
```

详细选项和配置见 [VERSION_MANAGEMENT.md](docs/VERSION_MANAGEMENT.md)

### 构建工具说明

**quick_build.sh** - 快速后台打包脚本

特点：
- ✅ 后台运行，不阻塞开发
- ✅ 并行构建多平台 (iOS/macOS/Android)
- ✅ 自动管理构建号
- ✅ 支持代码签名和上传

常用选项：
```bash
# 平台选择
all          # 构建所有平台
ios          # 仅 iOS
macos        # 仅 macOS
android      # 仅 Android

# 构建模式
--debug      # 调试模式（不可分发）
--release    # 发布模式（默认）

# 分发渠道
--internal   # 内测（显示调试功能、环境切换）
(默认)        # 正式（隐藏调试功能）

# iOS 签名
--adhoc      # Ad Hoc（限注册设备）
--appstore   # App Store / TestFlight
--upload     # 构建后上传 TestFlight

# macOS 签名
--devid      # Developer ID（任何人可安装）
--xcode      # 只编译，用 Xcode 签名公证

# 构建号管理
--increment  # 自动递增构建号
```

示例：
```bash
# 构建 iOS 内测包并上传
scripts/quick_build.sh ios --release --internal --appstore --upload

# 构建所有平台内测包
scripts/quick_build.sh all --release --internal --increment

# 仅构建 macOS 正式包
scripts/quick_build.sh macos --release --devid
```

## 文档中心

### 项目状态
- **[PROJECT_STATUS.md](docs/PROJECT_STATUS.md)** - 项目概况与文档导航
- **[FEATURE_STATUS.md](docs/FEATURE_STATUS.md)** - 完整的功能清单、完成度、下一步建议

### 变更管理
- **[openspec/PRIORITY.md](openspec/PRIORITY.md)** - 当前优先级排序
- **[openspec/changes/](openspec/changes/)** - 活跃变更提案
- **[openspec/archive/](openspec/archive/)** - 已完成变更归档

### 知识库
- **架构**: [docs/knowledge/architecture/](docs/knowledge/architecture/) - 项目架构、认证、HTTP
- **IM 模块**: [docs/knowledge/modules/im/](docs/knowledge/modules/im/) - IM 架构、JID 规范
- **开发指南**: [docs/knowledge/guides/](docs/knowledge/guides/) - 开发规范、Figma 索引
- **测试**: [docs/knowledge/testing/](docs/knowledge/testing/) - 测试结构、UI 测试
- **API**: [docs/knowledge/api/](docs/knowledge/api/) - API 参考

### 构建发布
- **[VERSION_MANAGEMENT.md](docs/VERSION_MANAGEMENT.md)** - 版本号管理规范

## 技术栈

### 核心技术
- **Framework**: Flutter 3.38.5
- **Language**: Dart 3.10.4
- **State Management**: Riverpod 2.6.1
- **Database**: Drift (SQLite)
- **IM Protocol**: XMPP (whixp)
- **Router**: go_router 14.6.2

### 平台支持
- **iOS**: 13.0+
- **Android**: SDK 21+
- **macOS**: 10.14+

### 主要依赖
| 库 | 用途 |
|---|---|
| `drift` | SQLite 数据库 ORM |
| `whixp` | XMPP 即时通讯库 |
| `flutter_riverpod` | 状态管理 |
| `go_router` | 路由导航 |
| `dio` | HTTP 客户端 |
| `cached_network_image` | 图片缓存 |
| `flutter_chat_ui` | 聊天 UI 组件 |

## 核心功能

### IM 即时通讯 (XMPP)
- **单聊/群聊**: 完整的消息发送/接收
- **MAM 同步**: 消息历史同步与去重
- **实时状态**: 在线/离线/忙碌
- **媒体消息**: 图片/视频/文件上传
- **消息操作**: 撤回/重编辑/回复/引用
- **群组管理**: 创建/邀请/成员管理

### 课程管理
- **课程浏览**: 分类/搜索/筛选
- **学习进度**: 章节/视频进度跟踪
- **互动讨论**: 评论/问答

### 个人空间
- **个人资料**: 头像/昵称/签名
- **学习统计**: 学习时长/完成课程
- **设置中心**: 主题/语言/通知

## 架构特点

### Clean Architecture
```
Domain Layer (业务规则)
  ↓ 依赖
Data Layer (数据访问)
  ↓ 依赖
Presentation Layer (UI展示)
```

### IM 模块架构
- **Core**: JID 工具、常量定义
- **Domain**: 实体、Repository 接口、Use Cases
- **Data**: Repository 实现、Coordinators、DAOs
- **Presentation**: Providers、Widgets、Pages

### 数据流
```
XMPP Stanza → whixp → Coordinator → DAO → Drift → UI (Riverpod)
```

## 开发工具

### Claude Code 集成
项目配置了 14 个专用 Skills:
- `dev-flow-manager`: 开发流程管理
- `arch-guardian`: 架构守护
- `tech-expert`: 技术栈专家
- `api-contract-manager`: API 契约管理
- `figma-data-mapper`: Figma 数据映射
- `intent-confirm`: 意图确认
- `knowledge-bridge`: 知识桥梁
- `library-researcher`: 第三方库研究
- 更多...

详见 `.claude/skills/README.md`

### OpenSpec 变更管理
使用 OpenSpec 工作流管理功能变更:
```bash
# 创建变更提案
/openspec:proposal

# 应用变更
/openspec:apply

# 归档变更
/openspec:archive
```

## 常用命令

### 开发
```bash
# 运行应用（Dev 环境）
flutter run --dart-define=SERVER_ENV=dev

# 运行应用（Staging 环境）
flutter run --dart-define=SERVER_ENV=staging

# 运行应用（Production 环境，默认）
flutter run

# 热重载
r (在运行中的应用中)

# 查看日志
flutter logs

# 清理构建
flutter clean && flutter pub get
```

### 测试
```bash
# 运行所有测试
flutter test

# 运行特定测试
flutter test test/features/im_v2/

# 测试覆盖率
flutter test --coverage
```

### 数据库
```bash
# 生成 Drift 代码
flutter pub run build_runner build --delete-conflicting-outputs

# 查看数据库
# iOS: ~/Library/Developer/CoreSimulator/Devices/[UUID]/data/Containers/Data/Application/[UUID]/Documents/
# Android: /data/data/com.light.v1/databases/
```

### 代码质量
```bash
# 分析代码
flutter analyze

# 格式化代码
dart format lib/ test/

# 检查未使用的依赖
flutter pub outdated
```

## 多项目开发

本项目是工作空间的一部分，相关项目：

- **arise_edx** (当前): 主应用
- **whixp**: XMPP 通信库 (`../whixp/`)
- **flutter_chat_ui**: 聊天 UI 组件库 (`../flutter_chat_ui/`)

### 跨项目开发提示
- 开发 IM 功能前，先检查 `whixp` 是否已有相关实现
- 开发聊天 UI 前，先检查 `flutter_chat_ui` 是否有可用组件
- 工作空间配置位于 `.claude/`，所有子项目共享

## Git Worktree 管理

项目可能使用多个 worktree 并行开发：

```bash
# 查看 worktree 列表
git worktree list

# 创建新 worktree
git worktree add ../arise_edx-feature feature/new-feature

# 删除 worktree
git worktree remove ../arise_edx-feature
```

**重要**: 执行 Git 操作前确认当前 worktree 和分支，详见 `.claude/rules/worktree_rules.md`

## 故障排查

### 常见问题

| 问题 | 解决方案 |
|------|---------|
| 构建失败 | `flutter clean && flutter pub get` |
| Drift 生成错误 | 检查 `.dart` 文件语法，重新运行 build_runner |
| XMPP 连接失败 | 检查网络、服务器地址、环境配置 |
| 图片加载失败 | 检查网络、清理图片缓存 |
| 状态不更新 | 检查 Riverpod Provider 是否正确监听 |

更多问题见 [docs/troubleshooting/](docs/troubleshooting/)

## 性能优化

### 已实现的优化
- ✅ IM 初始化优化: 8s → 3.5s
- ✅ 消息滚动优化: 懒加载 + 虚拟滚动
- ✅ 图片缓存: CachedNetworkImage
- ✅ 数据库索引: Drift 复合索引
- ✅ MAM 同步优化: 任务队列 + 间隔控制

### 性能监控
```dart
// 初始化性能收集
final collector = InitPerformanceCollector();
collector.start('app_init');
// ... 操作
collector.end('app_init');
print(collector.getSummary());
```

## 贡献指南

### 分支策略
- `main`: 生产环境分支
- `develop`: 开发分支
- `feature/*`: 功能开发分支
- `fix/*`: Bug 修复分支
- `refactor/*`: 重构分支

### 提交规范
```
<type>(<scope>): <subject>

type: feat, fix, docs, style, refactor, test, chore
scope: im, auth, course, profile, etc.

例如:
feat(im): 添加消息引用功能
fix(auth): 修复登录状态丢失问题
refactor(im): 简化 MAM 同步逻辑
```

### 代码审查要点
- 遵循 Clean Architecture
- 使用设计系统 Tokens (见 `.claude/rules/design_system_rules.md`)
- 编写单元测试
- 更新相关文档

## 许可证

Copyright © 2025 AriseEdx Team. All rights reserved.

---

**最后更新**: 2026-01-09
**Flutter**: 3.38.5
**架构**: Clean Architecture + Riverpod + Drift + XMPP
