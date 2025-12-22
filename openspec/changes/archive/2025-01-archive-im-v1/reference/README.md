# IM 即时通讯功能模块

> 最后更新: 2025-11-16
> 状态: 活跃开发中
> 版本: 2.0.0

## 概述

IM（Instant Messaging）模块为 AriseEdx 应用提供完整的即时通讯功能，基于 XMPP 协议实现，支持 Web 和 Native 双平台。

## 核心特性

### 基础功能
- 一对一聊天
- 群组聊天（XEP-0045）
- 联系人管理（Roster）
- 在线状态（Presence）
- 消息历史（MAM - XEP-0313）

### 高级功能
- **消息搜索** - 本地+服务器混合搜索
- **文件上传** - XEP-0363 HTTP File Upload
- **消息回复** - 引用回复带预览
- **消息编辑/撤回** - XEP-0308/XEP-0424
- **已读回执** - XEP-0333
- **聊天状态** - XEP-0085（正在输入等）
- **文件缓存** - 智能缓存管理
- **错误通知** - 结构化错误处理

## 架构设计

### Clean Architecture 分层

```
┌─────────────────────────────────────┐
│         Presentation Layer          │
│  (Pages, Widgets, Providers, State) │
└─────────────┬───────────────────────┘
              │
┌─────────────▼───────────────────────┐
│           Domain Layer              │
│    (Entities, Repository接口)        │
└─────────────┬───────────────────────┘
              │
┌─────────────▼───────────────────────┐
│            Data Layer               │
│ (Repository实现, DataSources, Models)│
└─────────────────────────────────────┘
```

### 技术栈

| 层级 | 技术 |
|------|------|
| **状态管理** | Riverpod + StateNotifier |
| **本地存储** | Drift (SQLite) |
| **XMPP Native** | whixp (Dart纯实现) |
| **XMPP Web** | Strophe.js (JS互操作) |
| **网络请求** | Dio |
| **文件处理** | flutter_image_compress, video_compress |

## 目录结构

```
lib/features/im/
├── domain/                     # 领域层
│   ├── entities/               # 实体定义
│   │   ├── im_message.dart
│   │   ├── im_contact.dart
│   │   ├── im_group.dart
│   │   ├── im_error_notification.dart
│   │   └── message_search_result.dart
│   └── repositories/           # 仓库接口
│       └── im_repository.dart
│
├── data/                       # 数据层
│   ├── database/               # 本地数据库
│   │   ├── app_database.dart
│   │   └── daos/
│   ├── datasources/            # 数据源
│   │   ├── xmpp_datasource.dart          # 接口
│   │   ├── xmpp_datasource_native.dart   # Native实现
│   │   ├── xmpp_datasource_web.dart      # Web实现
│   │   └── im_local_datasource.dart      # 本地数据源
│   ├── repositories/           # 仓库实现
│   │   └── im_repository_impl.dart
│   ├── services/               # 服务层
│   │   ├── file_cache_service.dart
│   │   ├── image_processor.dart
│   │   ├── video_processor.dart
│   │   └── file_validator.dart
│   └── models/                 # 数据模型
│
└── presentation/               # 表现层
    ├── providers/              # 状态提供者
    │   └── im_provider.dart
    ├── pages/                  # 页面
    │   ├── im_chat_detail_page.dart
    │   ├── im_search_page.dart
    │   └── im_group_detail_page.dart
    └── widgets/                # 组件
        ├── reply_preview_widget.dart
        ├── cache_management_card.dart
        └── message/
```

## 主要功能文档

### 设计文档
- [消息搜索功能](design/MESSAGE_SEARCH_DESIGN.md)
- [文件缓存服务](design/FILE_CACHE_SERVICE_DESIGN.md)
- [错误通知机制](design/ERROR_NOTIFICATION_DESIGN.md)
- [消息回复预览](design/MESSAGE_REPLY_DESIGN.md)

### API 文档
- [ImProvider API 参考](api/IM_PROVIDER_API.md)
- [Repository 接口](api/REPOSITORY_INTERFACE.md)

### 实现总结
- [文件上传实现总结](../../FILE_UPLOAD_IMPLEMENTATION_SUMMARY.md)

## 快速开始

### 初始化 Provider

```dart
// 在 ProviderScope 中自动初始化
final imNotifier = ref.read(imProvider.notifier);
```

### 连接 XMPP 服务器

```dart
await imNotifier.connect(
  jid: 'user@example.com',
  password: 'password',
  websocketUrl: 'wss://xmpp.example.com:5443/ws',
);
```

### 发送消息

```dart
await imNotifier.sendMessage(
  to: 'friend@example.com',
  body: 'Hello!',
);
```

### 搜索消息

```dart
final result = await imNotifier.searchMessages(
  keyword: '关键词',
  withJid: 'friend@example.com',
  searchServer: true,
);
```

### 回复消息

```dart
await imNotifier.replyToMessage(
  conversationJid: 'friend@example.com',
  replyToMessageId: 'msg-123',
  body: '这是回复内容',
);
```

## 测试

### 单元测试
```bash
flutter test test/features/im/unit/
```

### Widget 测试
```bash
flutter test test/features/im/widget/
```

### 集成测试
```bash
flutter test test/features/im/integration/
```

## 性能优化

1. **消息去重** - 使用 Set 避免重复消息
2. **异步持久化** - 消息保存不阻塞 UI
3. **LRU 缓存** - 自动清理旧文件
4. **批量操作** - 减少数据库事务
5. **乐观 UI** - 先更新界面，后同步服务器

## 安全考虑

- **XSS 防护** - HTML 转义用户输入
- **文件验证** - Magic Bytes 检测
- **EXIF 剥离** - 保护隐私信息
- **证书验证** - 支持自定义 SSL 配置

## 已知限制

1. Web 端部分功能受限于浏览器沙盒
2. 大文件上传建议启用分块上传
3. 消息搜索依赖 MAM 服务器支持

## 未来规划

- [ ] 端到端加密（OMEMO）
- [ ] 离线消息队列持久化
- [ ] 消息转发
- [ ] 语音/视频通话
- [ ] 消息反应（emoji）

## 相关资源

- [XMPP 协议文档](https://xmpp.org/extensions/)
- [whixp 库文档](../../../docs/vendor/whixp/)
- [Riverpod 文档](https://riverpod.dev/)
- [Drift 文档](https://drift.simonbinder.eu/)
