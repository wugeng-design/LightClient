# 系统账号识别 - 技术设计

> 更新: 2025-12-26
> 状态: Draft

## 1. 概述

通过 XMPP Service Discovery (XEP-0030) 识别系统账号类型，支持平台消息、公告号、机器人助手等特殊账号的差异化展示和交互。

## 2. 账号类型定义

### 2.1 AccountType 枚举

```dart
/// 账号类型枚举
enum AccountType {
  /// 普通用户（学生、教师、管理员）
  user,

  /// 平台消息（系统通知、服务消息）
  /// disco identity: category=automation, type=notification
  platform,

  /// 公告号（官方公告、运营消息）
  /// disco identity: category=pubsub, type=service
  announcement,

  /// 机器人助手（AI 助手、客服机器人）
  /// disco identity: category=client, type=bot
  bot,

  /// 文件传输助手（跨设备文件传输）
  /// disco identity: category=automation, type=file-transfer
  fileTransfer,
}
```

### 2.2 XMPP Identity 映射规则

| AccountType | disco category | disco type | 说明 |
|-------------|----------------|------------|------|
| `platform` | `automation` | `notification` | 平台系统消息 |
| `announcement` | `pubsub` | `service` | 公告发布服务 |
| `bot` | `client` | `bot` | 机器人/自动化客户端 |
| `fileTransfer` | `automation` | `file-transfer` | 文件传输助手 |
| `user` | `client` | `pc`/`phone`/`web` | 普通用户客户端 |

## 3. 数据流设计

### 3.1 disco#info 查询时机

```
┌─────────────────────────────────────────────────────────┐
│                     查询触发点                           │
├─────────────────────────────────────────────────────────┤
│ 1. 新会话创建时（首次收到消息/主动发起）                    │
│ 2. 联系人详情页打开时                                    │
│ 3. 本地缓存过期时（默认 24 小时）                         │
│ 4. 用户手动刷新时                                        │
└─────────────────────────────────────────────────────────┘
```

### 3.2 查询流程

```
┌──────────┐     ┌───────────────┐     ┌─────────────┐
│ UI Layer │────▶│ AccountType   │────▶│ whixp Disco │
│          │     │ UseCase       │     │ Plugin      │
└──────────┘     └───────────────┘     └─────────────┘
                        │                     │
                        ▼                     ▼
                 ┌───────────────┐     ┌─────────────┐
                 │ Local Cache   │◀────│ XMPP Server │
                 │ (Drift DB)    │     │             │
                 └───────────────┘     └─────────────┘
```

### 3.3 缓存策略

- **存储位置**: Drift 数据库 `im_account_types` 表
- **缓存键**: bareJid
- **缓存值**: accountType + identities JSON + updatedAt
- **过期时间**: 24 小时（可配置）
- **刷新策略**: 懒加载 + 后台静默刷新

## 4. 数据模型变更

### 4.1 新增表: im_account_types

```dart
class ImAccountTypes extends Table {
  TextColumn get bareJid => text()();           // 主键
  IntColumn get accountType => integer()();     // AccountType.index
  TextColumn get identitiesJson => text().nullable()();  // 原始 identities
  DateTimeColumn get updatedAt => dateTime()(); // 最后更新时间

  @override
  Set<Column> get primaryKey => {bareJid};
}
```

### 4.2 ContactInfo 扩展

```dart
class ContactInfo extends Equatable {
  // ... 现有字段 ...

  /// 账号类型（通过 disco#info 获取）
  final AccountType accountType;

  /// 是否是系统账号（非普通用户）
  bool get isSystemAccount => accountType != AccountType.user;
}
```

### 4.3 Conversation 扩展

```dart
class Conversation {
  // ... 现有字段 ...

  /// 账号类型（单聊时有效）
  final AccountType? accountType;

  /// 是否是系统会话
  bool get isSystemConversation =>
      !isGroup && accountType != null && accountType != AccountType.user;
}
```

## 5. UI 差异化设计

### 5.1 会话列表差异

| 账号类型 | 头像 | 标识 | 置顶 | 免打扰 |
|----------|------|------|------|--------|
| platform | 系统图标 | 蓝色"官方"标签 | 自动置顶 | 不可设置 |
| announcement | 公告图标 | 橙色"公告"标签 | 可手动 | 可设置 |
| bot | 机器人图标 | 绿色"机器人"标签 | 可手动 | 可设置 |
| fileTransfer | 文件图标 | 无 | 可手动 | 可设置 |

### 5.2 聊天页面差异

| 账号类型 | 输入框 | 消息操作 | 功能按钮 |
|----------|--------|----------|----------|
| platform | 隐藏（只读） | 仅复制 | 无 |
| announcement | 隐藏（只读） | 仅复制/转发 | 无 |
| bot | 显示 | 完整操作 | 可能有快捷回复 |
| fileTransfer | 显示（仅文件） | 完整操作 | 仅文件选择 |

### 5.3 联系人详情差异

| 账号类型 | 可查看信息 | 可执行操作 |
|----------|------------|------------|
| platform | 服务介绍 | 消息设置 |
| announcement | 简介、历史公告 | 关注/取关、消息设置 |
| bot | 功能介绍、使用帮助 | 消息设置 |
| fileTransfer | 使用说明 | 清空记录 |

## 6. 实现架构

### 6.1 目录结构

```
lib/features/im_v2/
├── domain/
│   ├── entities/
│   │   └── account_type.dart          # AccountType 枚举
│   ├── repositories/
│   │   └── account_type_repository.dart # 仓库接口
│   └── usecases/
│       └── get_account_type_usecase.dart
├── data/
│   ├── database/
│   │   └── tables.dart                 # 新增 im_account_types 表
│   ├── datasources/
│   │   └── account_type_datasource.dart # disco 查询
│   └── repositories/
│       └── account_type_repository_impl.dart
└── presentation/
    ├── widgets/
    │   └── base/
    │       └── account_type_badge.dart  # 账号类型标识组件
    └── providers/
        └── account_type_provider.dart   # Riverpod Provider
```

### 6.2 关键类

```dart
/// disco#info 查询数据源
class AccountTypeDataSource {
  Future<AccountTypeInfo?> queryDiscoInfo(String bareJid);
}

/// 账号类型仓库
abstract class AccountTypeRepository {
  /// 获取账号类型（优先缓存，过期则查询）
  Future<AccountType> getAccountType(String bareJid);

  /// 强制刷新账号类型
  Future<AccountType> refreshAccountType(String bareJid);

  /// 批量获取账号类型
  Future<Map<String, AccountType>> getAccountTypes(List<String> bareJids);
}
```

## 7. 错误处理

### 7.1 disco 查询失败

- **网络错误**: 返回缓存值（如有），否则默认 `user`
- **超时**: 5 秒超时，返回缓存值或默认
- **服务不支持**: 目标不支持 disco，默认 `user`

### 7.2 降级策略

```dart
AccountType resolveAccountType(String bareJid) {
  // 1. 检查本地缓存
  final cached = await cache.get(bareJid);
  if (cached != null && !cached.isExpired) {
    return cached.accountType;
  }

  // 2. 尝试 disco 查询
  try {
    final info = await disco.queryInfo(bareJid);
    final type = parseAccountType(info);
    await cache.save(bareJid, type);
    return type;
  } catch (e) {
    // 3. 降级到缓存或默认值
    return cached?.accountType ?? AccountType.user;
  }
}
```

## 8. 测试策略

### 8.1 单元测试

- AccountType 解析逻辑
- 缓存过期判断
- Identity 映射规则

### 8.2 集成测试

- disco#info 查询流程
- 缓存读写流程
- UI 差异化渲染

### 8.3 Mock 数据

```dart
// 模拟系统账号的 disco 响应
final mockPlatformIdentity = Identity(
  name: '平台消息',
  category: 'automation',
  type: 'notification',
);
```

## 9. 依赖关系

### 9.1 whixp 依赖

需要确认 whixp Disco 插件支持：
- [x] DiscoInformation 解析
- [x] Identity (category/type) 读取
- [ ] 主动发起 disco#info 查询

### 9.2 后端依赖

- [ ] XMPP 服务器配置系统账号的 Identity
- [ ] 提供系统账号列表接口（可选，用于预加载）

## 10. 风险与缓解

| 风险 | 影响 | 缓解措施 |
|------|------|----------|
| disco 查询延迟 | UI 闪烁 | 预加载 + 骨架屏 |
| 服务端未配置 Identity | 无法识别 | 本地预配置 + 降级默认 |
| 缓存不一致 | 状态错误 | 强制刷新 + 版本控制 |

---

**下一步**: 确认 whixp disco 插件是否支持主动查询，制定具体任务分解。
