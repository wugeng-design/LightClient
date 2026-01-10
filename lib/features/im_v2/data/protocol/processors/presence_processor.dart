/// Presence Processor - 在线状态处理器
///
/// 负责处理所有在线状态相关的业务逻辑
library;

import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:uuid/uuid.dart';
import 'stanza_processor.dart';

const _uuid = Uuid();

/// Presence Processor
///
/// 处理逻辑:
/// 1. 判断 presence 类型（在线/下线/订阅/群聊等）
/// 2. 生成对应的 IMEvent
/// 3. 生成对应的 PersistenceAction
class PresenceProcessor extends StanzaProcessor<ParsedPresence> {
  @override
  ProcessResult process(ParsedPresence stanza) {
    // 如果是订阅相关，处理好友请求
    if (_isSubscriptionPresence(stanza)) {
      return _processSubscription(stanza);
    }

    // 如果是群聊 presence，处理群组事件
    if (stanza.isMucPresence) {
      return _processMucPresence(stanza);
    }

    // 普通 presence（在线状态更新）
    return _processNormalPresence(stanza);
  }

  /// 判断是否是订阅相关的 presence
  bool _isSubscriptionPresence(ParsedPresence stanza) {
    return stanza.isSubscribeRequest ||
        stanza.isSubscribed ||
        stanza.isUnsubscribe ||
        stanza.isUnsubscribed;
  }

  /// 处理订阅（好友请求）
  ProcessResult _processSubscription(ParsedPresence stanza) {
    // 订阅类型的 presence 不需要保存到数据库
    // 只生成事件通知 UI

    if (stanza.isSubscribeRequest) {
      // 收到好友请求
      final userBareJid = JidHelper.toBareJid(stanza.from);
      final presence = ImPresence(
        from: stanza.from,
        type: 'subscribe',
      );
      final event = PresenceChanged(userBareJid, presence);
      return ProcessResult.single(event: event);
    } else if (stanza.isSubscribed) {
      // 对方同意了好友请求
      final userBareJid = JidHelper.toBareJid(stanza.from);
      final presence = ImPresence(
        from: stanza.from,
        type: 'subscribed',
      );
      final event = PresenceChanged(userBareJid, presence);
      return ProcessResult.single(event: event);
    } else if (stanza.isUnsubscribe) {
      // 对方取消订阅
      final userBareJid = JidHelper.toBareJid(stanza.from);
      final presence = ImPresence(
        from: stanza.from,
        type: 'unsubscribe',
      );
      final event = PresenceChanged(userBareJid, presence);
      return ProcessResult.single(event: event);
    } else {
      // unsubscribed: 对方拒绝了好友请求
      final userBareJid = JidHelper.toBareJid(stanza.from);
      final presence = ImPresence(
        from: stanza.from,
        type: 'unsubscribed',
      );
      final event = PresenceChanged(userBareJid, presence);
      return ProcessResult.single(event: event);
    }
  }

  /// 处理群聊 presence
  ProcessResult _processMucPresence(ParsedPresence stanza) {
    final events = <IMEvent>[];
    final actions = <PersistenceAction>[];

    // 提取房间 JID 和成员信息
    final from = stanza.from;
    final parts = from.split('/');
    if (parts.length != 2) {
      // 无效的 MUC presence
      return const ProcessResult.empty();
    }

    final roomJid = parts[0];
    final nickname = parts[1];

    // 根据状态码判断事件类型
    if (stanza.isRoomDestroyed) {
      // 房间已被解散（状态码 322）
      imLog('🏚️ 房间已解散: room=$roomJid', tag: 'PresenceProcessor');

      events.add(GroupEventReceived(
        roomJid,
        GroupEventType.roomDestroyed,
        {'nickname': nickname},
      ));

      // 删除群组及相关数据
      actions.add(DeleteGroup(roomJid));

      // 系统消息：群聊已解散
      actions.add(SaveMessage(_createSystemMessage(
        roomJid: roomJid,
        body: '群聊已被解散',
      )));

      return ProcessResult(events: events, actions: actions);
    } else if (stanza.isNewRoom) {
      // 新房间创建
      events.add(GroupEventReceived(
        roomJid,
        GroupEventType.roomCreated,
        {'nickname': nickname},
      ));
    } else if (stanza.isKicked) {
      // 成员被踢出
      events.add(GroupEventReceived(
        roomJid,
        GroupEventType.memberKicked,
        {'nickname': nickname},
      ));

      // 删除成员记录
      if (stanza.mucJid != null) {
        actions.add(DeleteGroupMember(roomJid, stanza.mucJid!));
      }

      // 系统消息：被踢出群聊
      if (stanza.isSelfPresence) {
        // 自己被踢
        actions.add(SaveMessage(_createSystemMessage(
          roomJid: roomJid,
          body: '您已被移出群聊',
        )));
      }
      // else {
      //   // 他人被踢 - 不显示系统消息
      //   actions.add(SaveMessage(_createSystemMessage(
      //     roomJid: roomJid,
      //     body: '$nickname 已被移出群聊',
      //   )));
      // }
    } else if (stanza.isNicknameChange) {
      // 昵称变更（状态码 303）
      events.add(GroupEventReceived(
        roomJid,
        GroupEventType.nicknameChanged,
        {'nickname': nickname},
      ));

      // 更新 GroupMembers 表中的昵称
      if (stanza.mucJid != null) {
        final memberBareJid = JidHelper.normalizeBareJid(stanza.mucJid!);
        actions.add(UpdateGroupMemberNickname(
          roomBareJid: roomJid,
          memberBareJid: memberBareJid,
          newNickname: nickname,
        ));
        imLog('🏷️ MUC 昵称变更: room=$roomJid, member=$memberBareJid, newNick=$nickname',
            tag: 'PresenceProcessor');
      }
    } else if (stanza.isUnavailable) {
      // 成员离开
      events.add(GroupEventReceived(
        roomJid,
        GroupEventType.memberLeft,
        {'nickname': nickname},
      ));

      // ⭐ Phase 27: 设置成员离线（而非直接删除）
      // SetGroupMemberOffline 会根据 affiliation 决定：
      // - 永久成员（owner/admin/member）：只设置 isOnline=false
      // - 临时访客（affiliation=none）：删除成员记录
      if (stanza.mucJid != null) {
        actions.add(SetGroupMemberOffline(roomJid, stanza.mucJid!));
      }

      // 系统消息：退出群聊 - 不显示
      // if (!stanza.isSelfPresence) {
      //   actions.add(SaveMessage(_createSystemMessage(
      //     roomJid: roomJid,
      //     body: '$nickname 退出了群聊',
      //   )));
      // }
    } else {
      // 成员加入或状态更新
      events.add(GroupEventReceived(
        roomJid,
        GroupEventType.memberJoined,
        {
          'nickname': nickname,
          'role': stanza.mucRole,
          'affiliation': stanza.mucAffiliation,
          'isSelfPresence': stanza.isSelfPresence,
        },
      ));

      // 🔍 调试：检查 MUC presence 数据完整性
      imLog(
        '🔍 MUC Presence 检查: room=$roomJid, nick=$nickname, '
        'mucRole=${stanza.mucRole}, mucAffiliation=${stanza.mucAffiliation}, '
        'mucJid=${stanza.mucJid}, statusCodes=${stanza.mucStatusCodes}',
        tag: 'PresenceProcessor',
      );

      // 保存/更新成员信息
      // ⭐ v19: 放宽保存条件 - 只要有 memberJid 就保存，role/affiliation 使用默认值
      // 判断是否为匿名成员（半匿名群中无法获取真实 JID）
      // 如果 mucJid 为空，说明服务器没有提供真实 JID，使用 occupant JID
      final isAnonymous = stanza.mucJid == null;
      final memberJid = stanza.mucJid ?? from;

      // 使用服务器返回的值，如果为空则使用默认值
      final mucRole = stanza.mucRole ?? 'participant';
      final mucAffiliation = stanza.mucAffiliation ?? 'member';

      final member = GroupMember(
        roomBareJid: roomJid,
        memberBareJid: memberJid,
        nickname: nickname,
        role: mucRole,
        affiliation: mucAffiliation,
        isAnonymous: isAnonymous,
      );
      actions.add(SaveGroupMember(member));

      // 🔍 调试：输出 MUC presence 信息
      imLog(
        '🏠 MUC Presence: room=$roomJid, nick=$nickname, '
        'role=$mucRole (raw=${stanza.mucRole}), affiliation=$mucAffiliation (raw=${stanza.mucAffiliation}), '
        'isSelfPresence=${stanza.isSelfPresence}, '
        'statusCodes=${stanza.mucStatusCodes}',
        tag: 'PresenceProcessor',
      );

      // 如果是 self-presence（状态码 110），更新自己在群中的角色
      if (stanza.isSelfPresence) {
        imLogSuccess(
          '✅ 更新自己的群角色: room=$roomJid, myRole=$mucAffiliation',
          tag: 'PresenceProcessor',
        );
        actions.add(UpdateGroupMyRole(
          roomBareJid: roomJid,
          myRole: mucAffiliation,
          myNickname: nickname,
        ));
      } else {
        // ⚠️ 调试：非 self-presence，不更新 myRole
        imLogWarn(
          '⚠️ MUC Presence 非 self-presence: room=$roomJid, nick=$nickname, '
          'statusCodes=${stanza.mucStatusCodes} (需要包含 110)',
          tag: 'PresenceProcessor',
        );
      }
    }

    return ProcessResult(events: events, actions: actions);
  }

  /// 创建系统消息
  ImMessage _createSystemMessage({
    required String roomJid,
    required String body,
  }) {
    return ImMessage(
      id: _uuid.v4(),
      fromJid: roomJid,
      toJid: roomJid,
      body: body,
      timestamp: DateTime.now(),
      type: 'groupchat',
      contentType: MessageContentType.system,
      status: MessageStatus.sent,
    );
  }

  /// 处理普通 presence（在线状态）
  ProcessResult _processNormalPresence(ParsedPresence stanza) {
    // 创建 ImPresence 实体
    final presence = ImPresence(
      from: stanza.from,
      show: stanza.show,
      status: stanza.status,
      priority: stanza.priority,
      type: stanza.type,
    );

    final events = <IMEvent>[];
    final actions = <PersistenceAction>[];

    // 1. 主事件：在线状态变更
    final userBareJid = JidHelper.toBareJid(stanza.from);
    events.add(PresenceChanged(userBareJid, presence));

    // 2. 保存在线状态
    if (stanza.isOnline) {
      actions.add(SavePresence(presence));
    } else {
      // 下线：删除在线状态记录
      actions.add(DeletePresence(stanza.from));
    }

    // 3. 如果有头像更新（vCard photo hash 变化）
    if (stanza.hasPhotoUpdate && stanza.photoHash != null) {
      events.add(AvatarUpdated(
        stanza.from,
        avatarHash: stanza.photoHash,
      ));
    }

    // 4. 如果有能力信息更新
    if (stanza.hasCapabilities && stanza.capsVer != null) {
      // 提取 features - 实际需要从 disco#info 响应获取
      // 这里只记录 verification string，后续通过 disco 查询完整能力
      events.add(CapabilitiesDiscovered(
        stanza.from,
        {}, // features 需要后续通过 disco#info 查询
        node: stanza.capsNode,
        verificationString: stanza.capsVer,
      ));
    }

    return ProcessResult(events: events, actions: actions);
  }
}
