# 联系人管理实现经验

> **功能定位**：添加/删除联系人、Roster管理  
> **相关代码**：`xmpp_datasource_native.dart`, `xmpp_datasource_web.dart`, `im_repository_impl.dart`, `widgets/contact/contact_list_item.dart`, `domain/usecases/sort_contacts_usecase.dart`

> 📝 **重构更新**（2025-01）：联系人列表项已提取为独立Widget，排序逻辑已提取为UseCase

---

## 📍 实现状态

### UI层（重构后）⭐

**代码位置**：
- `widgets/contact/contact_list_item.dart` - 联系人列表项组件（已提取）
- `pages/im_chat_list_page.dart` - 聊天列表页面（~365行，已重构）
- `domain/usecases/sort_contacts_usecase.dart` - 联系人排序UseCase（已提取）

**已实现功能**：
- ✅ 联系人列表显示（头像、名称、最后消息）
- ✅ 未读消息数显示
- ✅ 滑动删除功能
- ✅ 联系人排序（按最后消息时间）

### Native端 (`xmpp_datasource_native.dart`)

**代码位置**：
- `addContact()` 方法：行 744-810
- `removeContact()` 方法：行 813-876

**已实现功能**：
- ✅ 发送 IQ set 添加/删除 roster item
- ✅ 发送 presence subscribe/unsubscribe 请求
- ✅ 错误处理和超时处理

### Web端 (`xmpp_datasource_web.dart`)

**代码位置**：
- `addContact()` 方法：行 1003-1081
- `removeContact()` 方法：行 1084-1149

**已实现功能**：
- ✅ 发送 IQ set 添加/删除 roster item
- ✅ 发送 presence subscribe/unsubscribe 请求
- ✅ XML 转义处理
- ✅ 错误处理和超时处理

---

## 🔧 技术细节

### 添加联系人流程

**步骤**：
1. 发送 IQ set 添加 roster item
2. 发送 presence subscribe 请求
3. 等待对方同意（presence subscribed）
4. 自动添加到本地数据库

**关键代码（Native端）**：
```dart
// 1. 添加 roster item
await _whixp!.sendIq(
  to: jid,
  type: 'set',
  child: WhixpXMLNode('query', attributes: {
    'xmlns': 'jabber:iq:roster',
  })..addChild(WhixpXMLNode('item', attributes: {
    'jid': jid,
    'name': name,
  })),
);

// 2. 发送订阅请求
await _whixp!.sendPresence(
  to: jid,
  type: 'subscribe',
);
```

### 删除联系人流程

**步骤**：
1. 发送 presence unsubscribe 请求
2. 发送 IQ set 删除 roster item
3. 从本地数据库删除

**关键代码（Web端）**：
```dart
// 1. 取消订阅
final unsubscribeXml = '''
<presence to="${_escapeXml(jid)}" type="unsubscribe"/>
''';
await _sendStanza(unsubscribeXml);

// 2. 删除 roster item
final removeRosterXml = '''
<iq type="set" to="${_escapeXml(jid)}">
  <query xmlns="jabber:iq:roster">
    <item jid="${_escapeXml(jid)}" subscription="remove"/>
  </query>
</iq>
''';
await _sendStanza(removeRosterXml);
```

### XML转义处理（Web端）

**必要性**：
- Web端需要手动构建XML
- 必须转义特殊字符（<, >, &, ", '）

**实现**：
```dart
String _escapeXml(String text) {
  return text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
```

---

## ⚠️ 注意事项

### 1. 订阅状态管理

**XMPP订阅状态**：
- `none` - 无订阅关系
- `to` - 我订阅了对方
- `from` - 对方订阅了我
- `both` - 双向订阅

**处理逻辑**：
- 添加联系人时发送 `subscribe` 请求
- 删除联系人时发送 `unsubscribe` 请求
- 需要处理对方的 `subscribed`/`unsubscribed` 响应

### 2. 错误处理

**常见错误**：
- 网络超时
- 服务器拒绝（权限不足）
- JID格式错误

**当前实现**：
- ✅ 所有操作都有超时处理
- ✅ 错误信息记录到日志
- ✅ 抛出异常供上层处理

### 3. 本地数据库同步

**Repository层处理**：
- 添加联系人后自动保存到本地数据库
- 删除联系人后自动从数据库删除
- 保证本地数据与服务器同步

---

## 📊 代码质量评分

### 架构设计 ⭐⭐⭐⭐⭐

**优点**：
- ✅ Repository模式实现标准
- ✅ 职责清晰：协调XMPP和本地存储
- ✅ 依赖注入：通过构造函数注入

### 代码质量 ⭐⭐⭐⭐⭐

**优点**：
- ✅ 参数验证完善
- ✅ XML转义处理（Web端）
- ✅ 错误处理完善

---

## 🔗 相关文档

- [ROSTER_AND_SUBSCRIPTION_CLARIFICATION.md](../../tech_research/ROSTER_AND_SUBSCRIPTION_CLARIFICATION.md) - Roster和订阅关系说明
- [ADD_CONTACT_EXPLANATION.md](../../tech_research/ADD_CONTACT_EXPLANATION.md) - 添加联系人详细说明

---

**最后更新**: 2025-01-XX

