# Block 08: 群聊管理 (XEP-0045)

> 对比 Conversations、whixp、arise_edx 的 Multi-User Chat (MUC) 群聊实现

---

## 1. 功能概述

**XEP-0045 Multi-User Chat** 定义了 XMPP 群聊的核心功能：

| 功能类别 | 说明 |
|----------|------|
| **房间管理** | 创建、加入、离开、销毁房间 |
| **成员管理** | 邀请、踢人、封禁、修改角色 |
| **权限系统** | Affiliation (长期) + Role (会话) 双层权限 |
| **房间配置** | 密码、是否公开、历史消息策略等 |
| **状态通知** | 成员加入/离开/踢出/昵称变更等事件 |

### 1.1 权限模型

**Affiliation（长期身份）**:
| 级别 | 说明 | 权限 |
|------|------|------|
| `owner` | 群主 | 所有权限，可销毁房间 |
| `admin` | 管理员 | 管理成员，修改配置 |
| `member` | 成员 | 可加入 members-only 房间 |
| `none` | 无身份 | 普通访客 |
| `outcast` | 被封禁 | 无法进入房间 |

**Role（会话角色）**:
| 级别 | 说明 | 权限 |
|------|------|------|
| `moderator` | 主持人 | 可踢人、禁言 |
| `participant` | 参与者 | 可发言 |
| `visitor` | 访客 | 只能旁听 |
| `none` | 无角色 | 不在房间中 |

---

## 2. 三方实现对比

### 2.1 Conversations - 完整企业级实现

**文件**: `xmpp/manager/MultiUserChatManager.java` (213 行)

```java
public class MultiUserChatManager extends AbstractManager {

    // 加入房间
    public void join(Jid room, String nick, String password, HistoryRequest historyRequest) {
        final var presence = new Presence();
        presence.setTo(room.withResource(nick));

        final var x = new XMucPresence();
        if (password != null) {
            x.setPassword(password);
        }
        if (historyRequest != null) {
            x.setHistory(historyRequest.toElement());
        }
        presence.addExtension(x);

        this.connection.sendPresencePacket(presence);
    }

    // 离开房间
    public void leave(Jid room, String nick) {
        final var presence = new Presence(Presence.Type.UNAVAILABLE);
        presence.setTo(room.withResource(nick));
        this.connection.sendPresencePacket(presence);
    }

    // 销毁房间
    public void destroy(Jid room) {
        final var iq = new Iq(Iq.Type.SET);
        iq.setTo(room);
        // <query xmlns='http://jabber.org/protocol/muc#owner'>
        //   <destroy/>
        // </query>
        iq.addExtension(new MucOwnerQuery(new Destroy()));
        this.connection.sendIqPacket(iq);
    }

    // 踢出成员
    public void kick(Jid room, String nick, String reason) {
        final var query = new MucAdminQuery();
        query.addItem(new Item(nick, Item.Role.NONE, reason));

        final var iq = new Iq(Iq.Type.SET);
        iq.setTo(room);
        iq.addExtension(query);
        this.connection.sendIqPacket(iq);
    }

    // 封禁成员
    public void ban(Jid room, Jid user, String reason) {
        final var query = new MucAdminQuery();
        query.addItem(new Item(user, Item.Affiliation.OUTCAST, reason));
        // 发送 IQ
    }

    // 修改 affiliation
    public void setAffiliation(Jid room, Jid user, Item.Affiliation affiliation) {
        final var query = new MucAdminQuery();
        query.addItem(new Item(user, affiliation, null));
        // 发送 IQ
    }

    // 邀请成员
    public void invite(Jid room, Jid invitee, String reason) {
        final var message = new Message();
        message.setTo(room);
        // <x xmlns='http://jabber.org/protocol/muc#user'>
        //   <invite to='invitee'>
        //     <reason>...</reason>
        //   </invite>
        // </x>
    }

    // 获取房间配置
    public void requestRoomConfiguration(Jid room) {
        final var iq = new Iq(Iq.Type.GET);
        iq.setTo(room);
        iq.addExtension(new MucOwnerQuery());
        // 等待响应返回 Data Form
    }
}
```

**关键设计**:
- 使用 Presence + Extension 模式处理加入/离开
- 使用 IQ set 进行管理操作
- 分离 MucAdminQuery (成员管理) 和 MucOwnerQuery (房间管理)
- 完整的错误处理和回调机制

### 2.2 whixp - 完整协议支持

**文件**: `lib/src/plugins/muc/muc.dart` (272 行)

```dart
class Muc {
  static const String namespace = 'http://jabber.org/protocol/muc';
  static const String userNamespace = 'http://jabber.org/protocol/muc#user';
  static const String adminNamespace = 'http://jabber.org/protocol/muc#admin';
  static const String ownerNamespace = 'http://jabber.org/protocol/muc#owner';

  // 创建加入房间的 Presence
  static Presence createJoinPresence({
    required String roomJid,
    required String nickname,
    int? maxHistoryStanzas,
    int? maxHistorySeconds,
    DateTime? since,
    String? password,
  }) {
    final presence = Presence()..to = JabberID('$roomJid/$nickname');

    final mucX = MucX(
      history: maxHistoryStanzas != null || maxHistorySeconds != null || since != null
          ? MucHistory(
              maxStanzas: maxHistoryStanzas,
              seconds: maxHistorySeconds,
              since: since,
            )
          : null,
      password: password,
    );

    presence.addPayload(mucX);
    return presence;
  }

  // 创建离开房间的 Presence
  static Presence createLeavePresence({
    required String roomJid,
    required String nickname,
  }) {
    return Presence()
      ..to = JabberID('$roomJid/$nickname')
      ..type = 'unavailable';
  }
}
```

**Stanza 定义** (`stanza.dart`, `admin.dart`):

```dart
/// MUC User 扩展 - 处理 presence 中的成员信息
class MucUserX extends PresenceStanza {
  final List<MucItem> items;
  final List<int> statusCodes;
  final MucHistory? history;
  final String? password;
  final MucInvite? invite;
  final MucDecline? decline;
  final MucDestroy? destroy;

  // 便捷属性
  bool get isSelfPresence => statusCodes.contains(110);
  bool get isRoomCreated => statusCodes.contains(201);
  bool get isKicked => statusCodes.contains(307);
  bool get isBanned => statusCodes.contains(301);
  MucAffiliation? get affiliation => items.isNotEmpty ? items.first.affiliation : null;
  MucRole? get role => items.isNotEmpty ? items.first.role : null;
}

/// MUC Admin Query - 成员管理操作
class MucAdminQuery extends IQStanza {
  final List<MucItem> items;

  // 工厂方法
  static IQ createKickIQ({required String roomJid, required String nick, String? reason});
  static IQ createBanIQ({required String roomJid, required String userJid, String? reason});
  static IQ createChangeAffiliationIQ({...});
  static IQ createChangeRoleIQ({...});
  static IQ createGrantVoiceIQ({...});
  static IQ createRevokeVoiceIQ({...});
  static IQ createQueryAffiliationsIQ({...});
}

/// MUC Owner Query - 房间管理操作
class MucOwnerQuery extends IQStanza {
  final MucDestroy? destroy;
  final Form? form;

  static IQ createDestroyRoomIQ({...});
  static IQ createGetConfigIQ({...});
  static IQ createSetConfigIQ({...});
}
```

**权限验证器** (`admin.dart`):

```dart
/// MUC 权限验证器 - 符合 XEP-0045 规范
class MucPermissionValidator {
  /// 验证是否可以踢出用户
  static MucPermissionResult canKick({
    required MucAffiliation callerAffiliation,
    required MucRole callerRole,
    required MucAffiliation targetAffiliation,
    required MucRole targetRole,
  }) {
    // 只有 moderator 可以踢人
    if (callerRole != MucRole.moderator) {
      return MucPermissionResult.denied('需要 moderator 权限');
    }
    // 不能踢出 affiliation >= 自己的用户
    if (targetAffiliation.level >= callerAffiliation.level) {
      return MucPermissionResult.denied('不能踢出高权限用户');
    }
    return MucPermissionResult.allowed_;
  }

  // 类似的：canBan, canChangeAffiliation, canChangeRole, canDestroyRoom...
}
```

### 2.3 arise_edx - 完整业务层实现

**架构分层**:

```
UI Layer (Presentation)
    ↓
UseCase Layer (Domain)
    - CreateGroupUseCase
    - JoinGroupUseCase
    - LeaveGroupUseCase
    - InviteMemberUseCase
    - RemoveMemberUseCase
    - SetAdminUseCase
    - TransferOwnerUseCase
    - DisbandGroupUseCase
    ↓
Repository Layer (Data)
    - GroupRepositoryImpl
    ↓
Coordinator Layer (Data)
    - SendCoordinator → RoomSender
    ↓
whixp (XMPP Library)
```

**UseCase 示例** (`remove_member_usecase.dart`):

```dart
class RemoveMemberUseCase {
  Future<RemoveMemberResult> execute(RemoveMemberRequest request) async {
    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      return const RemoveMemberResult.failure('群组 JID 不能为空');
    }

    // 2. 检查群组是否存在
    final group = await _groupRepository.getGroupByJid(request.groupBareJid);
    if (group == null) {
      return const RemoveMemberResult.failure('群组不存在');
    }

    // 3. 检查移除权限
    if (!group.myRole.canRemoveMember) {
      return const RemoveMemberResult.failure('只有管理员可以移除成员');
    }

    // 4. 检查被移除者（不能移除群主、管理员不能移除管理员）
    if (targetMember.isOwner) {
      return const RemoveMemberResult.failure('不能移除群主');
    }
    if (targetMember.isAdmin && !group.isOwner) {
      return const RemoveMemberResult.failure('只有群主可以移除管理员');
    }

    // 5. 执行移除
    await _groupRepository.removeMember(request.groupBareJid, request.memberBareJid);
    return const RemoveMemberResult.success();
  }
}
```

**Repository 实现** (`group_repository_impl.dart`):

```dart
class GroupRepositoryImpl implements GroupRepository {

  @override
  Future<ImGroup> createGroup({
    required String name,
    required List<String> memberBareJids,
    String? description,
  }) async {
    // 1. 生成群组 JID (room@conference.domain)
    final roomId = _generateRoomId();
    final groupBareJid = '$roomId@${_config.mucDomain}';

    // 2. 发送 presence 创建/加入房间
    await _sendCoordinator.joinRoom(groupBareJid, nickname);

    // 3. 保存到本地数据库
    final group = ImGroup(
      roomBareJid: groupBareJid,
      name: name,
      isJoined: true,
      myRole: GroupRole.owner,
    );
    await saveGroup(group);

    // 4. 邀请初始成员
    if (memberBareJids.isNotEmpty) {
      await inviteMembers(groupBareJid, memberBareJids);
    }
    return group;
  }

  @override
  Future<void> removeMember(String groupBareJid, String memberBareJid) async {
    // XEP-0045: 设置 affiliation=none
    await _sendCoordinator.setRoomAffiliation(
      groupBareJid,
      memberBareJid,
      MucAffiliation.none,
      reason: '被群管理员移除',
    );
    await _dao.deleteMember(groupBareJid, memberBareJid);
  }

  @override
  Future<void> updateMemberRole(String groupBareJid, String memberBareJid, GroupRole role) async {
    final affiliation = _roleToAffiliation(role);
    await _sendCoordinator.setRoomAffiliation(groupBareJid, memberBareJid, affiliation);
    await _dao.updateMemberRole(groupBareJid, memberBareJid, role.toValue());
  }
}
```

**RoomSender** (`room_sender.dart`):

```dart
class RoomSender {
  /// 加入群聊
  Future<void> join(String roomJid, String nickname, {
    int? maxHistoryStanzas,
    String? password,
  }) async {
    final stanza = _serializer.serializeJoinRoom(
      roomJid, nickname,
      maxHistoryStanzas: maxHistoryStanzas,
      password: password,
    );
    await _send(stanza);
  }

  /// 踢出成员
  Future<void> kick(String roomJid, String nickname, {String? reason}) async {
    final stanza = _serializer.serializeKickFromRoom(roomJid, nickname, reason: reason);
    await _send(stanza);
  }

  /// 销毁群聊
  Future<void> destroy(String roomJid, {String? reason}) async {
    final stanza = _serializer.serializeDestroyRoom(roomJid, reason: reason);
    await _send(stanza);
  }

  /// 设置成员 affiliation
  Future<void> setAffiliation(
    String roomJid, String memberJid, MucAffiliation affiliation, {String? reason}
  ) async {
    final stanza = _serializer.serializeSetAffiliation(roomJid, memberJid, affiliation, reason: reason);
    await _send(stanza);
  }
}
```

**Presence 处理** (`presence_processor.dart`):

```dart
class PresenceProcessor {
  ProcessResult _processMucPresence(ParsedPresence stanza) {
    final roomJid = stanza.from.split('/')[0];
    final nickname = stanza.from.split('/')[1];

    if (stanza.isRoomDestroyed) {
      // 房间已解散
      events.add(GroupEventReceived(roomJid, GroupEventType.roomDestroyed, {...}));
      actions.add(DeleteGroup(roomJid));
      actions.add(SaveMessage(_createSystemMessage(roomJid, '群聊已被解散')));
    } else if (stanza.isKicked) {
      // 被踢出
      events.add(GroupEventReceived(roomJid, GroupEventType.memberKicked, {...}));
      if (stanza.isSelfPresence) {
        actions.add(SaveMessage(_createSystemMessage(roomJid, '您已被移出群聊')));
      }
    } else if (stanza.isUnavailable) {
      // 成员离开
      events.add(GroupEventReceived(roomJid, GroupEventType.memberLeft, {...}));
      actions.add(SetGroupMemberOffline(roomJid, stanza.mucJid!));
    } else {
      // 成员加入或状态更新
      events.add(GroupEventReceived(roomJid, GroupEventType.memberJoined, {
        'nickname': nickname,
        'role': stanza.mucRole,
        'affiliation': stanza.mucAffiliation,
        'isSelfPresence': stanza.isSelfPresence,
      }));

      // 保存成员信息
      actions.add(SaveGroupMember(member));

      // 如果是 self-presence，更新自己的角色
      if (stanza.isSelfPresence) {
        actions.add(UpdateGroupMyRole(roomJid, stanza.mucAffiliation!, nickname));
      }
    }

    return ProcessResult(events: events, actions: actions);
  }
}
```

---

## 3. 功能对比矩阵

### 3.1 房间操作

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **创建房间** | ✅ 加入即创建 | ✅ | ✅ | 完整 |
| **加入房间** | ✅ | ✅ | ✅ | 完整 |
| **离开房间** | ✅ | ✅ | ✅ | 完整 |
| **销毁房间** | ✅ | ✅ | ✅ | 完整 |
| **密码保护** | ✅ | ✅ | ✅ | 完整 |
| **历史请求** | ✅ | ✅ maxStanzas/seconds/since | ✅ maxStanzas | 完整 |
| **房间配置** | ✅ Data Form | ✅ MucOwnerQuery | ❌ 未使用 | 可改进 |
| **设置主题** | ✅ | ✅ | ✅ | 完整 |

### 3.2 成员管理

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **邀请成员** | ✅ | ✅ | ✅ | 完整 |
| **踢出成员** | ✅ role=none | ✅ createKickIQ | ✅ | 完整 |
| **封禁成员** | ✅ affiliation=outcast | ✅ createBanIQ | ⚠️ 未暴露 | 可补充 |
| **解除封禁** | ✅ | ✅ | ❌ | 可补充 |
| **设置管理员** | ✅ | ✅ | ✅ | 完整 |
| **取消管理员** | ✅ | ✅ | ✅ | 完整 |
| **转让群主** | ✅ | ✅ | ✅ | 完整 |
| **授予发言权** | ✅ | ✅ createGrantVoiceIQ | ❌ | 可补充 |
| **撤销发言权** | ✅ | ✅ createRevokeVoiceIQ | ❌ | 可补充 |
| **查询成员列表** | ✅ | ✅ createQueryAffiliationsIQ | ✅ | 完整 |

### 3.3 事件处理

| 事件 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **成员加入** | ✅ | ✅ statusCode 解析 | ✅ GroupEventType.memberJoined | 完整 |
| **成员离开** | ✅ | ✅ | ✅ GroupEventType.memberLeft | 完整 |
| **成员被踢** | ✅ 307 | ✅ isKicked | ✅ GroupEventType.memberKicked | 完整 |
| **成员被禁** | ✅ 301 | ✅ isBanned | ⚠️ 合并到 kicked | 可分离 |
| **自己加入** | ✅ 110 | ✅ isSelfPresence | ✅ | 完整 |
| **房间创建** | ✅ 201 | ✅ isRoomCreated | ✅ GroupEventType.roomCreated | 完整 |
| **房间销毁** | ✅ 322 | ✅ | ✅ GroupEventType.roomDestroyed | 完整 |
| **昵称变更** | ✅ 303 | ✅ | ✅ GroupEventType.nicknameChanged | 完整 |

### 3.4 权限验证

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **踢人权限检查** | ✅ 服务器侧 | ✅ MucPermissionValidator | ✅ UseCase 层 | 完整 |
| **封禁权限检查** | ✅ | ✅ canBan | ⚠️ 未实现封禁 | - |
| **设置 admin 权限** | ✅ | ✅ canChangeAffiliation | ✅ isOwner 检查 | 完整 |
| **销毁房间权限** | ✅ | ✅ canDestroyRoom | ✅ myRole == owner | 完整 |
| **客户端预检查** | ⚠️ 部分 | ✅ 完整 | ✅ UseCase 层 | 完整 |

---

## 4. 流程对比

### 4.1 创建群组流程

**Conversations**:
```
用户触发创建
    ↓
发送 Presence 到 room@conference/nickname
    ↓
服务器返回 201 状态码（房间已创建）
    ↓
发送房间配置（可选）
    ↓
邀请初始成员
```

**arise_edx**:
```
UI → CreateGroupUseCase.execute()
    ↓
权限检查（isCreatorAdmin）
    ↓
验证（名称长度、成员列表）
    ↓
GroupRepository.createGroup()
    ↓
生成 room@conference.domain JID
    ↓
SendCoordinator.joinRoom() → RoomSender.join()
    ↓
MessageSerializer.serializeJoinRoom() → Presence + MucX
    ↓
保存到本地数据库
    ↓
inviteMembers() 邀请初始成员
```

### 4.2 踢人流程

**Conversations**:
```
发送 IQ set
    ↓
<query xmlns='...#admin'>
  <item nick='target' role='none'>
    <reason>...</reason>
  </item>
</query>
    ↓
服务器广播 unavailable presence (307)
```

**arise_edx**:
```
UI → RemoveMemberUseCase.execute()
    ↓
验证: 群组存在、自己在群中、有权限
    ↓
权限检查: canRemoveMember、不能移除群主
    ↓
GroupRepository.removeMember()
    ↓
SendCoordinator.setRoomAffiliation(MucAffiliation.none)
    ↓
RoomSender.setAffiliation()
    ↓
MessageSerializer.serializeSetAffiliation()
    ↓
本地 DAO 删除成员记录
```

### 4.3 Presence 事件处理

```
服务器推送 MUC Presence
    ↓
StanzaReceiver.onStanza()
    ↓
PresenceParser.parse() → ParsedPresence
    ↓
DispatchCoordinator.dispatch()
    ↓
PresenceProcessor._processMucPresence()
    ↓
    ├── 判断事件类型（isKicked, isUnavailable, etc.）
    ├── 生成 GroupEventReceived 事件
    └── 生成 PersistenceAction（SaveGroupMember, DeleteGroupMember, etc.）
    ↓
PersistenceQueue.execute(actions)
    ↓
EventBus.emit(events)
    ↓
UI 响应事件更新
```

---

## 5. 问题与差距分析

### 5.1 arise_edx 相对 Conversations 的优势

| 特性 | 说明 |
|------|------|
| **分层架构** | UseCase 层业务逻辑与 Repository 数据层分离 |
| **客户端预检** | 在发送请求前进行权限验证，避免无效请求 |
| **事件驱动** | EventBus 解耦，UI 响应更灵活 |
| **本地持久化** | Drift 数据库持久化群组和成员信息 |
| **MAM 集成** | MucRejoinHandler 处理重入后 MAM 同步 |

### 5.2 潜在问题与改进

| 问题 | 严重度 | 说明 | 改进建议 |
|------|--------|------|----------|
| 无封禁功能 | P3 | 只有踢人，无法封禁 | 添加 BanMemberUseCase |
| 无发言权控制 | P3 | 无禁言/解禁功能 | 添加 MuteUseCase |
| 无房间配置 | P3 | 未实现 Data Form 配置 | 使用 MucOwnerQuery 获取/设置配置 |
| 被踢/被禁未区分 | P4 | 事件类型合并 | 添加 GroupEventType.memberBanned |
| 无历史消息限制 | P4 | 加入时默认无限制 | 使用 maxHistoryStanzas=0 配合 MAM |

### 5.3 whixp 已支持但 arise_edx 未使用的功能

| 功能 | whixp API | 用途 |
|------|-----------|------|
| 封禁用户 | `MucAdminQuery.createBanIQ()` | 永久禁止进入 |
| 授予发言权 | `MucAdminQuery.createGrantVoiceIQ()` | 允许 visitor 发言 |
| 撤销发言权 | `MucAdminQuery.createRevokeVoiceIQ()` | 禁言 |
| 授予主持人 | `MucAdminQuery.createGrantModeratorIQ()` | 临时管理权限 |
| 房间配置查询 | `MucOwnerQuery.createGetConfigIQ()` | 获取配置表单 |
| 房间配置设置 | `MucOwnerQuery.createSetConfigIQ()` | 提交配置表单 |
| 权限预检 | `MucPermissionValidator` | 客户端权限验证 |

---

## 6. MUC 状态码参考

| 状态码 | 含义 | arise_edx 处理 |
|--------|------|----------------|
| 100 | 房间非匿名（公开真实 JID） | 未特殊处理 |
| 101 | 自己的 affiliation 变更 | 通过 presence 更新 |
| 110 | **自己的 presence** | ✅ isSelfPresence |
| 170 | 房间日志已开启 | 未特殊处理 |
| 201 | **房间新创建** | ✅ isNewRoom |
| 210 | 服务器分配了昵称 | 未特殊处理 |
| 301 | **被封禁** | ⚠️ 合并到 kicked |
| 303 | **昵称变更** | ✅ isNicknameChange |
| 307 | **被踢出** | ✅ isKicked |
| 321 | 因 affiliation 变更被踢 | ⚠️ 未区分 |
| 322 | **房间变为 members-only 被踢** | ✅ isRoomDestroyed |

---

## 7. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| **Conversations** | `xmpp/manager/MultiUserChatManager.java` | MUC 管理器 |
| | `entities/MucOptions.java` | 房间配置和状态 |
| | `parser/PresenceParser.java` | MUC presence 解析 |
| **whixp** | `lib/src/plugins/muc/muc.dart` | MUC 协议支持 |
| | `lib/src/plugins/muc/stanza.dart` | MucUserX, MucX 定义 |
| | `lib/src/plugins/muc/admin.dart` | MucAdminQuery, MucOwnerQuery |
| | `lib/src/plugins/muc/affiliation.dart` | MucAffiliation 枚举 |
| | `lib/src/plugins/muc/role.dart` | MucRole 枚举 |
| **arise_edx** | `domain/usecases/create_group_usecase.dart` | 创建群组 |
| | `domain/usecases/join_group_usecase.dart` | 加入群组 |
| | `domain/usecases/leave_group_usecase.dart` | 离开群组 |
| | `domain/usecases/invite_member_usecase.dart` | 邀请成员 |
| | `domain/usecases/remove_member_usecase.dart` | 移除成员 |
| | `domain/usecases/set_admin_usecase.dart` | 设置管理员 |
| | `domain/usecases/transfer_owner_usecase.dart` | 转让群主 |
| | `domain/usecases/disband_group_usecase.dart` | 解散群组 |
| | `data/repositories/group_repository_impl.dart` | 群组仓库实现 |
| | `data/coordinators/senders/room_sender.dart` | MUC 发送器 |
| | `data/processors/presence_processor.dart` | MUC presence 处理 |
| | `data/coordinators/muc_rejoin_handler.dart` | 重入 MAM 同步 |

---

## 8. 总结

| 维度 | 评估 |
|------|------|
| **核心功能** | ✅ 创建/加入/离开/销毁、邀请/踢人/设管理员/转让群主 |
| **权限系统** | ✅ Affiliation 映射完整，UseCase 层预检查 |
| **事件处理** | ✅ 完整的 MUC presence 状态码处理 |
| **架构设计** | ✅ 清晰的分层架构，业务逻辑与协议分离 |
| **待改进** | 封禁功能、发言权控制、房间配置 |

**arise_edx 的 MUC 群聊实现满足基本需求，核心功能完整。可按需补充高级管理功能。**

---

**最后更新**: 2026-01-01
