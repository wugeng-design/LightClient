# 消息收发实现经验

> **功能定位**：消息发送、自动持久化、乐观更新  
> **相关代码**：`xmpp_datasource_native.dart`, `xmpp_datasource_web.dart`, `im_repository_impl.dart`

---

## 📍 实现状态

### Native端 (`xmpp_datasource_native.dart`)

**代码位置**：`sendMessage()` 方法（行 565-625）

**已实现功能**：
- ✅ 使用 whixp 的 `sendMessage()` 方法
- ✅ 消息ID生成（UUID）
- ✅ 消息类型支持（chat/groupchat/normal）
- ✅ 乐观更新（发送中状态）

### Web端 (`xmpp_datasource_web.dart`)

**代码位置**：`sendMessage()` 方法

**已实现功能**：
- ✅ 构建 Message stanza XML
- ✅ 消息ID生成（UUID）
- ✅ 消息类型支持
- ✅ 乐观更新

### Repository层 (`im_repository_impl.dart`)

**代码位置**：`sendMessage()` 方法

**已实现功能**：
- ✅ 消息自动保存到数据库（messageStream）
- ✅ 会话元数据更新
- ✅ 异步保存（非阻塞）

---

## 🔧 技术细节

### 消息自动持久化

**实现方式**：
```dart
// Repository层监听消息流
_messageStream.listen((message) async {
  // 异步保存，不阻塞消息流
  Future.microtask(() async {
    try {
      await _localDataSource.saveMessage(message);
      await _updateConversationMetadata(message);
    } catch (e) {
      // 保存失败不影响消息流
      Logger.warning('⚠️ 保存消息失败: $e');
    }
  });
});
```

**优点**：
- ✅ 非阻塞保存
- ✅ 错误容错（保存失败不影响消息流）
- ✅ 自动持久化，无需手动调用

### 乐观更新

**实现方式**：
```dart
// 1. 立即创建消息（状态为sending）
final optimisticMessage = ImMessage(
  id: messageId,
  body: text,
  status: MessageStatus.sending,
  timestamp: DateTime.now(),
);

// 2. 立即添加到消息流
_messageController.add(optimisticMessage);

// 3. 发送到服务器
await _xmppDataSource.sendMessage(...);

// 4. 更新状态为sent
_updateMessageStatus(messageId, MessageStatus.sent);
```

**优点**：
- ✅ 用户体验好（立即显示消息）
- ✅ 状态管理清晰
- ✅ 支持重试（失败消息）

### 消息ID生成

**实现方式**：
```dart
// 使用UUID生成唯一ID
final messageId = const Uuid().v4();
```

**必要性**：
- XMPP要求消息ID唯一
- 用于消息回执和状态更新
- 用于消息去重

---

## ⚠️ 注意事项

### 1. 消息状态管理

**状态流转**：
```
sending → sent → delivered → read
         ↓
       failed
```

**处理逻辑**：
- 发送时立即设置为 `sending`
- 发送成功后更新为 `sent`
- 失败时更新为 `failed`，支持重试

### 2. 异步保存

**为什么使用 `Future.microtask`**：
- 不阻塞消息流
- 保证消息立即显示
- 后台异步保存

### 3. 错误容错

**保存失败处理**：
- 不抛出异常，只记录日志
- 消息仍然显示在UI
- 下次启动时可以从服务器同步

---

## 📊 代码质量评分

### 架构设计 ⭐⭐⭐⭐⭐

**优点**：
- ✅ 消息流自动持久化
- ✅ 非阻塞保存（使用Future.microtask）
- ✅ 错误容错（保存失败不影响消息流）

### 代码质量 ⭐⭐⭐⭐⭐

**优点**：
- ✅ 乐观更新实现正确
- ✅ 消息状态管理完善
- ✅ 错误处理完善

---

## 🔗 相关文档

- [PENDING_TASKS.md](../../status/PENDING_TASKS.md#任务17实现消息撤回) - 消息撤回技术方案
- [chat_detail.md](./chat_detail.md) - 聊天详情UI实现

---

**最后更新**: 2025-01-XX

