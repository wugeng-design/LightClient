# addContact 详解：Roster vs Subscription

## ❓ 你的问题

1. **addContact 是啥？是添加roster，还是subscription？**
2. **目前UI上添加联系人是不是就没有进行相关操作，只是简单的打开了个chat页面？**

---

## ✅ 答案

### 问题 1: addContact 应该做什么？

`addContact()` 应该做**两件事**：

1. **添加 Roster Item**（添加到联系人列表）
2. **发送 Subscription 请求**（请求查看对方的在线状态）

### 问题 2: 当前UI的问题

**✅ 你的理解完全正确！**

当前UI上的"新建聊天"功能：
- ❌ **没有**调用 `addContact()`
- ❌ **没有**添加到 roster
- ❌ **没有**发送 subscription 请求
- ✅ **只是**创建了一个临时联系人对象，然后打开聊天页面

---

## 📋 当前实现分析

### 当前UI流程（`im_chat_list_page.dart`）

```dart
// 点击"新建聊天"按钮
FloatingActionButton(
  onPressed: () => _showNewChatDialog(context, ref),
)

// 对话框中的逻辑
_showNewChatDialog() {
  // 用户输入JID后
  final jid = jidController.text.trim();
  
  // ❌ 问题：只是创建临时联系人，没有调用addContact()
  final contact = ImContact(jid: jid, name: jid.split('@').first);
  
  // 直接打开聊天页面
  Navigator.of(context).push(
    MaterialPageRoute(builder: (context) => ImChatDetailPage(contact: contact))
  );
}
```

**问题**：
- 联系人**不会**出现在 roster 列表中
- 联系人**不会**保存到服务器
- 下次连接时，这个联系人**不会**自动出现
- **无法**看到对方的在线状态

### 当前 addContact() 实现

```dart
// Web端和Native端都是TODO
Future<void> addContact(String jid, {String? name}) async {
  // TODO: 实现添加联系人
  // ❌ 什么都没做！
}
```

---

## 🎯 addContact 应该做什么？

### 完整的 addContact 流程

`addContact()` 应该执行以下操作：

#### 步骤 1: 添加 Roster Item（IQ Set）

```xml
<!-- 发送IQ请求，添加联系人到roster -->
<iq type="set" id="add-contact-1">
  <query xmlns="jabber:iq:roster">
    <item jid="alice@example.com" name="Alice"/>
  </query>
</iq>
```

**作用**：
- ✅ 将联系人添加到服务器的 roster 中
- ✅ 联系人会出现在你的 roster 列表中
- ✅ 下次连接时会自动同步

#### 步骤 2: 发送 Subscription 请求（Presence Subscribe）

```xml
<!-- 发送订阅请求，请求查看对方的在线状态 -->
<presence to="alice@example.com" type="subscribe"/>
```

**作用**：
- ✅ 请求查看对方的在线状态
- ✅ 如果对方同意，subscription 状态会变为 "both"
- ✅ 可以看到对方的在线/离线状态

### 代码实现示例

```dart
Future<void> addContact(String jid, {String? name}) async {
  if (!_isConnected) {
    throw Exception('XMPP未连接');
  }

  // 步骤 1: 添加 roster item
  // 发送 IQ set 请求
  final iqXml = '''
    <iq type="set" id="add-${DateTime.now().millisecondsSinceEpoch}">
      <query xmlns="jabber:iq:roster">
        <item jid="$jid"${name != null ? ' name="$name"' : ''}/>
      </query>
    </iq>
  ''';

  // 发送IQ请求（等待响应确认）
  await _sendIQ(iqXml);

  // 步骤 2: 发送订阅请求
  // 发送 presence subscribe
  final presenceXml = '''
    <presence to="$jid" type="subscribe"/>
  ''';

  await _sendPresence(presenceXml);

  Logger.info('✅ 已添加联系人: $jid${name != null ? " ($name)" : ""}');
}
```

---

## 🔄 改进方案

### 方案 1: 修改"新建聊天"对话框（推荐）

**选项 A: 直接添加为联系人**

```dart
_showNewChatDialog() {
  // 用户输入JID后
  final jid = jidController.text.trim();
  
  // ✅ 调用addContact()添加到roster
  await ref.read(imProvider.notifier).addContact(jid);
  
  // 然后打开聊天页面
  final contact = ImContact(jid: jid, name: jid.split('@').first);
  Navigator.of(context).push(
    MaterialPageRoute(builder: (context) => ImChatDetailPage(contact: contact))
  );
}
```

**选项 B: 让用户选择**

```dart
_showNewChatDialog() {
  // 添加一个复选框
  bool addToRoster = true; // 默认添加到roster
  
  // 用户可以选择：
  // - 只聊天（不添加到roster）
  // - 添加到联系人（调用addContact）
}
```

### 方案 2: 分离"新建聊天"和"添加联系人"

**UI改进**：

```dart
AppBar(
  actions: [
    // 添加联系人按钮
    IconButton(
      icon: Icon(Icons.person_add),
      onPressed: () => _showAddContactDialog(context, ref),
      tooltip: '添加联系人',
    ),
    // 新建聊天按钮（FloatingActionButton保持不变）
  ],
)
```

**两个不同的功能**：
1. **添加联系人** → 调用 `addContact()` → 添加到roster → 发送subscription请求
2. **新建聊天** → 直接打开聊天页面（临时联系人，不添加到roster）

---

## 📊 对比表

| 操作 | 当前实现 | 应该的实现 |
|------|---------|-----------|
| **新建聊天** | 创建临时联系人，直接打开聊天 | 可选：添加到roster或只聊天 |
| **添加到roster** | ❌ 未实现 | ✅ 发送IQ set请求 |
| **发送subscription** | ❌ 未实现 | ✅ 发送presence subscribe |
| **联系人持久化** | ❌ 不持久化 | ✅ 保存到服务器 |
| **状态可见性** | ❌ 看不到对方状态 | ✅ 可以看到状态（如果对方同意） |

---

## 🎯 推荐实现

### 1. 先实现 addContact() 方法

```dart
// Web端和Native端都需要实现
Future<void> addContact(String jid, {String? name}) async {
  // 1. 添加roster item（IQ set）
  // 2. 发送subscription请求（presence subscribe）
}
```

### 2. 修改UI，提供两个选项

```dart
// 选项1: 只聊天（当前行为，保持不变）
// 选项2: 添加到联系人（调用addContact）
```

### 3. 或者：新建聊天时自动添加到roster

```dart
// 新建聊天时，自动调用addContact()
// 这样联系人会自动保存，下次连接时还在
```

---

## 💡 关键理解

### addContact = Roster + Subscription

- **Roster**：将联系人保存到服务器（持久化）
- **Subscription**：请求查看对方的在线状态

### 当前UI的问题

- **只聊天**：可以发消息，但联系人不会保存，看不到状态
- **添加联系人**：联系人会保存，可以看到状态（如果对方同意）

### 建议

1. **实现 `addContact()` 方法**（Web和Native）
2. **修改UI**：新建聊天时询问是否添加到联系人
3. **或者**：新建聊天时自动添加到联系人（更简单）

---

## 📝 总结

1. **addContact 应该做什么**：
   - ✅ 添加 roster item（IQ set）
   - ✅ 发送 subscription 请求（presence subscribe）

2. **当前UI的问题**：
   - ❌ 没有调用 addContact()
   - ❌ 只是创建临时联系人
   - ❌ 联系人不会保存到服务器

3. **改进方向**：
   - 实现 addContact() 方法
   - 修改UI，在新建聊天时调用 addContact()
   - 或者提供"只聊天"和"添加联系人"两个选项

---

**最后更新**: 2025-01-23

