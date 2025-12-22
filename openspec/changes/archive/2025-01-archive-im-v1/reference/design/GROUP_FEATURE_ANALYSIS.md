# 群组(MUC)功能技术分析与开发规划

**分析日期**: 2025-01-15
**版本**: v1.0

---

## 概述

本文档分析 IM 模块中群组(Multi-User Chat)功能的现有支持度，并提供完整的技术方案和开发路径规划。

---

## 1. 现有支持度评估

### 1.1 已实现 ✅ (约30%)

| 模块 | 实现内容 | 文件位置 |
|------|----------|----------|
| **Domain实体** | `ImGroup`、`GroupMember`、`GroupRole` 定义完整 | `domain/entities/im_group.dart:67-165` |
| **XMPP Native** | 加入/离开/创建群组基础操作 | `data/datasources/xmpp_datasource_native.dart:1750-1868` |
| **XMPP Web** | 加入/离开/创建群组基础操作 | `data/datasources/xmpp_datasource_web.dart:2458-2622` |
| **Repository接口** | 完整的群组操作接口定义 | `domain/repositories/im_repository.dart:174-203` |
| **Repository实现** | 基本代理实现 | `data/repositories/im_repository_impl.dart:773-836` |
| **Provider方法** | `joinGroup`、`leaveGroup`、`createGroup`、`getJoinedGroups` | `presentation/providers/im_provider.dart:2110-2177` |
| **UI页面框架** | 创建群聊页、群详情页、成员列表页UI框架 | `presentation/pages/im_create_group_page.dart`<br>`presentation/pages/im_group_detail_page.dart`<br>`presentation/pages/im_group_members_page.dart` |
| **消息实体** | 支持 `type='groupchat'`，群组消息判断方法 | `domain/entities/im_message.dart:51,149-164` |
| **内存缓存** | `_joinedGroups`、`_groupCache` 映射 | `xmpp_datasource_native.dart:47-48` |

### 1.2 部分实现 ⚠️ (约20%)

| 模块 | 实现内容 | 缺失部分 | 文件位置 |
|------|----------|----------|----------|
| **会话列表** | 能显示群组会话 | 无单聊/群聊视觉区分 | `presentation/pages/im_chat_list_page.dart` |
| **群组主题** | 有TODO注释 | 未实现设置逻辑 | `xmpp_datasource_native.dart:1830` |
| **群组消息** | 支持groupchat类型 | 无发送者昵称显示 | `im_message.dart:62` |
| **成员列表** | 返回内存缓存 | 无服务器查询 | `xmpp_datasource_native.dart:1843-1868` |

### 1.3 完全缺失 ❌ (约50%)

| 模块 | 缺失内容 | 影响 |
|------|----------|------|
| **数据库层** | 无Groups表、GroupMembers表、GroupsDAO | 群组信息无法持久化，重启丢失 |
| **状态管理** | ImState无群组状态字段 | UI无法响应群组状态变化 |
| **UI业务逻辑** | 所有群组页面业务逻辑为TODO | 页面无法正常使用 |
| **实时更新** | 无presence监听、成员状态同步 | 无法感知成员上下线 |
| **群组发现** | 无disco#items查询 | 无法搜索公开群组 |
| **群组邀请** | 无XEP-0249支持 | 无法发送/接收邀请 |
| **群组配置** | 无房间配置表单 | 无法设置权限、主题等 |
| **whixp MUC插件** | 库无原生MUC支持 | 需手动构建XML stanza |

---

## 2. 关键阻塞问题

### 2.1 whixp库无MUC插件

**现状**:
- whixp有22个插件（mam、disco、sm等），但无MUC插件
- 路径: `/whixp/lib/src/plugins/`

**影响**:
- 必须手动构建XMPP stanza
- 无类型安全
- 代码维护成本高

**解决方案**:
```dart
// 封装MUC操作辅助类
class MucHelper {
  static String buildJoinPresence(String roomJid, String nickname) {
    return '''
    <presence to='$roomJid/$nickname'>
      <x xmlns='http://jabber.org/protocol/muc'/>
    </presence>
    ''';
  }
}
```

### 2.2 无数据持久化

**现状**:
- 群组信息仅存在于内存 `_joinedGroups` Map
- 应用重启后所有群组数据丢失

**影响**:
- 用户体验差
- 无法离线查看群组信息
- 无法追溯群组历史

### 2.3 UI与业务层断开

**现状**:
```dart
// im_create_group_page.dart:46-69
Future<void> _createGroup() async {
  // TODO: 调用创建群组逻辑
  // 1. 验证输入
  // 2. 调用 ImNotifier.createGroup()
  // 3. 显示结果
}
```

**影响**:
- 页面无法正常使用
- 所有交互都是空操作

---

## 3. 技术架构设计

### 3.1 整体架构

```
┌─────────────────────────────────────────────────┐
│                    UI 层                         │
│  ┌────────────┐  ┌────────────┐  ┌──────────┐  │
│  │ GroupList  │  │ GroupChat  │  │ GroupInfo│  │
│  │   Page     │  │DetailPage  │  │   Page   │  │
│  └────────────┘  └────────────┘  └──────────┘  │
└─────────────────────┬───────────────────────────┘
                      │
┌─────────────────────▼───────────────────────────┐
│              Provider 层 (Riverpod)             │
│  ┌────────────────────────────────────────┐     │
│  │ ImNotifier + GroupState in ImState     │     │
│  └────────────────────────────────────────┘     │
└─────────────────────┬───────────────────────────┘
                      │
┌─────────────────────▼───────────────────────────┐
│                Repository 层                     │
│  ┌────────────────────────────────────────┐     │
│  │ ImRepositoryImpl (群组持久化逻辑)       │     │
│  └────────────────────────────────────────┘     │
└───────┬─────────────────────────────┬───────────┘
        │                             │
┌───────▼───────┐           ┌─────────▼─────────┐
│  XMPP层       │           │    Database层      │
│ (whixp/strophe)│           │   (Drift ORM)     │
└───────────────┘           └───────────────────┘
```

### 3.2 数据库表设计

#### Groups表 - 群组基本信息

```dart
// lib/features/im/data/database/tables.dart

class Groups extends Table {
  // 主键：群组JID（如 room@conference.example.com）
  TextColumn get jid => text()();

  // 群组名称
  TextColumn get name => text()();

  // 群组描述
  TextColumn get description => text().nullable()();

  // 群组主题（可动态变更）
  TextColumn get subject => text().nullable()();

  // 我在群组中的昵称
  TextColumn get myNickname => text().nullable()();

  // 我在群组中的角色：owner, admin, member, visitor
  IntColumn get myRole => intEnum<GroupRole>().nullable()();

  // 是否已加入
  BoolColumn get isJoined => boolean().withDefault(const Constant(false))();

  // 群组创建时间
  DateTimeColumn get createdAt => dateTime().nullable()();

  // 最后活跃时间（最后一条消息）
  DateTimeColumn get lastActiveAt => dateTime().nullable()();

  // 本地同步时间
  DateTimeColumn get syncedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {jid};
}
```

#### GroupMembers表 - 群组成员

```dart
class GroupMembers extends Table {
  // 所属群组JID
  TextColumn get groupJid => text()();

  // 成员JID
  TextColumn get memberJid => text()();

  // 成员在群组中的昵称
  TextColumn get nickname => text()();

  // 成员角色
  IntColumn get role => intEnum<GroupRole>()();

  // 是否在线
  BoolColumn get isOnline => boolean().withDefault(const Constant(false))();

  // 加入时间
  DateTimeColumn get joinedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {groupJid, memberJid};
}
```

### 3.3 Provider状态扩展

```dart
// lib/features/im/presentation/state/im_state.dart

@freezed
class ImState with _$ImState {
  const factory ImState({
    required ConnectionState connection,
    required MessageState messages,
    required ContactState contacts,
    required PresenceState presences,
    required Map<String, ChatState> chatStates,

    // ✅ 新增群组状态
    required GroupsState groups,
  }) = _ImState;
}

@freezed
class GroupsState with _$GroupsState {
  const factory GroupsState({
    // 已加入的群组列表
    @Default([]) List<ImGroup> joinedGroups,

    // 群组成员映射：groupJid -> List<GroupMember>
    @Default({}) Map<String, List<GroupMember>> groupMembers,

    // 待处理的群组邀请
    @Default([]) List<GroupInvitation> pendingInvitations,

    // 加载状态
    @Default(false) bool isLoading,

    // 错误信息
    String? error,
  }) = _GroupsState;
}

// 群组邀请实体（Domain Entity）
// 注意：已实现为简单的不可变类，而非 Freezed
class GroupInvitation {
  const GroupInvitation({
    required this.roomJid,
    required this.inviterJid,
    this.reason,
    this.password,
  });

  final String roomJid;       // 群组JID
  final String inviterJid;    // 邀请者JID
  final String? reason;       // 邀请原因
  final String? password;     // 群组密码（如有）
}
```

---

## 4. 开发路径规划

### Phase 1: 数据基础层（2-3天）

**目标**: 建立群组数据持久化能力

#### Day 1: 数据库表创建

**任务清单**:
- [ ] 在 `tables.dart` 添加 Groups 表定义
- [ ] 在 `tables.dart` 添加 GroupMembers 表定义
- [ ] 运行 `dart run build_runner build` 生成代码
- [ ] 创建数据库迁移脚本
- [ ] 测试表创建

**关键文件**:
- `lib/features/im/data/database/tables.dart`
- `lib/features/im/data/database/im_database.dart`

#### Day 2: DAO层实现

**任务清单**:
- [ ] 创建 `groups_dao.dart`
- [ ] 实现群组CRUD操作
- [ ] 实现成员查询方法
- [ ] 实现批量操作（同步）
- [ ] 添加单元测试

**核心方法**:
```dart
abstract class GroupsDao {
  // 群组操作
  Future<void> insertGroup(GroupsCompanion group);
  Future<void> updateGroup(GroupsCompanion group);
  Future<void> deleteGroup(String jid);
  Future<GroupData?> getGroup(String jid);
  Future<List<GroupData>> getJoinedGroups();
  Stream<List<GroupData>> watchJoinedGroups();

  // 成员操作
  Future<void> insertMembers(List<GroupMembersCompanion> members);
  Future<void> updateMember(GroupMembersCompanion member);
  Future<void> deleteMember(String groupJid, String memberJid);
  Future<List<GroupMemberData>> getGroupMembers(String groupJid);
  Stream<List<GroupMemberData>> watchGroupMembers(String groupJid);
}
```

#### Day 3: Repository层集成

**任务清单**:
- [ ] `ImRepositoryImpl` 注入 GroupsDao
- [ ] `joinGroup` 方法添加数据库写入
- [ ] `createGroup` 方法添加数据库写入
- [ ] `leaveGroup` 方法更新数据库状态
- [ ] `getJoinedGroups` 从数据库读取
- [ ] 添加数据模型转换器

**验收标准**:
- 群组数据可持久化到SQLite
- 应用重启后群组数据不丢失
- 能正确读取历史群组信息

---

### Phase 2: 状态管理集成（2天）

**目标**: 将群组状态纳入Riverpod管理

#### Day 1: ImState扩展

**任务清单**:
- [ ] 定义 `GroupsState` freezed类
- [ ] 在 `ImState` 添加 groups 字段
- [ ] 更新 `ImState.initial()` 工厂方法
- [ ] 运行 `dart run build_runner build`
- [ ] 处理编译错误

**关键修改**:
```dart
// im_state.dart
factory ImState.initial() => ImState(
  connection: ConnectionState.initial(),
  messages: MessageState.initial(),
  contacts: ContactState.initial(),
  presences: PresenceState.initial(),
  chatStates: {},
  groups: const GroupsState(), // 新增
);
```

#### Day 2: ImNotifier群组方法完善

**任务清单**:
- [ ] 完善 `joinGroup` - 更新 `state.groups`
- [ ] 完善 `createGroup` - 创建后加入列表
- [ ] 完善 `leaveGroup` - 从列表移除
- [ ] 添加 `loadJoinedGroups` - 初始化时加载
- [ ] 监听 `groupStream` 更新状态
- [ ] 添加群组专用Providers

**新增Providers**:
```dart
// 已加入群组列表
final joinedGroupsProvider = Provider<List<ImGroup>>((ref) {
  return ref.watch(imProvider).groups.joinedGroups;
});

// 指定群组的成员列表
final groupMembersProvider = Provider.family<List<GroupMember>, String>((ref, groupJid) {
  return ref.watch(imProvider).groups.groupMembers[groupJid] ?? [];
});

// 群组加载状态
final groupsLoadingProvider = Provider<bool>((ref) {
  return ref.watch(imProvider).groups.isLoading;
});
```

**验收标准**:
- Provider能正确反映群组状态变化
- UI可通过 `ref.watch` 获取群组数据
- 状态更新能触发UI重建

---

### Phase 3: UI业务逻辑集成（3-4天）

**目标**: 连接UI页面与业务逻辑

#### Day 1: 会话列表增强

**任务清单**:
- [ ] 区分单聊/群聊图标（单人 vs 多人图标）
- [ ] 群组显示群名而非JID
- [ ] 添加"创建群聊"FloatingActionButton
- [ ] 群聊显示最后消息发送者昵称
- [ ] 群聊显示成员数量

**UI修改**:
```dart
// im_chat_list_page.dart
Widget _buildConversationItem(Conversation conv) {
  final isGroup = conv.jid.contains('@conference.');

  return ListTile(
    leading: CircleAvatar(
      child: Icon(isGroup ? Icons.group : Icons.person),
    ),
    title: Text(isGroup ? conv.groupName : conv.contactName),
    subtitle: Text(
      isGroup
        ? '${conv.lastSenderNickname}: ${conv.lastMessage}'
        : conv.lastMessage,
    ),
    trailing: isGroup
      ? Text('${conv.memberCount}人')
      : Text(conv.lastMessageTime),
  );
}
```

#### Day 2: 创建群聊页面集成

**任务清单**:
- [ ] 验证群组名称（非空、长度限制）
- [ ] 调用 `ref.read(imProvider.notifier).createGroup()`
- [ ] 显示加载状态
- [ ] 错误处理和提示
- [ ] 创建成功后跳转到群聊页面
- [ ] 可选：选择初始成员

**核心实现**:
```dart
// im_create_group_page.dart
Future<void> _createGroup() async {
  if (!_formKey.currentState!.validate()) return;

  setState(() => _isLoading = true);

  try {
    final roomJid = await ref.read(imProvider.notifier).createGroup(
      _nameController.text.trim(),
      _myNicknameController.text.trim(),
      subject: _descriptionController.text.trim(),
    );

    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ImChatDetailPage(
            contact: ImContact(jid: roomJid, name: _nameController.text),
            isGroupChat: true,
          ),
        ),
      );
    }
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('创建群组失败: $e')),
    );
  } finally {
    if (mounted) setState(() => _isLoading = false);
  }
}
```

#### Day 3: 群聊详情页面

**任务清单**:
- [ ] 判断是否为群聊 `isGroupChat` 参数
- [ ] 消息发送使用 `type='groupchat'`
- [ ] 显示发送者昵称（非自己的消息）
- [ ] 顶部显示群组名称和成员数
- [ ] 添加群组信息入口按钮
- [ ] 加载群组历史消息

**消息显示修改**:
```dart
// 群聊消息气泡
Widget _buildGroupMessage(ImMessage message) {
  final isMine = message.isSentByMe;

  return Column(
    crossAxisAlignment: isMine
      ? CrossAxisAlignment.end
      : CrossAxisAlignment.start,
    children: [
      // 显示发送者昵称（非自己的消息）
      if (!isMine && message.senderNickname != null)
        Padding(
          padding: const EdgeInsets.only(left: 12, bottom: 4),
          child: Text(
            message.senderNickname!,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      // 消息气泡
      MessageBubble(message: message),
    ],
  );
}
```

#### Day 4: 群组详情/成员页面

**任务清单**:
- [ ] 加载真实群组数据
- [ ] 显示群组基本信息（名称、描述、主题）
- [ ] 成员列表展示（头像、昵称、角色、在线状态）
- [ ] 退出群组功能
- [ ] 群主：解散群组功能
- [ ] 管理员：移除成员功能（可选）

**验收标准**:
- 能创建群组并进入聊天
- 群聊消息显示发送者昵称
- 能查看群成员列表
- 能正常退出群组

---

### Phase 4: 高级功能（4-5天）

**目标**: 实现完整的群组体验

#### Day 1-2: 实时成员更新

**任务清单**:
- [ ] 监听群组presence变化
- [ ] 解析成员上线/下线事件
- [ ] 更新成员在线状态
- [ ] 可选：显示成员加入/离开通知
- [ ] 处理角色变更事件

**Presence监听**:
```dart
// xmpp_datasource_native.dart
void _handleGroupPresence(Presence presence) {
  final from = presence.from.toString();
  if (!from.contains('@conference.')) return;

  final parts = from.split('/');
  final roomJid = parts[0];
  final nickname = parts.length > 1 ? parts[1] : '';

  if (presence.type == 'unavailable') {
    // 成员离开
    _groupMembers[roomJid]?.removeWhere((m) => m.nickname == nickname);
  } else {
    // 成员加入或状态更新
    _updateMemberStatus(roomJid, nickname, presence);
  }

  _groupStreamController.add(/* 更新后的群组 */);
}
```

#### Day 2-3: 群组发现

**任务清单**:
- [ ] 实现 disco#items 查询conference服务
- [ ] 解析返回的群组列表
- [ ] 创建群组发现页面
- [ ] 显示公开群组信息
- [ ] 支持加入公开群组
- [ ] 可选：搜索过滤

**Disco查询**:
```xml
<!-- 查询conference服务上的房间列表 -->
<iq type='get' to='conference.example.com'>
  <query xmlns='http://jabber.org/protocol/disco#items'/>
</iq>

<!-- 响应 -->
<iq type='result'>
  <query xmlns='http://jabber.org/protocol/disco#items'>
    <item jid='room1@conference.example.com' name='Room 1'/>
    <item jid='room2@conference.example.com' name='Room 2'/>
  </query>
</iq>
```

#### Day 3-4: 群组邀请

**任务清单**:
- [ ] 发送邀请 (XEP-0249 Direct MUC Invitation)
- [ ] 接收邀请监听
- [ ] 邀请通知UI
- [ ] 接受/拒绝邀请处理
- [ ] 邀请历史记录

**邀请消息格式**:
```xml
<message to='user@example.com'>
  <x xmlns='jabber:x:conference'
     jid='room@conference.example.com'
     reason='Join our discussion!'/>
</message>
```

#### Day 4-5: 群组配置

**任务清单**:
- [ ] 修改群组主题
- [ ] 设置群组描述
- [ ] 权限管理UI（需服务器支持）
- [ ] 群组公开/私密设置
- [ ] 成员数量限制

**验收标准**:
- 能实时看到成员状态变化
- 能发现和搜索公开群组
- 能发送和处理群组邀请
- 能修改群组配置（有权限时）

---

## 5. 最小可行产品(MVP)路径

如果需要快速交付，建议优先实现以下核心功能：

### MVP范围（4-5天）

1. **数据库持久化** (1天)
   - Groups表 + GroupsDao
   - 必须实现，否则数据会丢失

2. **创建群聊功能** (0.5天)
   - 连接UI到Provider
   - 用户入口

3. **群聊消息收发** (1天)
   - `type='groupchat'`
   - 显示发送者昵称
   - 核心功能

4. **基本UI集成** (1-1.5天)
   - 会话列表区分单聊/群聊
   - 群组详情页显示基本信息

5. **退出群组** (0.5天)
   - 完整用户流程

### MVP排除功能

- 实时成员更新
- 群组发现
- 群组邀请
- 高级配置

---

## 6. 技术风险与缓解措施

| 风险 | 影响 | 缓解措施 |
|------|------|----------|
| whixp无MUC插件 | 需手动构建XML，无类型安全 | 封装MUC辅助类，统一管理XML构建 |
| 服务器兼容性 | 不同服务器MUC实现可能有差异 | 针对主流服务器（ejabberd、Prosody）测试 |
| 消息同步 | 群组MAM查询需要额外实现 | 先实现基本同步，MAM作为Phase 4 |
| 状态一致性 | Provider状态与数据库可能不同步 | 使用Stream监听，确保单一数据源 |
| 性能问题 | 大群组成员列表可能卡顿 | 分页加载，虚拟列表 |

---

## 7. 测试策略

### 单元测试
- GroupsDao CRUD操作
- 数据模型转换器
- MUC辅助类XML构建

### 集成测试
- Repository层数据流
- Provider状态更新
- 数据库持久化验证

### 端到端测试
- 创建群组完整流程
- 群聊消息收发
- 成员管理操作

### 手动测试清单
- [ ] 创建群组并进入聊天
- [ ] 发送群组消息
- [ ] 接收群组消息（显示昵称）
- [ ] 查看群组成员列表
- [ ] 退出群组
- [ ] 应用重启后群组数据保留
- [ ] 会话列表正确显示群聊

---

## 8. 参考资源

### XMPP规范
- [XEP-0045: Multi-User Chat](https://xmpp.org/extensions/xep-0045.html)
- [XEP-0249: Direct MUC Invitations](https://xmpp.org/extensions/xep-0249.html)
- [XEP-0030: Service Discovery](https://xmpp.org/extensions/xep-0030.html)

### 项目文件
- Domain实体: `lib/features/im/domain/entities/im_group.dart`
- XMPP实现: `lib/features/im/data/datasources/xmpp_datasource_native.dart`
- Repository接口: `lib/features/im/domain/repositories/im_repository.dart`
- Provider: `lib/features/im/presentation/providers/im_provider.dart`
- 测试报告: `test/XEP_TEST_SUITE_SUMMARY.md`

---

## 9. 变更日志

| 日期 | 版本 | 变更内容 |
|------|------|----------|
| 2025-01-15 | v1.0 | 初始分析报告 |

---

**文档维护者**: Claude Code
**最后更新**: 2025-01-15
