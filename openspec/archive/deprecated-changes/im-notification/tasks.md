# IM 消息通知系统 - 任务清单

> 预估总工时: 12-16 小时

## Phase 1: 本地通知基础（4-6h）

### 1.1 通知服务初始化

- [ ] 创建 `ImNotificationService` 类
- [ ] 初始化 `FlutterLocalNotificationsPlugin`
- [ ] 配置 Android 通知渠道
- [ ] 配置 iOS 通知权限
- [ ] 请求通知权限（首次启动时）

### 1.2 平台配置

- [ ] Android: 更新 `AndroidManifest.xml` 添加通知权限
- [ ] Android: 配置通知图标
- [ ] iOS: 更新 `Info.plist` 添加通知描述
- [ ] iOS: 配置通知声音（可选）

### 1.3 消息通知触发

- [ ] 在 `ReceiveCoordinator` 中集成通知服务
- [ ] 过滤自己发送的消息
- [ ] 过滤当前聊天页的消息
- [ ] 构建通知标题和内容

### 1.4 通知交互

- [ ] 处理通知点击事件
- [ ] 跳转到对应聊天页
- [ ] 进入聊天页时清除该会话通知

## Phase 2: 免打扰集成（2h）

### 2.1 免打扰检查

- [ ] 通知前检查 `conversation.isMuted`
- [ ] 免打扰时跳过通知显示
- [ ] 免打扰时仍更新未读角标

### 2.2 设置联动

- [ ] `ChatSettingsPage` 免打扰开关已存在
- [ ] 确认 `setMuted()` 正确更新数据库
- [ ] 验证免打扰状态立即生效

## Phase 3: 通知设置（2-3h）

### 3.1 全局设置数据

- [ ] 创建 `ImNotificationSettings` 实体
- [ ] 创建 `NotificationSettingsProvider`
- [ ] 使用 SharedPreferences 持久化

### 3.2 设置页面

- [ ] 创建 `NotificationSettingsPage`
- [ ] 通知总开关
- [ ] 声音开关
- [ ] 震动开关
- [ ] 消息预览开关

### 3.3 设置生效

- [ ] 通知服务读取全局设置
- [ ] 根据设置控制声音/震动
- [ ] 根据设置控制预览内容

## Phase 4: 远程推送（8-12h，后续）

### 4.1 Firebase 集成

- [ ] 添加 `firebase_messaging` 依赖
- [ ] 配置 Firebase 项目（Android/iOS）
- [ ] 初始化 Firebase Messaging

### 4.2 Token 管理

- [ ] 获取设备 FCM Token
- [ ] Token 变化监听
- [ ] 上传 Token 到服务端（需要 API）

### 4.3 后台消息处理

- [ ] 配置后台消息处理器
- [ ] 解析推送消息内容
- [ ] 显示系统通知

### 4.4 服务端配置

- [ ] ejabberd 配置 mod_push
- [ ] 或实现独立 Push 服务

---

## 依赖关系

```
Phase 1 (本地通知)
    ↓
Phase 2 (免打扰) ←── 可并行
    ↓
Phase 3 (设置页)
    ↓
Phase 4 (远程推送) ←── 需要后端支持
```

## 现有代码位置

### 消息接收入口

```
data/coordinators/receive_coordinator.dart
├── _onMessageReceived()  # 在这里触发通知
└── 或 _processMessage()
```

### 免打扰设置

```
presentation/pages/chat_settings_page.dart
├── isMuted 状态读取
└── setMuted() 调用

presentation/providers/conversation_provider.dart
└── setMuted(jid, isMuted)

data/repositories/conversation_repository_impl.dart
└── setMuted() 实现
```

### 数据库

```
data/database/tables.dart
└── Conversations.isMuted ✅ 已存在
```

## 测试场景

### 本地通知

```
场景 1: 前台收到新消息
- 操作: 在会话列表页，对方发送消息
- 预期: 显示系统通知，有声音/震动

场景 2: 当前聊天页收到消息
- 操作: 在与 A 的聊天页，A 发送消息
- 预期: 不显示通知（消息直接显示在聊天中）

场景 3: 点击通知
- 操作: 点击通知横幅
- 预期: 跳转到对应聊天页
```

### 免打扰

```
场景 4: 免打扰会话收到消息
- 操作: 设置 A 会话为免打扰，A 发送消息
- 预期: 不显示通知，但未读数增加

场景 5: 取消免打扰
- 操作: 取消 A 会话的免打扰，A 发送消息
- 预期: 正常显示通知
```

### 设置

```
场景 6: 关闭声音
- 操作: 全局设置关闭声音
- 预期: 收到消息有通知横幅，无声音

场景 7: 关闭通知总开关
- 操作: 全局设置关闭通知
- 预期: 收到消息无任何通知
```

## 注意事项

1. **权限请求时机**：首次打开 IM 模块时请求，不是应用启动时
2. **Android 13+**：需要运行时请求通知权限
3. **iOS**：需要用户明确授权
4. **通知分组**：同一会话的多条消息合并显示
5. **角标更新**：iOS 需要单独更新应用角标数字
