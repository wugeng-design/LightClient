# AriseEdx 项目状态清单

> 更新时间: 2025-12-22
> 目的: 为新开发阶段提供全面的现状清点

---

## 📊 项目概况

| 指标 | 数值 |
|------|------|
| Dart 文件数 | 536 |
| 核心模块 | auth, home, im_v2, messages, profile, schedule, workspace |
| 技术栈 | Flutter 3.30 + Dart 3.8 + Riverpod + Drift + whixp |
| 架构 | Clean Architecture (Domain/Data/Presentation) |

---

## ✅ 已完成功能 (17个归档 Changes)

### IM 核心功能
| 功能 | 归档日期 | 说明 |
|------|----------|------|
| IM v3 架构 | 2025-12 | 完整的 Clean Architecture 重构 |
| MAM 完整性同步 | 2025-12-05 | 消息历史同步机制 |
| 乐观媒体上传 | 2025-12-04 | 发送时立即显示，后台上传 |
| 消息搜索优化 | 2025-12-04 | 搜索性能提升 |
| 消息滚动优化 | 2025-12-04 | 滚动流畅度优化 |
| 重编辑撤回消息 | 2025-12-03 | 撤回后可重新编辑 |

### Bug 修复
| 功能 | 归档日期 | 说明 |
|------|----------|------|
| 草稿保存修复 | 2025-12-05 | 页面退出时正确保存草稿 |
| 图片显示修复 | 2025-12-05 | 图片被截断问题 |
| @面板修复 | 2025-12-05 | @提及功能面板修复 |
| IM v2 质量问题 | 2025-12-07 | 多项质量问题修复 |

### 系统集成
| 功能 | 归档日期 | 说明 |
|------|----------|------|
| API v1 适配 | 2025-12-05 | 后端 API 对接 |
| 业务数据层重构 | 2025-12-08 | 数据层架构优化 |
| IM 初始化性能优化 | 2025-12-07 | 启动速度提升 |

### 历史归档
| 功能 | 归档日期 | 说明 |
|------|----------|------|
| IM v2 架构 | 2025-11 | v2 版本架构设计 |
| UI 更新 | 2025-11 | UI 整体更新 |
| IM v3 缺口修复 | 2025-12 | v3 功能补全 |
| UI 功能 | 2025-12 | UI 功能完善 |

---

## 🔄 进行中功能 (活跃 Changes)

### P1: 核心功能（高优先级）
| Change ID | 描述 | 预估 | 状态 |
|-----------|------|------|------|
| `enhance-group-features` | 群聊核心功能（设置/管理/公告） | 5h | 部分完成 |

### P2: 重要功能
| Change ID | 描述 | 预估 |
|-----------|------|------|
| `im-notification` | 消息通知系统 | 8h |
| `presence-online-status` | 在线状态显示 | 3h |
| `chat-navigation-stack` | 聊天页导航优化 | 3h |

### P3: 体验优化
| Change ID | 描述 | 预估 |
|-----------|------|------|
| `scroll-button-new-message-indicator` | 滚动按钮新消息红点 | 1h |
| `add-server-side-message-deletion` | 服务端消息删除 | 3h |

### 待验证/测试
| Change ID | 描述 |
|-----------|------|
| `verify-draft-save-fix` | 验证草稿保存修复 |
| `verify-image-display-fix` | 验证图片显示修复 |
| `verify-mention-panel-fix` | 验证@面板修复 |
| `test-api-v1-integration` | API 集成测试 |
| `test-mam-sync-quality` | MAM 同步质量测试 |

### 上线前任务
| Change ID | 描述 |
|-----------|------|
| `pre-release-im-account-mapping` | IM 账号映射（需后端） |
| `pre-release-disable-debug-mode` | 关闭调试模式 |
| `ui-review` | UI 全面走查 |
| `im-quality-review` | IM 质量验收 |

### 未来版本
| Change ID | 描述 | 预估 |
|-----------|------|------|
| `add-voice-message` | 语音消息 | 8h |
| `optimize-video-compression` | 视频压缩优化 | 4h |
| `refactor-im-user-tables` | 用户表重构 | 5h |

---

## 📁 代码结构

```
lib/features/im_v2/
├── core/           # 核心工具（17个文件）
│   ├── jid_helper.dart        # JID 处理
│   ├── im_config.dart         # 配置管理
│   ├── im_logger.dart         # 日志系统
│   └── ...
├── data/           # 数据层（16个子目录）
│   ├── database/   # Drift 数据库
│   ├── datasources/# XMPP 数据源
│   ├── repositories/# Repository 实现
│   └── ...
├── domain/         # 领域层（8个子目录）
│   ├── entities/   # 实体定义
│   ├── usecases/   # 用例（20个）
│   └── ...
└── presentation/   # 表现层
    ├── pages/      # 页面（23个）
    ├── providers/  # 状态管理（28个）
    └── widgets/    # 组件
```

---

## 📚 文档结构

```
docs/
├── knowledge/
│   ├── api/          # API 文档
│   ├── architecture/ # 架构文档
│   ├── guides/       # 开发指南
│   ├── modules/im/   # IM 模块文档
│   ├── testing/      # 测试文档
│   └── vendor/whixp/ # whixp 库文档
└── PROJECT_STATUS.md # 本文件

openspec/
├── changes/        # 活跃变更（22个）
├── archive/        # 已归档（17个）
└── specs/          # 规格定义
```

---

## 🎯 下一步建议

### 立即可做
1. **完成 P1 功能**: `enhance-group-features` 剩余部分
2. **清理验证任务**: 执行 verify-* 和 test-* 任务

### 本迭代目标
1. `im-notification` - 消息通知
2. `presence-online-status` - 在线状态
3. `chat-navigation-stack` - 导航优化

### 上线前必做
1. `pre-release-im-account-mapping`
2. `pre-release-disable-debug-mode`
3. `ui-review` + `im-quality-review`

---

## 🗑️ 可清理内容

### 建议删除
- `_old/` 目录（已备份到 openspec/archive）
- 重复的验证任务（如已验证通过）
- 空的测试任务目录

### 建议归档
- IM v2.6 相关设计文档（历史参考）
- 已完成的实施计划

---

**记住**: 新开发阶段前，先确认哪些活跃 changes 需要继续，哪些可以关闭。
