# IM 消息通知系统

> 创建时间: 2025-12-02
> 状态: Draft

## 背景

### 当前状态

| 组件 | 状态 | 说明 |
|------|------|------|
| `isMuted` 字段 | ✅ 存在 | Conversations 表有，但未使用 |
| `flutter_local_notifications` | ⚠️ 仅依赖 | pubspec.yaml 有，代码未使用 |
| Firebase/FCM | ❌ 无 | 没有远程推送 |
| 通知触发逻辑 | ❌ 无 | 收到消息时无任何通知 |

### 问题

1. 用户在后台时收不到新消息提醒
2. `isMuted` 设置无实际效果
3. 没有声音/震动反馈

## 目标

1. 前台收到消息时显示本地通知
2. 免打扰时静默处理（仅角标，无声音/震动）
3. 支持通知声音和震动设置
4. （Phase 2）后台/杀死状态下通过远程推送通知

## 架构设计

### 通知触发流程

```
消息接收
    │
    ▼
┌─────────────────────────────────────────┐
│         ImNotificationService           │
├─────────────────────────────────────────┤
│ 1. 检查：是否是自己发的消息？→ 跳过      │
│ 2. 检查：是否在当前聊天页？→ 跳过        │
│ 3. 检查：会话是否免打扰？               │
│    ├─ 是 → 静默处理（仅更新角标）       │
│    └─ 否 → 显示通知 + 声音 + 震动       │
└─────────────────────────────────────────┘
```

### 应用状态与通知方式

```
┌─────────────────────────────────────────────────────────────┐
│                        应用状态                              │
├───────────────────────┬─────────────────────────────────────┤
│       前台活跃         │           后台/杀死                 │
│   (App Foreground)    │        (Background/Killed)          │
├───────────────────────┼─────────────────────────────────────┤
│                       │                                      │
│  XMPP 长连接           │  FCM/APNs 远程推送                  │
│  实时收消息            │  服务端触发                         │
│        │              │          │                          │
│        ▼              │          ▼                          │
│  本地通知              │  系统通知                           │
│  flutter_local_       │  Firebase Messaging                 │
│  notifications        │                                      │
│                       │                                      │
└───────────────────────┴─────────────────────────────────────┘
```

### 免打扰行为定义

| 设置 | 正常模式 | 免打扰模式 |
|------|---------|-----------|
| 通知横幅 | ✅ 显示 | ❌ 不显示 |
| 声音 | ✅ 播放 | ❌ 静音 |
| 震动 | ✅ 震动 | ❌ 不震动 |
| 角标/未读数 | ✅ 显示 | ✅ 显示 |
| 会话列表红点 | ✅ 显示 | ✅ 显示 |

## 数据结构

### 会话级通知设置

```dart
// 扩展 Conversations 表
class Conversations extends Table {
  // 现有字段...
  BoolColumn get isMuted => boolean().withDefault(const Constant(false))();

  // 新增字段（Phase 2）
  BoolColumn get showPreview => boolean().withDefault(const Constant(true))();
  TextColumn get customRingtone => text().nullable()();
}
```

### 全局通知设置

```dart
// 存储在 SharedPreferences
class ImNotificationSettings {
  final bool enabled;           // 总开关
  final bool soundEnabled;      // 声音开关
  final bool vibrationEnabled;  // 震动开关
  final bool previewEnabled;    // 消息预览开关
  final String ringtone;        // 默认铃声

  const ImNotificationSettings({
    this.enabled = true,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
    this.previewEnabled = true,
    this.ringtone = 'default',
  });
}
```

## 核心实现

### ImNotificationService

```dart
class ImNotificationService {
  final FlutterLocalNotificationsPlugin _plugin;
  final ConversationsDao _conversationsDao;
  final Ref _ref;

  /// 初始化通知服务
  Future<void> initialize() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
      onDidReceiveNotificationResponse: _onNotificationTap,
    );
  }

  /// 显示消息通知
  Future<void> showMessageNotification({
    required String conversationId,
    required String senderName,
    required String messageBody,
    required bool isGroup,
  }) async {
    // 1. 检查全局开关
    final settings = _ref.read(imNotificationSettingsProvider);
    if (!settings.enabled) return;

    // 2. 检查是否在当前聊天页
    final currentConversation = _ref.read(currentConversationIdProvider);
    if (currentConversation == conversationId) return;

    // 3. 检查会话免打扰
    final conversation = await _conversationsDao.getByJid(conversationId);
    if (conversation?.isMuted ?? false) {
      // 免打扰：只更新角标，不显示通知
      await _updateBadgeCount();
      return;
    }

    // 4. 构建通知内容
    final title = isGroup ? '$senderName @ ${conversation?.name}' : senderName;
    final body = settings.previewEnabled ? messageBody : '你收到一条新消息';

    // 5. 显示通知
    await _plugin.show(
      conversationId.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'im_messages',
          'IM 消息',
          channelDescription: '即时通讯消息通知',
          importance: Importance.high,
          priority: Priority.high,
          playSound: settings.soundEnabled,
          enableVibration: settings.vibrationEnabled,
          groupKey: 'im_messages',
          setAsGroupSummary: false,
        ),
        iOS: DarwinNotificationDetails(
          presentSound: settings.soundEnabled,
          presentBadge: true,
          presentBanner: true,
          threadIdentifier: conversationId,
        ),
      ),
      payload: conversationId,
    );
  }

  /// 通知点击处理
  void _onNotificationTap(NotificationResponse response) {
    final conversationId = response.payload;
    if (conversationId != null) {
      // 导航到聊天页
      _ref.read(routerProvider).push('/im/chat/$conversationId');
    }
  }

  /// 清除会话通知
  Future<void> cancelConversationNotification(String conversationId) async {
    await _plugin.cancel(conversationId.hashCode);
  }

  /// 清除所有通知
  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}
```

### 集成到消息处理流程

```dart
// message_processor.dart 或 receive_coordinator.dart
void _onMessageReceived(ImMessage message) {
  // 现有逻辑：保存消息、更新会话...

  // 新增：触发通知
  if (!message.isSentByMe) {
    _notificationService.showMessageNotification(
      conversationId: message.conversationId,
      senderName: message.senderNickname ?? message.fromJid,
      messageBody: message.body,
      isGroup: message.type == 'groupchat',
    );
  }
}
```

## 远程推送（Phase 2）

### 架构

```
┌──────────────┐     ┌──────────────┐     ┌──────────────┐
│   ejabberd   │────▶│  Push Server │────▶│  FCM/APNs   │
│  mod_push    │     │  (可选)      │     │             │
└──────────────┘     └──────────────┘     └──────────────┘
                                                 │
                                                 ▼
                                          ┌──────────────┐
                                          │   客户端     │
                                          │ (后台/杀死)  │
                                          └──────────────┘
```

### 所需工作

1. **服务端**
   - ejabberd 配置 `mod_push` (XEP-0357)
   - 或独立 Push 服务接收 XMPP 通知

2. **客户端**
   - 集成 `firebase_messaging`
   - 注册设备 Token
   - 上传 Token 到服务端
   - 处理后台消息

## 影响范围

### 新增文件

```
lib/features/im_v2/
├── data/
│   └── services/
│       └── im_notification_service.dart    # 通知服务
├── domain/
│   └── entities/
│       └── notification_settings.dart      # 设置实体
└── presentation/
    ├── providers/
    │   └── notification_settings_provider.dart
    └── pages/
        └── notification_settings_page.dart # 设置页面
```

### 修改文件

```
- data/coordinators/receive_coordinator.dart  # 集成通知触发
- presentation/pages/chat_settings_page.dart  # 免打扰设置联动
- android/app/src/main/AndroidManifest.xml    # 通知权限
- ios/Runner/Info.plist                        # 通知权限
```

## 验收标准

### Phase 1：本地通知

- [ ] 前台收到消息时显示系统通知
- [ ] 在当前聊天页时不显示该会话通知
- [ ] 自己发送的消息不触发通知
- [ ] 点击通知跳转到对应聊天页
- [ ] 进入聊天页时清除该会话通知

### Phase 2：免打扰

- [ ] 免打扰会话不显示通知横幅
- [ ] 免打扰会话不播放声音
- [ ] 免打扰会话不震动
- [ ] 免打扰会话仍显示未读角标

### Phase 3：通知设置

- [ ] 全局通知开关生效
- [ ] 全局声音开关生效
- [ ] 全局震动开关生效
- [ ] 消息预览开关生效

### Phase 4：远程推送（后续）

- [ ] 后台状态收到推送
- [ ] 应用杀死状态收到推送
- [ ] 点击推送唤起应用并跳转
