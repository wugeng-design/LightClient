# Features Layer

业务功能层，按领域组织的业务逻辑。

## 目录结构

```
features/
├── messaging/       消息发送协调
├── contacts/        联系人/Roster 管理
├── groups/          群组/MUC 管理
└── sync/            数据同步 (MAM/Class/Retry)
```

## 各领域职责

### messaging/
消息发送的协调和管理：
- `senders/` - 各类消息发送器
- `send_coordinator.dart` - 发送协调入口

### contacts/
联系人和 Roster 管理：
- `roster_manager.dart` - Roster 同步
- `datasources/` - 联系人 API
- `handlers/` - 订阅处理

### groups/
群组 (MUC) 功能：
- `muc_manager.dart` - MUC 操作
- `services/` - 群头像、群状态
- `datasources/` - 群成员数据源
- `handlers/` - MUC 重入处理

### sync/
数据同步功能：
- `mam/` - MAM 历史消息同步
- `class/` - 班级成员同步
- `retry/` - 消息重试
- `services/` - 同步服务基类
- `data_sync_orchestrator.dart` - 同步编排器
