# IM功能待完成任务

> **文档目的**：记录IM功能待完成任务的技术方案和实现细节  
> **适用对象**：开发团队、任务分配者  
> **最后更新**：2025-11-11

---

## 📊 任务概览

### 按优先级统计

| 优先级 | 任务数 | 状态 |
|--------|--------|------|
| **P2（应该实现）** | 15 | 4已完成，11待实现 |
| **P3（可选实现）** | 20 | 待实现/已跳过 |
| **总计** | **39** | - |

### 按功能类别统计

| 类别 | P2任务数 | P3任务数 | 总计 |
|------|----------|----------|------|
| **连接与认证** | 1 | 1 | 2 |
| **联系人管理** | 3 | 0 | 3 |
| **UI功能** | 10 | 4 | 14 |
| **富媒体消息** | 3 | 3 | 6 |
| **高级功能** | 0 | 5 | 5 |
| **体验优化** | 2 | 7 | 9 |
| **总计** | **18** | **20** | **38** |

---

## 📋 目录

> **说明**：任务已按依赖关系和优先级重新排序。建议按照阶段顺序实现，每个阶段内的任务可以并行开发。

### 📊 依赖关系图

**P2任务依赖关系：**
```
阶段1（基础，无依赖）
├── 任务8：自动重连机制 
├── 任务25：数据迁移策略 
├── 任务11：联系人头像显示
├── 任务12：联系人搜索
├── 任务13：置顶会话
├── 任务14：消息分组显示
├── 任务17：消息撤回
├── 任务19：App图标徽章
└── 任务24：文件上传(服务器暂时还未支持，我们需要个假的内容服务器地址)

阶段2（依赖阶段1）
├── 任务43：联系人信息页 ✅ UI完成 → 依赖任务11（头像显示）
├── 任务20：增强搜索功能 → 依赖任务12
├── 任务22：@提及功能 → 依赖任务12
├── 任务23：图片消息 → 依赖任务24
└── 任务21：语音消息 → 依赖任务24

阶段3（依赖阶段2）
├── 任务15：消息引用回复 → 依赖任务14
├── 任务16：消息转发 ✅ UI完成 → 依赖任务23、24（功能逻辑待实现）
└── 任务18：会话内消息搜索 → 依赖任务20

阶段4（代码质量）
└── 任务10：添加单元测试
```

**P3任务依赖关系：**
```
阶段1（基础，无依赖）
├── 任务26：多设备登录
├── 任务27：会话分组显示
├── 任务28：多选消息
├── 任务30：草稿保存 (这个上提下优先级)
├── 任务31：输入状态提示
├── 任务37：主题切换
├── 任务38：免打扰模式
├── 任务41：细化错误类型
├── 任务42：性能监控
├── 任务36：端到端加密
└── 任务7：消息送达/已读回执 (回执暂时只在单聊中添加)

阶段2（依赖P2阶段1）
├── 任务29：相对时间显示 → 依赖P2任务14
├── 任务32：视频消息 → 依赖P2任务24
└── 任务33：位置消息 → 依赖P2任务24

阶段3（依赖P2阶段2或P3阶段1）
├── 任务34：联系人分享 → 依赖P2任务43
├── 任务35：群聊功能 → 依赖P2任务22
├── 任务39：搜索历史 → 依赖P2任务20
└── 任务40：按类型筛选 → 依赖P2任务20
```

### P2 - 应该实现（重要功能）

#### 阶段1：基础功能（无依赖，可优先实现）

**连接与认证**
1. ~~[任务8：实现自动重连机制](#任务8实现自动重连机制)~~ ✅ **已完成**（2025-11-11）

**代码质量（基础架构）**
2. [任务25：实现数据迁移策略](#任务25实现数据迁移策略) - 基础架构，建议早期实现

**联系人管理**
3. ~~[任务11：完善联系人头像显示](#任务11完善联系人头像显示)~~ ✅ **已完成**（2025-11-11）
4. ~~[任务12：实现联系人搜索](#任务12实现联系人搜索)~~ ✅ **已完成**（2025-11-11）

**UI功能**
5. [任务13：实现置顶会话](#任务13实现置顶会话)
6. [任务14：实现消息分组显示](#任务14实现消息分组显示)
7. [任务17：实现消息撤回](#任务17实现消息撤回)
8. [任务19：实现App图标徽章](#任务19实现app图标徽章)

**富媒体消息（基础）**
9. [任务24：实现文件上传](#任务24实现文件上传) - 图片、语音、视频的基础

#### 阶段2：依赖阶段1的功能

**联系人管理**
10. [任务43：实现联系人信息页](#任务43实现联系人信息页) ✅ UI完成 - 依赖任务11（头像显示）

**UI功能**
11. [任务20：增强搜索功能](#任务20增强搜索功能) - 依赖任务12（联系人搜索）

**输入增强**
12. ~~[任务22：实现@提及功能](#任务22实现提及功能)~~ ✅ **已完成**（2025-11-11） - 依赖任务12（联系人搜索）

**富媒体消息**
13. [任务23：实现图片消息](#任务23实现图片消息) - 依赖任务24（文件上传）
14. [任务21：实现语音消息](#任务21实现语音消息) - 依赖任务24（文件上传）

#### 阶段3：依赖阶段2的功能

**UI功能**
15. [任务15：实现消息引用回复](#任务15实现消息引用回复) - 依赖任务14（消息分组显示）
16. ~~[任务16：完善消息转发功能](#任务16完善消息转发功能)~~ ✅ **已完成**（2025-11-11） - 依赖任务23（图片消息）、任务24（文件上传）
17. [任务18：实现会话内消息搜索](#任务18实现会话内消息搜索) - 依赖任务20（增强搜索功能）

#### 阶段4：代码质量

**代码质量**
18. [任务10：添加单元测试](#任务10添加单元测试)

### P3 - 可选实现（增强功能）

#### 阶段1：基础功能（无依赖，可优先实现）

**连接与认证**
1. [任务26：实现多设备登录](#任务26实现多设备登录)

**UI功能**
2. [任务27：实现会话分组显示](#任务27实现会话分组显示)
3. [任务28：实现多选消息](#任务28实现多选消息)

**输入增强**
4. [任务30：实现草稿保存](#任务30实现草稿保存)
5. [任务31：实现输入状态提示](#任务31实现输入状态提示)

**体验优化**
6. [任务37：实现主题切换](#任务37实现主题切换)
7. [任务38：实现免打扰模式](#任务38实现免打扰模式)

**代码质量**
8. [任务41：细化错误类型](#任务41细化错误类型)
9. [任务42：实现性能监控](#任务42实现性能监控)

**高级功能**
10. [任务36：实现端到端加密](#任务36实现端到端加密)
11. [任务7：实现消息送达/已读回执](#任务7实现消息送达已读回执)

#### 阶段2：依赖P2阶段1的功能

**UI功能**
12. [任务29：实现相对时间显示](#任务29实现相对时间显示) - 依赖P2任务14（消息分组显示）

**富媒体消息**
13. [任务32：实现视频消息](#任务32实现视频消息) - 依赖P2任务24（文件上传）
14. [任务33：实现位置消息](#任务33实现位置消息) - 依赖P2任务24（文件上传，虽然不是必须）

#### 阶段3：依赖P2阶段2或P3阶段1的功能

**富媒体消息**
15. [任务34：实现联系人分享](#任务34实现联系人分享) - 依赖P2任务43（联系人信息页）

**高级功能**
16. [任务35：实现群聊功能](#任务35实现群聊功能) - 依赖P2任务22（@提及功能）

**体验优化**
17. [任务39：实现搜索历史](#任务39实现搜索历史) - 依赖P2任务20（增强搜索功能）
18. [任务40：实现按类型筛选](#任务40实现按类型筛选) - 依赖P2任务20（增强搜索功能）

---

## 任务7：实现消息送达/已读回执 ⏸️

**优先级**：🟡 P3（低优先级）

**状态**：⏸️ **暂时跳过** - 非强需求，数据量较大，待用户明确需求后再实现

**背景**：
- MessageStatus枚举已定义delivered/read状态
- 但未实现XEP-0184（消息回执）和XEP-0333（已读回执）
- 消息状态永远停留在sent

**目标**：
实现消息送达和已读回执，类似WhatsApp的双勾

**暂不实现的原因**：
1. **非强需求**：当前单聊和群聊功能已基本满足使用需求
2. **数据量较大**：群聊回执会产生大量数据（每个成员每条消息一个回执）
3. **需要用户明确开启**：只有当用户明确发送的消息需要回执时，才记录回执数据
4. **实现复杂度高**：需要处理离线回执、状态恢复、数据持久化等多个复杂场景

**未来实现建议**：
- 提供用户设置选项：允许用户选择是否启用消息回执功能
- 默认关闭回执功能，减少数据量和服务器负担
- 仅在用户明确开启时，才请求和记录回执
- 考虑实现单聊回执优先（数据量小），群聊回执后续（数据量大）

---

### 技术方案

#### 1. 群聊回执统计方式

**问题**：群聊中"多少已读"的数据是服务器提供还是客户端统计？

**答案**：**客户端统计**（标准XMPP实现）

**XMPP标准规定**：
- 回执是点对点的（peer-to-peer），每个成员单独向发送方发送回执
- 服务器只负责转发回执消息，不负责统计
- 发送方客户端需要自己统计收到的回执数量

**实现流程**：
```
发送方A发送群消息
    ↓
服务器转发给所有成员（B、C、D）
    ↓
成员B收到消息 → 发送回执给A
成员C收到消息 → 发送回执给A
成员D收到消息 → 发送回执给A
    ↓
发送方A收到3个回执消息
    ↓
客户端A统计：3/3 已送达
```

**数据结构扩展**：
```dart
class ImMessage {
  // ... 现有字段 ...
  
  /// 群聊回执统计（客户端维护）
  /// 仅对群聊消息（type == 'groupchat'）有效
  final MessageReceiptStats? receiptStats;
}

class MessageReceiptStats {
  final int totalMembers;        // 群成员总数（从MUC获取）
  final Set<String> deliveredBy;  // 已送达的成员JID集合
  final Set<String> readBy;       // 已读的成员JID集合
  
  // 计算属性
  int get deliveredCount => deliveredBy.length;
  int get readCount => readBy.length;
  bool get allDelivered => deliveredCount == totalMembers;
  bool get allRead => readCount == totalMembers;
}
```

---

#### 2. 离线回执遗漏问题

**问题场景**：
```
时间线：
1. 发送方A发送群消息（10:00）
2. 发送方A下线（10:01）
3. 成员B收到消息，发送回执（10:02）
4. 成员C收到消息，发送回执（10:03）
5. 成员D收到消息，发送回执（10:04）
6. 发送方A重新上线（10:30）
```

**问题**：发送方A能否收到B、C、D的回执？

**答案**：**可能丢失**，需要客户端处理

**XMPP标准规定**：
- 回执是普通的`<message>` stanza，理论上可以被存储为离线消息
- 但服务器可能不存储回执（回执没有`<body>`，可能被忽略）
- 取决于服务器配置（ejabberd的`mod_offline`模块）

**实际实现中的问题**：
1. 离线消息存储可能不包含回执（服务器可能只存储有`<body>`的消息）
2. MAM（消息归档）可能不包含回执（MAM通常只归档实际消息内容）
3. 回执丢失的后果：发送方无法知道哪些成员已送达/已读

---

#### 3. 解决方案

##### 方案1：客户端立即持久化回执（必须）

**实现要点**：
- 收到回执时立即保存到本地数据库
- 不依赖服务器存储
- 确保回执状态不丢失

**数据结构**：
```dart
// 回执表（单独存储）
class MessageReceipts extends Table {
  TextColumn get messageId => text()();      // 消息ID
  TextColumn get fromJid => text()();        // 发送回执的成员JID
  TextColumn get receiptType => text()();     // 'delivered' 或 'read'
  DateTimeColumn get receivedAt => dateTime()();
  
  @override
  Set<Column> get primaryKey => {messageId, fromJid, receiptType};
}
```

**实现代码**：
```dart
// 在收到回执时立即保存
Future<void> saveReceipt({
  required String messageId,
  required String fromJid,
  required String receiptType, // 'delivered' 或 'read'
}) async {
  await _localDataSource.saveReceipt(
    messageId: messageId,
    fromJid: fromJid,
    receiptType: receiptType,
    receivedAt: DateTime.now(),
  );
}

// 从本地数据库恢复回执统计
Future<MessageReceiptStats> getReceiptStats(String messageId) async {
  final receipts = await _localDataSource.getReceipts(messageId);
  final deliveredBy = receipts
      .where((r) => r.receiptType == 'delivered')
      .map((r) => r.fromJid)
      .toSet();
  final readBy = receipts
      .where((r) => r.receiptType == 'read')
      .map((r) => r.fromJid)
      .toSet();
  
  // 获取群成员总数（从MUC获取）
  final totalMembers = await _getGroupMemberCount(messageId);
  
  return MessageReceiptStats(
    totalMembers: totalMembers,
    deliveredBy: deliveredBy,
    readBy: readBy,
  );
}
```

---

##### 方案2：启用XEP-0198流管理（推荐）

**XEP-0198（Stream Management）功能**：
- 恢复断线期间的消息（包括回执）
- 需要客户端和服务器都支持
- 可以确保回执不丢失

**实现要点**：
```dart
// 在连接时启用流管理
_whixp!.enableStreamManagement();

// 重新连接后恢复会话
_whixp!.resumeStream();
```

**注意事项**：
- 需要服务器支持XEP-0198
- 需要客户端实现流管理逻辑
- 可以恢复断线期间的回执消息

---

##### 方案3：重新上线后恢复状态（必须）

**实现流程**：
1. 重新上线后，从本地数据库恢复回执统计
2. 显示准确的状态（即使部分回执丢失）
3. 可选：向服务器请求回执状态（如果服务器支持）

**实现代码**：
```dart
// 重新上线后恢复回执状态
Future<void> restoreReceiptStats() async {
  // 获取所有发送的消息（需要回执统计的）
  final sentMessages = await _localDataSource.getSentMessages();
  
  for (final message in sentMessages) {
    // 从本地数据库恢复回执统计
    final receiptStats = await getReceiptStats(message.id);
    
    // 更新消息状态
    if (message.type == 'groupchat' && receiptStats != null) {
      // 更新群聊消息的回执统计
      _updateMessageReceiptStats(message.id, receiptStats);
    } else if (message.type == 'chat') {
      // 单聊：根据回执更新状态
      if (receiptStats.readBy.isNotEmpty) {
        _updateMessageStatus(message.id, MessageStatus.read);
      } else if (receiptStats.deliveredBy.isNotEmpty) {
        _updateMessageStatus(message.id, MessageStatus.delivered);
      }
    }
  }
}
```

---

##### 方案4：容错处理（必须）

**实现要点**：
- 接受回执可能丢失的情况
- 显示"部分已送达"而不是"全部已送达"（如果统计不完整）
- 提供"刷新回执状态"功能（如果服务器支持）

**显示逻辑**：
```dart
// 单聊回执显示
String getReceiptDisplayText(ImMessage message) {
  if (message.type == 'chat') {
    switch (message.status) {
      case MessageStatus.sent:
        return '已发送'; // 单勾
      case MessageStatus.delivered:
        return '已送达'; // 双灰勾
      case MessageStatus.read:
        return '已读'; // 双蓝勾
      default:
        return '';
    }
  }
  
  // 群聊回执显示
  if (message.type == 'groupchat' && message.receiptStats != null) {
    final stats = message.receiptStats!;
    if (stats.allRead) {
      return '所有成员已读'; // 双蓝勾
    } else if (stats.allDelivered) {
      return '所有成员已送达'; // 双灰勾
    } else {
      // 部分送达/已读
      return '${stats.deliveredCount}/${stats.totalMembers} 已送达';
    }
  }
  
  return '';
}
```

---

### 实现优先级

**注意**：由于数据量较大且非强需求，建议仅在用户明确开启回执功能时实现。

**必须实现**（核心功能，仅在用户开启回执时）：
1. ✅ **用户设置选项**：允许用户选择是否启用回执功能（默认关闭）
2. ✅ 客户端立即持久化回执（收到回执时立即保存）
3. ✅ 重新上线后恢复状态（从本地数据库恢复）
4. ✅ 容错处理（接受部分丢失）

**推荐实现**（增强功能）：
5. ⭐ **按消息启用**：允许用户发送消息时选择是否需要回执
6. ⭐ 启用XEP-0198流管理（恢复断线期间的回执）
7. ⭐ 提供"刷新回执状态"功能（如果服务器支持）

**可选实现**（高级功能）：
8. 💡 向服务器请求回执状态（如果服务器提供API）
9. 💡 回执状态同步（多设备同步）
10. 💡 **单聊优先**：先实现单聊回执（数据量小），群聊回执后续实现

---

### 数据库设计

**新增表：MessageReceipts**

```dart
class MessageReceipts extends Table {
  // 主键：消息ID + 发送者JID + 回执类型（确保唯一性）
  TextColumn get messageId => text()();
  TextColumn get fromJid => text()();        // 发送回执的成员JID
  TextColumn get receiptType => text()();     // 'delivered' 或 'read'
  DateTimeColumn get receivedAt => dateTime()();
  
  @override
  Set<Column> get primaryKey => {messageId, fromJid, receiptType};
}
```

**索引优化**：
- 在`messageId`上创建索引（快速查询某条消息的所有回执）
- 在`fromJid`上创建索引（快速查询某个成员的回执）

---

### 实现检查清单

**子任务7.1**：在发送消息时请求回执
- [ ] 单聊：添加`<request xmlns="urn:xmpp:receipts"/>`
- [ ] 群聊：添加`<request xmlns="urn:xmpp:receipts"/>`
- [ ] 确保消息ID唯一

**子任务7.2**：监听回执消息并更新状态
- [ ] 监听`<received xmlns="urn:xmpp:receipts"/>`消息
- [ ] 监听`<displayed xmlns="urn:xmpp:chat-markers:0"/>`消息
- [ ] 立即保存回执到本地数据库
- [ ] 更新消息状态（单聊）或回执统计（群聊）

**子任务7.3**：收到消息时发送回执
- [ ] 检测消息中的`<request xmlns="urn:xmpp:receipts"/>`
- [ ] 发送`<received xmlns="urn:xmpp:receipts"/>`回执
- [ ] 确保回执消息的`id`属性正确

**子任务7.4**：进入聊天页面发送已读标记
- [ ] 检测消息中的`<markable xmlns="urn:xmpp:chat-markers:0"/>`
- [ ] 发送`<displayed xmlns="urn:xmpp:chat-markers:0"/>`标记
- [ ] 确保标记消息的`id`属性正确

**子任务7.5**：扩展数据结构支持群聊回执统计
- [ ] 创建`MessageReceiptStats`类
- [ ] 扩展`ImMessage`添加`receiptStats`字段
- [ ] 更新数据库表结构（如果需要）

**子任务7.6**：实现回执本地持久化
- [ ] 创建`MessageReceipts`数据库表
- [ ] 实现`saveReceipt`方法
- [ ] 实现`getReceiptStats`方法
- [ ] 在收到回执时立即保存

**子任务7.7**：实现回执状态恢复机制
- [ ] 实现`restoreReceiptStats`方法
- [ ] 在重新上线后调用恢复方法
- [ ] 更新消息状态和回执统计

**实现前提条件**：
- ✅ 用户明确开启回执功能（设置选项）
- ✅ 用户发送消息时选择需要回执
- ✅ 服务器支持XEP-0184和XEP-0333

**参考资料**：
- [XEP-0184: Message Delivery Receipts](https://xmpp.org/extensions/xep-0184.html)
- [XEP-0333: Chat Markers](https://xmpp.org/extensions/xep-0333.html)
- [XEP-0198: Stream Management](https://xmpp.org/extensions/xep-0198.html)

---

## 任务8：实现自动重连机制

**优先级**：🟢 P2

**状态**：✅ **已完成**（2025-11-11）

**背景**：
- 网络波动或服务器重启会导致连接断开
- 目前需要用户手动重新连接
- 影响用户体验

**目标**：
实现自动重连（指数退避策略）

**已完成功能**：
- ✅ 指数退避算法实现（Native + Web）
- ✅ 最大重连次数限制（10次）
- ✅ 连接状态管理
- ✅ Debug断连按钮（测试自动重连功能）
- ✅ 连接页自动重连控制（用户可关闭自动重连）

**技术方案**：

### 1. 指数退避算法

**实现要点**：
```dart
class XmppDataSourceNative {
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int maxReconnectAttempts = 5;
  static const Duration baseDelay = Duration(seconds: 2);

  void _scheduleReconnect() {
    if (_reconnectAttempts >= maxReconnectAttempts) {
      Logger.warning('⚠️ 已达到最大重连次数，停止自动重连');
      _notifyConnectionFailed('已达到最大重连次数');
      return;
    }

    final delay = Duration(
      seconds: (baseDelay.inSeconds * pow(2, _reconnectAttempts)).toInt(),
    );

    Logger.info('🔄 ${delay.inSeconds}秒后尝试第${_reconnectAttempts + 1}次重连...');

    _reconnectTimer = Timer(delay, () {
      _reconnectAttempts++;
      _attemptReconnect();
    });
  }

  Future<void> _attemptReconnect() async {
    try {
      Logger.info('🔄 尝试重新连接（第$_reconnectAttempts次）...');
      await connect(
        jid: _lastJid,
        password: _lastPassword,
        websocketUrl: _lastWebsocketUrl,
      );
      
      // 重连成功，重置计数器
      _reconnectAttempts = 0;
      _reconnectTimer?.cancel();
      Logger.info('✅ 重连成功');
    } catch (e) {
      Logger.warning('⚠️ 重连失败: $e');
      _scheduleReconnect();
    }
  }
}
```

---

### 2. 连接状态管理

**实现要点**：
```dart
enum ConnectionState {
  disconnected,    // 未连接
  connecting,      // 连接中
  connected,       // 已连接
  reconnecting,    // 重连中
  failed,          // 连接失败
}

class XmppDataSourceNative {
  ConnectionState _connectionState = ConnectionState.disconnected;
  final _connectionStateController = StreamController<ConnectionState>();

  Stream<ConnectionState> get connectionStateStream => 
      _connectionStateController.stream;

  void _updateConnectionState(ConnectionState state) {
    _connectionState = state;
    _connectionStateController.add(state);
  }
}
```

---

### 3. 用户通知

**实现要点**：
```dart
// 在Provider中监听连接状态
void _setupConnectionStateListener() {
  _repository.connectionStateStream.listen((state) {
    switch (state) {
      case ConnectionState.reconnecting:
        // 显示"正在重连..."提示
        _showReconnectingNotification();
        break;
      case ConnectionState.connected:
        // 隐藏重连提示
        _hideReconnectingNotification();
        break;
      case ConnectionState.failed:
        // 显示"连接失败，请检查网络"提示
        _showConnectionFailedNotification();
        break;
    }
  });
}
```

---

### 4. 用户可手动取消

**实现要点**：
```dart
// 提供取消重连的方法
void cancelReconnect() {
  _reconnectTimer?.cancel();
  _reconnectAttempts = 0;
  _updateConnectionState(ConnectionState.disconnected);
  Logger.info('用户取消了自动重连');
}
```

---

### 参考实现

- [xmpp.js reconnection plugin](https://github.com/xmppjs/xmpp.js/tree/main/packages/reconnect)
- [Smack ReconnectionManager](https://github.com/igniterealtime/Smack)

---

## 任务10：添加单元测试

**优先级**：🟢 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前代码无单元测试
- 影响代码质量和重构信心

**目标**：
为核心业务逻辑添加单元测试（目标覆盖率80%）

**优先测试**：

### 1. UseCase层（业务逻辑）

**测试文件**：`test/features/im/domain/usecases/send_message_usecase_test.dart`

**测试用例**：
```dart
group('SendMessageUseCase', () {
  late MockImRepository mockRepository;
  late SendMessageUseCase useCase;

  setUp(() {
    mockRepository = MockImRepository();
    useCase = SendMessageUseCase(repository: mockRepository);
  });

  test('should throw error when message is empty', () async {
    expect(
      () => useCase.execute('user@domain.com', ''),
      throwsA(isA<AppError>()),
    );
  });

  test('should throw error when not connected', () async {
    when(() => mockRepository.isConnected).thenReturn(false);
    
    expect(
      () => useCase.execute('user@domain.com', 'Hello'),
      throwsA(isA<AppError>()),
    );
  });

  test('should send message when valid', () async {
    when(() => mockRepository.isConnected).thenReturn(true);
    when(() => mockRepository.sendMessage(any(), any(), type: any(named: 'type')))
        .thenAnswer((_) async => Future.value());

    await useCase.execute('user@domain.com', 'Hello');

    verify(() => mockRepository.sendMessage('user@domain.com', 'Hello', type: 'chat')).called(1);
  });
});
```

---

### 2. Repository层（数据协调）

**测试文件**：`test/features/im/data/repositories/im_repository_impl_test.dart`

**测试用例**：
- 消息自动持久化
- 本地和远程数据源协调
- 错误处理

---

### 3. Entity层（业务规则）

**测试文件**：`test/features/im/domain/entities/im_message_test.dart`

**测试用例**：
- `isSentByMe`计算逻辑
- `copyWith`方法
- 业务规则验证

---

### 测试框架

**推荐使用**：
- `test`包（Dart官方测试框架）
- `mocktail`包（Mock对象）

**测试结构**：
```
test/
└── features/
    └── im/
        ├── domain/
        │   ├── entities/
        │   └── usecases/
        └── data/
            └── repositories/
```

---

## 任务11：完善联系人头像显示

**优先级**：🟢 P2

**状态**：✅ **已完成**（2025-11-11）

**背景**：
- Contacts表已支持avatar字段
- UI层未实现头像显示功能

**目标**：
实现联系人头像显示（支持默认头像、网络图片、本地缓存）

**已完成功能**：
- ✅ 聊天列表头像显示
- ✅ 联系人详情页头像显示
- ✅ 搜索页面头像显示
- ✅ 默认头像生成（根据用户名首字母）

**技术方案**：
- 使用`cached_network_image`或`image`包加载网络图片
- 实现默认头像（根据用户名首字母生成）
- 本地缓存头像图片

**实现检查清单**：
- [ ] 在`im_chat_list_page.dart`中显示联系人头像
- [ ] 在`im_chat_detail_page.dart`中显示对方头像
- [ ] 实现默认头像生成逻辑
- [ ] 实现头像缓存机制

---

## 任务12：实现联系人搜索

**优先级**：🟢 P2

**状态**：✅ **已完成**（2025-11-11）

**背景**：
- 当前只能通过JID搜索联系人
- 缺少按名称搜索功能

**目标**：
实现联系人搜索功能（按名称、JID搜索）

**已完成功能**：
- ✅ 联系人搜索页面（`im_contact_search_page.dart`）
- ✅ 按名称或JID搜索
- ✅ 关键词高亮显示
- ✅ 实时搜索（debounce优化）

**技术方案**：
- 在联系人列表页面添加搜索框
- 使用数据库模糊查询（LIKE）
- 实时搜索（debounce优化）

**实现检查清单**：
- [ ] 在`im_chat_list_page.dart`添加搜索框
- [ ] 实现`ContactsDao.searchContacts()`方法
- [ ] 实现实时搜索（debounce）
- [ ] 高亮匹配关键词

---

## 任务13：实现置顶会话

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- Conversations表已支持`isPinned`字段
- UI层未实现置顶功能

**目标**：
实现会话置顶功能（置顶会话显示在列表顶部）

**技术方案**：
- 在会话列表中添加置顶/取消置顶操作
- 排序逻辑：先按`isPinned`排序，再按`lastMessageTimestamp`排序
- 更新数据库`isPinned`字段

**实现检查清单**：
- [ ] 在`im_chat_list_page.dart`添加置顶操作（长按菜单）
- [ ] 实现`ConversationsDao.updatePinnedStatus()`方法
- [ ] 更新排序逻辑（置顶优先）
- [ ] 添加置顶图标标识

---

## 任务14：实现消息分组显示

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 当前消息列表没有日期分组
- 用户体验不够友好

**目标**：
实现消息日期分组显示（同一天的消息分组，显示日期分隔线）

**技术方案**：
- 在`im_chat_detail_page.dart`中实现消息分组
- 使用`flutter_chat_ui`的`dateSeparator`功能（如果支持）
- 或自定义实现日期分隔线组件

**实现检查清单**：
- [ ] 检查`flutter_chat_ui`是否支持日期分隔
- [ ] 实现消息分组逻辑（按日期分组）
- [ ] 添加日期分隔线UI组件
- [ ] 优化分组性能（避免重复计算）

---

## 任务15：实现消息引用回复

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 当前不支持引用回复功能
- 这是IM应用的重要交互功能

**目标**：
实现消息引用回复（点击消息后可以引用回复）

**技术方案**：
- 扩展`ImMessage`添加`quotedMessageId`字段
- 在消息气泡中显示被引用的消息预览
- 发送消息时包含引用信息（XEP-0352: Message Threading）

**实现检查清单**：
- [ ] 扩展`ImMessage`实体添加引用字段
- [ ] 更新数据库表结构（添加`quotedMessageId`字段）
- [ ] 实现引用消息UI显示
- [ ] 实现发送引用消息逻辑
- [ ] 解析接收到的引用消息

---

## 任务16：完善消息转发功能

**优先级**：🟢 P2

**状态**：✅ **已完成**（2025-11-11）

**背景**：
- `MessageActionMenu`已实现转发UI
- 但转发功能未完全实现

**目标**：
完善消息转发功能（选择目标会话并转发消息）

**已完成功能**：
- ✅ 转发目标选择页面（`im_forward_target_page.dart`）
- ✅ 单条消息转发（`forwardMessage()`方法）
- ✅ 多条消息批量转发（`forwardMessages()`方法）
- ✅ 转发消息标记（包含转发来源信息）
- ✅ 转发入口集成（聊天详情页长按菜单）
- ✅ 多选模式支持（批量转发）

---

## 任务17：实现消息撤回

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 当前不支持消息撤回功能
- 这是IM应用的常用功能

**目标**：
实现消息撤回（2分钟内可撤回，显示"已撤回"提示）

**技术方案**：
- 使用XEP-0424: Message Retraction协议
- 发送撤回请求（`<retract>`元素）
- 更新本地消息状态为"已撤回"
- 显示"已撤回"提示

**实现检查清单**：
- [ ] 实现发送撤回请求（XEP-0424）
- [ ] 监听撤回消息并更新状态
- [ ] 在消息气泡中显示"已撤回"提示
- [ ] 限制撤回时间（2分钟内）
- [ ] 更新数据库消息状态

---

## 任务18：实现会话内消息搜索

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 全局消息搜索已实现
- 会话内消息搜索未实现

**目标**：
实现会话内消息搜索（在聊天页面内搜索消息）

**技术方案**：
- 在`im_chat_detail_page.dart`添加搜索功能
- 使用`MessagesDao.searchMessagesInConversation()`方法
- 高亮匹配消息并滚动到位置

**实现检查清单**：
- [ ] 在聊天页面添加搜索入口
- [ ] 实现`MessagesDao.searchMessagesInConversation()`方法
- [ ] 实现搜索结果高亮
- [ ] 实现滚动到匹配消息位置

---

## 任务19：实现App图标徽章

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 未读消息数已计算
- App图标未显示未读徽章

**目标**：
实现App图标徽章显示（显示未读消息数）

**技术方案**：
- 使用`flutter_app_badger`或`badges`包
- 监听未读消息数变化
- 更新App图标徽章

**实现检查清单**：
- [ ] 添加`flutter_app_badger`依赖
- [ ] 在`im_provider.dart`中监听未读数变化
- [ ] 实现更新App徽章逻辑
- [ ] 测试各平台（iOS/Android）徽章显示

---

## 任务20：增强搜索功能

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 基础消息搜索已实现
- 缺少按会话/时间筛选功能

**目标**：
增强搜索功能（按会话筛选、按时间范围筛选）

**技术方案**：
- 在`im_search_page.dart`添加筛选UI
- 实现`MessagesDao.searchMessagesWithFilters()`方法
- 支持多条件组合查询

**实现检查清单**：
- [ ] 添加会话选择器（下拉列表）
- [ ] 添加时间范围选择器
- [ ] 实现组合查询逻辑
- [ ] 更新搜索结果展示

---

## 任务21：实现语音消息

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 当前只支持文本消息
- 语音消息是IM应用的基础功能

**目标**：
实现语音消息（录制、发送、播放）

**技术方案**：
- 使用`record`包录制音频
- 使用XEP-0167: Jingle进行语音传输
- 或使用HTTP上传音频文件
- 使用`audioplayers`播放音频

**实现检查清单**：
- [ ] 添加录音功能（`record`包）
- [ ] 实现音频文件上传
- [ ] 扩展`ImMessage`支持音频消息类型
- [ ] 实现音频消息UI显示
- [ ] 实现音频播放功能

---

## 任务22：实现@提及功能

**优先级**：🟢 P2

**状态**：✅ **已完成**（2025-11-11）

**背景**：
- 当前不支持@提及功能
- 群聊中@提及很重要

**目标**：
实现@提及功能（输入@时显示联系人列表，发送时标记被提及用户）

**已完成功能**：
- ✅ @提及联系人选择器（`mention_contact_picker.dart`）
- ✅ @消息发送（包含@标记）
- ✅ @消息解析（接收端解析@提及）
- ⚠️ @提及高亮显示（由于flutter_chat_ui限制，暂缓实现，功能已可用）

**技术方案**：
- 监听输入框@符号
- 显示联系人选择列表
- 在消息中标记被提及的JID
- 接收消息时高亮@提及

**实现检查清单**：
- [ ] 监听输入框@符号（需要解决flutter_chat_ui限制）
- [ ] 实现联系人选择列表
- [ ] 在消息中标记@提及的JID
- [ ] 实现@提及高亮显示
- [ ] 发送@提及通知（如果支持）

---

## 任务23：实现图片消息

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- `flutter_chat_ui`支持`ImageMessage`
- 当前未使用

**目标**：
实现图片消息（选择图片、上传、发送、显示）

**技术方案**：
- 使用`image_picker`选择图片
- 使用HTTP上传图片到服务器
- 使用`flutter_chat_ui`的`ImageMessage`显示
- 支持图片预览和下载

**实现检查清单**：
- [ ] 添加`image_picker`依赖
- [ ] 实现图片选择功能
- [ ] 实现图片上传（HTTP）
- [ ] 扩展`ImMessage`支持图片消息类型
- [ ] 使用`ImageMessage`显示图片
- [ ] 实现图片预览功能

---

## 任务24：实现文件上传

**优先级**：🟢 P2

**状态**：⚠️ **仅选择，未上传**

**背景**：
- `FilePicker`已集成，可以选择文件
- 但文件未上传到服务器

**目标**：
实现文件上传功能（上传文件并发送文件消息）

**技术方案**：
- 使用HTTP上传文件到服务器
- 获取文件URL
- 发送文件消息（包含文件URL和元数据）
- 使用`FileMessage`显示文件

**实现检查清单**：
- [ ] 实现文件上传逻辑（HTTP）
- [ ] 扩展`ImMessage`支持文件消息类型
- [ ] 使用`FileMessage`显示文件
- [ ] 实现文件下载功能
- [ ] 显示文件大小和类型

---

## 任务25：实现数据迁移策略

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 数据库版本号为1，无迁移策略
- 未来表结构变更需要迁移支持

**目标**：
实现Drift数据库迁移策略（支持版本升级）

**技术方案**：
- 使用Drift的`MigrationStrategy`
- 实现`onUpgrade`方法处理版本升级
- 为每个版本编写迁移脚本

**实现检查清单**：
- [ ] 设计数据库版本管理策略
- [ ] 实现`onUpgrade`方法
- [ ] 编写v1到v2迁移脚本（示例）
- [ ] 测试迁移流程
- [ ] 文档化迁移流程

---

## 任务26：实现多设备登录

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- XMPP支持多设备登录（通过resource区分）
- 当前未实现多设备管理

**目标**：
实现多设备登录（支持同时在线，设备管理）

**技术方案**：
- 使用不同的resource标识不同设备
- 实现设备列表管理
- 支持远程登出设备

**实现检查清单**：
- [ ] 实现多resource连接
- [ ] 实现设备列表获取
- [ ] 实现设备管理UI
- [ ] 实现远程登出功能

---

## 任务27：实现会话分组显示

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 会话列表未分组
- 大量会话时不易查找

**目标**：
实现会话分组显示（按时间、类型分组）

**技术方案**：
- 在`im_chat_list_page.dart`实现分组逻辑
- 按时间分组（今天、昨天、本周、更早）
- 或按类型分组（单聊、群聊）

**实现检查清单**：
- [ ] 实现会话分组逻辑
- [ ] 添加分组标题UI
- [ ] 实现分组展开/折叠
- [ ] 优化分组性能

---

## 任务28：实现多选消息

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前只能单条消息操作
- 批量操作需要多选功能

**目标**：
实现多选消息功能（批量删除、转发）

**技术方案**：
- 在`im_chat_detail_page.dart`添加多选模式
- 实现消息多选UI（复选框）
- 实现批量操作（删除、转发）

**实现检查清单**：
- [ ] 实现多选模式切换
- [ ] 添加消息复选框UI
- [ ] 实现批量删除功能
- [ ] 实现批量转发功能

---

## 任务29：实现相对时间显示

**优先级**：🟡 P3

**状态**：⚠️ **有方法，未使用**

**背景**：
- `time_formatter.dart`已有相对时间方法
- 但未在UI中使用

**目标**：
实现相对时间显示（"几分钟前"、"刚刚"等）

**技术方案**：
- 在消息气泡中使用相对时间
- 定时更新相对时间显示

**实现检查清单**：
- [ ] 在消息气泡中使用相对时间
- [ ] 实现定时更新机制
- [ ] 优化性能（避免频繁更新）

---

## 任务30：实现草稿保存

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- Conversations表已支持`draft`字段
- 但未实现草稿保存功能

**目标**：
实现草稿保存（自动保存输入内容，恢复草稿）

**技术方案**：
- 监听输入框内容变化（需要解决flutter_chat_ui限制）
- 定时保存草稿到数据库
- 进入会话时恢复草稿

**实现检查清单**：
- [ ] 实现草稿自动保存（需要解决flutter_chat_ui限制）
- [ ] 实现草稿恢复逻辑
- [ ] 在输入框显示草稿提示
- [ ] 实现清除草稿功能

---

## 任务31：实现输入状态提示

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前无法知道对方是否正在输入
- 这是IM应用的增强功能

**目标**：
实现输入状态提示（显示"对方正在输入..."）

**技术方案**：
- 使用XEP-0085: Chat State Notifications
- 监听输入框变化，发送"composing"状态
- 接收并显示对方的输入状态

**实现检查清单**：
- [ ] 实现发送输入状态（XEP-0085）
- [ ] 监听并显示对方输入状态
- [ ] 实现输入状态UI显示
- [ ] 优化性能（debounce发送）

---

## 任务32：实现视频消息

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前不支持视频消息
- 视频消息是富媒体功能

**目标**：
实现视频消息（选择视频、上传、发送、播放）

**技术方案**：
- 使用`image_picker`选择视频
- 使用HTTP上传视频文件
- 使用`video_player`播放视频
- 显示视频缩略图

**实现检查清单**：
- [ ] 实现视频选择功能
- [ ] 实现视频上传
- [ ] 扩展`ImMessage`支持视频消息类型
- [ ] 实现视频消息UI显示
- [ ] 实现视频播放功能

---

## 任务33：实现位置消息

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前不支持位置分享
- 位置消息是常用功能

**目标**：
实现位置消息（选择位置、发送、显示地图）

**技术方案**：
- 使用`geolocator`获取位置
- 使用`google_maps_flutter`显示地图
- 发送位置坐标和地址

**实现检查清单**：
- [ ] 实现位置获取功能
- [ ] 实现位置选择UI
- [ ] 扩展`ImMessage`支持位置消息类型
- [ ] 实现位置消息UI显示（地图）
- [ ] 实现位置导航功能

---

## 任务34：实现联系人分享

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前不支持分享联系人
- 这是IM应用的增强功能

**目标**：
实现联系人分享（选择联系人、发送联系人信息）

**技术方案**：
- 选择要分享的联系人
- 发送联系人JID和基本信息
- 接收方显示联系人卡片

**实现检查清单**：
- [ ] 实现联系人选择功能
- [ ] 扩展`ImMessage`支持联系人消息类型
- [ ] 实现联系人消息UI显示
- [ ] 实现添加联系人快捷操作

---

## 任务35：实现群聊功能

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前只支持单聊
- 群聊是IM应用的重要功能

**目标**：
实现群聊功能（创建群、加入群、群消息、群管理）

**技术方案**：
- 使用XEP-0045: Multi-User Chat (MUC)
- 实现MUC协议支持
- 实现群聊UI

**实现检查清单**：
- [ ] 实现MUC协议支持（创建群、加入群）
- [ ] 实现群消息收发
- [ ] 实现群成员列表
- [ ] 实现群设置功能
- [ ] 实现群管理功能（管理员权限）

---

## 任务36：实现端到端加密

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前消息未加密
- 端到端加密提供更高安全性

**目标**：
实现端到端加密（使用OMEMO协议）

**技术方案**：
- 使用XEP-0384: OMEMO Encryption
- 实现密钥交换和管理
- 实现消息加密/解密

**实现检查清单**：
- [ ] 实现OMEMO协议支持
- [ ] 实现密钥管理
- [ ] 实现消息加密/解密
- [ ] 实现设备验证

---

## 任务37：实现主题切换

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前只支持浅色主题
- 深色模式是用户体验优化

**目标**：
实现主题切换（深色模式、浅色模式、跟随系统）

**技术方案**：
- 使用Flutter的`ThemeData`
- 实现主题切换逻辑
- 保存用户主题偏好

**实现检查清单**：
- [ ] 实现深色主题配置
- [ ] 实现主题切换逻辑
- [ ] 实现跟随系统主题
- [ ] 保存主题偏好到本地存储

---

## 任务38：实现免打扰模式

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- Conversations表已支持`isMuted`字段
- 但未实现免打扰功能

**目标**：
实现免打扰模式（静音会话、不显示通知）

**技术方案**：
- 在会话设置中添加免打扰选项
- 更新数据库`isMuted`字段
- 通知系统忽略免打扰会话

**实现检查清单**：
- [ ] 实现免打扰设置UI
- [ ] 实现免打扰逻辑（不显示通知）
- [ ] 更新数据库`isMuted`字段
- [ ] 在会话列表中显示免打扰图标

---

## 任务39：实现搜索历史

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前搜索无历史记录
- 搜索历史提升用户体验

**目标**：
实现搜索历史（保存最近搜索关键词）

**技术方案**：
- 创建搜索历史表
- 保存搜索关键词
- 显示搜索历史列表

**实现检查清单**：
- [ ] 创建搜索历史数据库表
- [ ] 实现搜索历史保存
- [ ] 实现搜索历史显示
- [ ] 实现清除搜索历史

---

## 任务40：实现按类型筛选

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 搜索功能不支持按类型筛选
- 按类型筛选提升搜索效率

**目标**：
实现按类型筛选（文本、图片、文件、语音等）

**技术方案**：
- 在搜索页面添加类型筛选器
- 扩展`MessagesDao`支持类型筛选
- 更新搜索结果

**实现检查清单**：
- [ ] 添加消息类型筛选UI
- [ ] 实现类型筛选查询逻辑
- [ ] 更新搜索结果展示

---

## 任务41：细化错误类型

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前使用通用Exception
- 错误类型不够细化

**目标**：
细化错误类型（自定义错误类、错误码体系）

**技术方案**：
- 创建自定义错误类型（`XmppConnectionError`、`XmppAuthError`等）
- 实现错误码体系
- 统一错误处理

**实现检查清单**：
- [ ] 创建自定义错误类型
- [ ] 实现错误码体系
- [ ] 更新错误处理逻辑
- [ ] 更新错误提示UI

---

## 任务42：实现性能监控

**优先级**：🟡 P3

**状态**：⏸️ **待实现**

**背景**：
- 当前无性能监控
- 性能监控帮助优化

**目标**：
实现性能监控（消息发送性能、数据库操作性能）

**技术方案**：
- 使用`flutter_performance`或自定义监控
- 记录关键操作耗时
- 生成性能报告

**实现检查清单**：
- [ ] 实现性能监控框架
- [ ] 记录消息发送耗时
- [ ] 记录数据库操作耗时
- [ ] 实现性能报告生成

---

## 任务43：实现联系人信息页

**优先级**：🟢 P2

**状态**：⏸️ **待实现**

**背景**：
- 当前没有专门的联系人信息页面
- 聊天详情页的AppBar只显示联系人名称和在线状态
- 无法查看联系人的详细信息（头像、JID、订阅关系、分组等）

**目标**：
实现联系人信息页面，展示联系人的详细信息和相关操作

**功能需求**：
1. **基本信息展示**：
   - 联系人头像（支持默认头像）
   - 联系人名称
   - JID（完整地址）
   - 在线状态（Presence）

2. **详细信息**：
   - 订阅关系（subscription）：both/to/from/none
   - 所属分组（groups）
   - 备注信息（如果有）

3. **操作功能**：
   - 发送消息（跳转到聊天页面）
   - 删除联系人（从roster中移除）
   - 编辑备注（如果有）
   - 查看聊天记录

**技术方案**：
- 创建新页面：`im_contact_detail_page.dart`
- 在聊天详情页的AppBar添加点击事件，跳转到联系人信息页
- 在联系人列表页添加长按菜单，支持查看联系人信息
- 使用`ImContact`实体获取联系人信息
- 从`ImProvider`获取在线状态（Presence）

**实现检查清单**：
- [x] 创建`im_contact_detail_page.dart`页面 ✅
- [x] 实现联系人基本信息展示（头像、名称、JID）✅
- [x] 实现在线状态显示 ✅
- [x] 实现订阅关系显示 ✅
- [x] 实现分组信息显示 ✅
- [x] 实现"发送消息"按钮（跳转到聊天页面）✅
- [x] 实现"删除联系人"功能 ✅
- [x] 在聊天详情页AppBar添加点击事件 ✅
- [ ] 在联系人列表页添加长按菜单入口（待实现，P2）
- [x] 添加路由配置 ✅

**当前状态**：✅ UI已完成，部分功能待完善
- ✅ 基础UI和核心功能已完成
- ⚠️ 编辑备注功能（UI待实现）
- ⚠️ 更多操作菜单（待实现）

**UI设计参考**：
- 类似微信的联系人详情页
- 顶部显示大头像和名称
- 中间显示详细信息列表
- 底部显示操作按钮

---

## 📚 相关文档

- [COMPLETED_FEATURES.md](./COMPLETED_FEATURES.md) - 已完成功能清单 ⭐
- [IM_FEATURE_BENCHMARK.md](./IM_FEATURE_BENCHMARK.md) - 完整功能清单和行业对比
- [实现经验文档](../implementation/experience/README.md) - 按功能分类的实现经验文档 ⭐
- [CODE_STRUCTURE.md](../design/CODE_STRUCTURE.md) - 代码结构

---

**维护者**: 项目团队  
**最后更新**: 2025-11-11

