# Roster 与 Subscription 关系详解

## ❓ 常见误解

### 误解 1: "添加联系人需要对方同意，否则roster列表为空"
**❌ 错误！**

### 误解 2: "Roster必须对方同意才能添加"
**❌ 错误！**

---

## ✅ 正确理解

### 核心区别

| 概念 | 是否需要对方同意 | 说明 |
|------|----------------|------|
| **添加联系人到 Roster** | ❌ **不需要** | 这是**单方面操作**，你可以把任何人添加到你的roster中 |
| **订阅（Subscription）** | ✅ **需要** | 只有对方同意，你才能看到对方的在线状态 |

### 关键点

1. **Roster 是本地联系人列表**
   - 类似于手机通讯录
   - 你可以添加任何人，不需要对方知道
   - 添加后立即出现在你的roster中

2. **Subscription 是双向关系**
   - 控制"谁可以看到我的在线状态"
   - 需要对方同意才能看到状态
   - 但即使没有订阅，联系人也会在roster中

---

## 📋 实际场景示例

### 场景 1: 添加联系人（对方未同意）

**操作**：Alice 添加 Bob 到 roster

**结果**：
- ✅ Bob **立即**出现在 Alice 的 roster 列表中
- ❌ Alice **无法**看到 Bob 的在线状态（因为 subscription = "to"）
- ✅ Alice **可以**给 Bob 发送消息（取决于服务器配置）

**Roster 状态**：
```xml
<item jid="bob@example.com" 
      name="Bob" 
      subscription="to"/>  <!-- 我订阅了对方，但对方未同意 -->
```

### 场景 2: 对方同意订阅

**操作**：Bob 同意 Alice 的订阅请求

**结果**：
- ✅ Bob 仍然在 Alice 的 roster 中
- ✅ Alice **现在可以**看到 Bob 的在线状态
- ✅ subscription 状态变为 "both"（相互订阅）

**Roster 状态更新**：
```xml
<item jid="bob@example.com" 
      name="Bob" 
      subscription="both"/>  <!-- 相互订阅，可以看到彼此状态 -->
```

### 场景 3: 新账号（没有任何联系人）

**情况**：刚注册的新账号，还没有添加过任何人

**结果**：
- ✅ `getRoster()` 返回**空列表**（这是正常的！）
- ✅ 需要先调用 `addContact()` 添加联系人
- ✅ 添加后，`getRoster()` 就会返回该联系人

---

## 🔍 为什么 Roster 列表可能为空？

### 可能的原因

1. **新账号，还没有添加过联系人** ✅ 正常
   - 解决方案：调用 `addContact()` 添加联系人

2. **Native 端 `getRoster()` 未实现** ⚠️ 代码问题
   - 当前状态：返回空列表 `return []`
   - 解决方案：实现真正的 IQ 请求获取 roster

3. **服务器配置问题** ⚠️ 服务器问题
   - 某些服务器可能限制 roster 功能
   - 检查服务器日志

4. **网络或连接问题** ⚠️ 连接问题
   - 确保 XMPP 连接正常
   - 检查 IQ 请求是否成功发送

---

## 📝 正确的添加联系人流程

### 步骤 1: 添加联系人到 Roster（不需要对方同意）

```dart
// 1. 发送 IQ set 添加 roster item
<iq type="set" id="add1">
  <query xmlns="jabber:iq:roster">
    <item jid="bob@example.com" name="Bob"/>
  </query>
</iq>
```

**结果**：
- ✅ Bob 立即出现在你的 roster 中
- ✅ `getRoster()` 会返回 Bob（subscription = "none" 或 "to"）

### 步骤 2: 发送订阅请求（可选，但推荐）

```dart
// 2. 发送订阅请求，请求查看对方的在线状态
<presence to="bob@example.com" type="subscribe"/>
```

**结果**：
- ✅ 如果 Bob 同意，subscription 变为 "both"
- ✅ 你可以看到 Bob 的在线状态
- ❌ 如果 Bob 不同意，subscription 保持 "to"
- ✅ 但 Bob **仍然在你的 roster 中**

### 步骤 3: 对方同意（对方操作）

```dart
// Bob 同意 Alice 的订阅请求
<presence to="alice@example.com" type="subscribed"/>
```

**结果**：
- ✅ 服务器推送 roster 更新
- ✅ subscription 变为 "both"
- ✅ 双方都可以看到彼此的在线状态

---

## 💡 关键理解

### Roster ≠ 好友关系

- **Roster** = 你的联系人列表（单方面）
- **Subscription = "both"** = 真正的好友关系（双向）

### 类比理解

| XMPP 概念 | 类比 | 说明 |
|-----------|------|------|
| **Roster** | 手机通讯录 | 你可以添加任何人，不需要对方同意 |
| **Subscription = "to"** | 发送了好友请求，对方未同意 | 对方在你的通讯录中，但看不到状态 |
| **Subscription = "both"** | 双方互为好友 | 可以看到彼此的在线状态 |

---

## 🛠️ 在你的项目中的实现

### 当前状态

1. **Web 端**：
   - ✅ `getRoster()` 已实现（发送 IQ get 请求）
   - ❌ `addContact()` 未实现（TODO）

2. **Native 端**：
   - ❌ `getRoster()` 未实现（返回空列表）
   - ❌ `addContact()` 未实现（TODO）

### 实现建议

#### 1. 实现 `addContact()`（Web 和 Native）

```dart
Future<void> addContact(String jid, {String? name}) async {
  // 步骤 1: 添加 roster item（不需要对方同意）
  // 发送 IQ set 请求
  
  // 步骤 2: 发送订阅请求（可选，但推荐）
  // 发送 presence subscribe
}
```

**重要**：即使对方不同意订阅，联系人也会出现在 roster 中！

#### 2. 实现 `getRoster()`（Native）

```dart
Future<List<ImContact>> getRoster() async {
  // 发送 IQ get 请求获取 roster
  // 解析响应中的 <item> 元素
  // 返回联系人列表
}
```

**注意**：如果账号是新账号，返回空列表是正常的！

---

## ❓ FAQ

### Q1: 为什么我添加了联系人，但 `getRoster()` 还是返回空列表？

**A**: 可能的原因：
1. **Native 端未实现**：检查是否是 Native 端，`getRoster()` 可能返回空列表
2. **添加失败**：检查 `addContact()` 是否真正发送了 IQ 请求
3. **服务器未保存**：检查服务器是否成功保存了 roster item
4. **获取时机**：确保在添加后等待一段时间再获取（或监听 roster 更新）

### Q2: 添加联系人后，对方会收到通知吗？

**A**: 
- **添加 roster item**：对方**不会**收到通知（这是单方面操作）
- **发送订阅请求**：对方**会**收到 `type="subscribe"` 的 presence

### Q3: 可以给 roster 中但未订阅的联系人发消息吗？

**A**: 取决于服务器配置。大多数情况下：
- ✅ 可以发送消息（如果知道 JID）
- ❌ 无法看到对方的在线状态（除非订阅）

### Q4: 如何判断联系人是否在 roster 中？

**A**: 
- 调用 `getRoster()` 获取列表
- 检查返回的列表中是否包含该 JID
- 如果 subscription = "none"，说明在 roster 中但未订阅

### Q5: 删除联系人需要对方同意吗？

**A**: ❌ **不需要**。删除联系人也是单方面操作：
- 从你的 roster 中删除
- 发送 `unsubscribe` presence（取消订阅）
- 对方不会自动从他们的 roster 中删除你

---

## 📊 状态对照表

| 操作 | Roster 中 | Subscription | 可以看到状态 | 可以发消息 |
|------|-----------|--------------|--------------|------------|
| 未添加 | ❌ | none | ❌ | ✅ (如果知道JID) |
| 已添加，未订阅 | ✅ | none | ❌ | ✅ |
| 已添加，我订阅了对方 | ✅ | to | ❌ | ✅ |
| 对方订阅了我 | ✅ | from | ✅ | ✅ |
| 相互订阅 | ✅ | both | ✅ | ✅ |

---

## 🎯 总结

1. **Roster 添加是单方面的**，不需要对方同意
2. **添加后立即出现在 roster 中**，即使 subscription = "none"
3. **Subscription 需要对方同意**，才能看到在线状态
4. **新账号的 roster 为空是正常的**，需要先添加联系人
5. **Native 端的 `getRoster()` 需要实现**，当前返回空列表

---

**最后更新**: 2025-01-23

