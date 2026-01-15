// TODO: 目录名叫processors，会和其它的目录名有点混，是不是加个xmpp前缀会好一点
/// IQ Processor - IQ 查询处理器
///
/// 负责处理 IQ 查询和响应的业务逻辑
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'stanza_processor.dart';

/// IQ Processor
///
/// 处理逻辑:
/// 1. 根据 IQ 类型分发到对应的处理方法
/// 2. 生成对应的 IMEvent
/// 3. 生成对应的 PersistenceAction
///
/// 注意:
/// - IQ 请求（get/set）通常不需要处理（由上层发送）
/// - IQ 响应（result/error）才需要处理业务逻辑
/// - 特例：Roster Push (type='set') 需要处理，因为服务器通过它通知订阅状态变化
class IQProcessor extends StanzaProcessor<ParsedIQ> {
  @override
  ProcessResult process(ParsedIQ stanza) {
    // 特殊处理：Roster Push 虽然是 type='set'（请求），但需要处理
    // 服务器通过 Roster Push 通知订阅状态变化（RFC 6121）
    // 例如：取消订阅后，服务器会推送新的 subscription 状态
    if (stanza is ParsedRosterIQ && stanza.isPush) {
      return _processRoster(stanza);
    }

    // 其他请求（get/set）由上层发送，不需要处理
    if (stanza.isRequest) {
      return const ProcessResult.empty();
    }

    // 根据 IQ 类型分发（处理响应）
    return switch (stanza) {
      ParsedRosterIQ() => _processRoster(stanza),
      ParsedDiscoInfoIQ() => _processDiscoInfo(stanza),
      ParsedVCardIQ() => _processVCard(stanza),
      ParsedBookmarksIQ() => _processBookmarks(stanza),
      ParsedMucAdminIQ() => _processMucAdmin(stanza),
      ParsedMAMQueryIQ() => _processMAMFin(stanza),
      ParsedMAMMetadataIQ() => _processMAMMetadata(stanza),
      ParsedPingIQ() => _processPing(stanza),
      ParsedErrorIQ() => _processError(stanza),
      _ => const ProcessResult.empty(), // 其他类型暂不处理
    };
  }

  /// 处理 Roster 响应或推送（好友列表）
  ///
  /// 处理两种情况：
  /// 1. Roster Result (type='result'): 初始加载或手动请求的响应
  /// 2. Roster Push (type='set'): 服务器主动推送的订阅状态变化
  ProcessResult _processRoster(ParsedRosterIQ stanza) {
    // 错误响应：返回空结果并发送完成事件
    if (stanza.isError) {
      return ProcessResult.single(event: RosterSyncCompleted(0));
    }

    // Roster Push (type='set') 或 Roster Result (type='result') 都需要处理
    // isPush = (type == 'set'), isSuccess = (type == 'result')
    final shouldProcess = stanza.isPush || stanza.isSuccess;
    if (!shouldProcess) {
      return ProcessResult.single(event: RosterSyncCompleted(0));
    }

    final actions = <PersistenceAction>[];

    // 保存或更新好友信息
    for (final item in stanza.items) {
      // ⭐ 规范化 JID：确保小写化
      final contactBareJid = JidHelper.normalizeBareJid(item.xmppJid);
      if (item.isRemove) {
        // 删除好友
        actions.add(DeleteRosterItem(contactBareJid));
      } else {
        // 添加或更新好友
        final rosterItem = RosterItem(
          contactBareJid: contactBareJid,
          name: item.name,
          subscription: item.subscription,
          groups: item.groups,
        );
        actions.add(SaveRosterItem(rosterItem));
      }
    }

    // 生成事件
    final events = <IMEvent>[];
    for (final item in stanza.items) {
      // ⭐ 规范化 JID：确保小写化
      final contactBareJid = JidHelper.normalizeBareJid(item.xmppJid);
      final updateType = item.isRemove
          ? RosterUpdateType.contactRemoved
          : RosterUpdateType.contactUpdated;
      events.add(RosterUpdated(
        updateType,
        contactBareJid,
        name: item.name,
        subscription: item.subscription,
      ));
    }

    // 添加 Roster 同步完成事件
    // DataSyncCoordinator 等待此事件而非固定延时
    // 注意：即使 items 为空也要发送，否则等待方会超时
    // 对于 Roster Push，也发送此事件以保持一致性
    events.add(RosterSyncCompleted(stanza.items.length));

    return ProcessResult(events: events, actions: actions);
  }

  /// 处理服务发现响应
  ProcessResult _processDiscoInfo(ParsedDiscoInfoIQ stanza) {
    // 🔍 调试：入口日志
    imLog('🔍 _processDiscoInfo 入口: from=${stanza.from}, type=${stanza.type}, isSuccess=${stanza.isSuccess}, identitiesCount=${stanza.identities.length}', tag: 'IQProcessor');

    if (!stanza.isSuccess) {
      imLogWarn('⚠️ _processDiscoInfo: 非成功响应，跳过', tag: 'IQProcessor');
      return const ProcessResult.empty();
    }

    // IQ 响应的 from 通常是 bare JID 或域名
    final senderBareJid = stanza.from ?? '';

    // 转换 DiscoIdentity 为 ServiceIdentity
    final identities = stanza.identities
        .map((id) => ServiceIdentity(id.category, id.type, name: id.name))
        .toList();

    final event = ServiceDiscovered(
      senderBareJid,
      identities: identities,
      features: stanza.features.toSet(),
      items: const [], // items 需要单独的 disco#items 查询
    );

    // 检查是否是 MUC 房间，如果是则更新群名称
    final actions = <PersistenceAction>[];
    imLog('🔍 _processDiscoInfo: 检查 ${stanza.identities.length} 个 identity...', tag: 'IQProcessor');
    for (final identity in stanza.identities) {
      imLog('  📋 检查 identity: category=${identity.category}, type=${identity.type}, name=${identity.name}', tag: 'IQProcessor');
      if (identity.category == 'conference' && identity.name != null) {
        // 是 MUC 房间，提取房间名称
        final roomBareJid = JidHelper.normalizeBareJid(senderBareJid);
        final roomName = identity.name!;

        imLog('🏠 disco#info: 发现 MUC 房间 $roomBareJid, 名称=$roomName', tag: 'IQProcessor');

        // 更新群组名称
        final groupInfo = GroupInfo(
          roomBareJid: roomBareJid,
          name: roomName,
        );
        actions.add(SaveGroupInfo(groupInfo));

        // 同时更新会话显示名称
        actions.add(UpsertConversation(
          conversationBareJid: roomBareJid,
          displayName: roomName,
        ));

        break; // 只需要第一个 conference identity
      }
    }

    return ProcessResult(events: [event], actions: actions);
  }

  /// 处理 vCard 响应（用户资料）
  ///
  /// ⭐ v19: 同时保存到数据库，确保 XMPP 数据完整性
  ProcessResult _processVCard(ParsedVCardIQ stanza) {
    if (!stanza.isSuccess) {
      return const ProcessResult.empty();
    }

    // vCard 响应的 from 是用户的 bare JID
    final senderBareJid = stanza.from ?? '';
    if (senderBareJid.isEmpty) {
      return const ProcessResult.empty();
    }

    final normalizedJid = JidHelper.normalizeBareJid(senderBareJid);
    final events = <IMEvent>[];
    final actions = <PersistenceAction>[];

    // 计算头像 hash（如果有头像数据）
    String? avatarHash;
    if (stanza.photoData != null) {
      try {
        // 计算 Base64 解码后数据的 SHA-1 hash
        // XEP-0153 规定使用 SHA-1 hash 作为头像版本标识
        final bytes = base64.decode(stanza.photoData!);
        final hash = sha1.convert(bytes);
        avatarHash = hash.toString();
      } catch (e) {
        // Base64 解码失败，忽略头像
        avatarHash = null;
      }
    }

    // 1. VCard 更新事件
    events.add(VCardUpdated(
      normalizedJid,
      nickname: stanza.nickname,
      fullName: stanza.fullName,
      email: stanza.email,
      avatarHash: avatarHash,
    ));

    // 2. 如果有头像数据，生成 AvatarUpdated 事件
    if (avatarHash != null) {
      events.add(AvatarUpdated(normalizedJid, avatarHash: avatarHash));
    }

    // 3. ⭐ v19: 保存 VCard 到数据库
    final vcard = VCardInfo(
      bareJid: normalizedJid,
      nickname: stanza.nickname,
      fullName: stanza.fullName,
      avatarHash: avatarHash,
    );
    actions.add(SaveVCard(vcard));

    imLog('📇 VCard 已处理: jid=$normalizedJid, nickname=${stanza.nickname}, avatar=${avatarHash != null}',
        tag: 'IQProcessor');

    return ProcessResult(events: events, actions: actions);
  }

  /// 处理 Bookmarks 响应（收藏的群组）
  ProcessResult _processBookmarks(ParsedBookmarksIQ stanza) {
    if (!stanza.isSuccess) {
      // 即使失败也要发送完成事件，否则等待方会超时
      return ProcessResult.single(event: BookmarksSyncCompleted(0));
    }

    final events = <IMEvent>[];
    final actions = <PersistenceAction>[];

    // 为每个会议室书签生成事件和操作
    for (final conf in stanza.conferences) {
      // ⭐ 规范化 JID：确保小写化
      final roomBareJid = JidHelper.normalizeBareJid(conf.xmppJid);

      // 1. 生成 BookmarksUpdated 事件（每个房间一个事件）
      events.add(BookmarksUpdated(
        BookmarkUpdateType.added,
        roomBareJid,
        roomName: conf.name,
        autoJoin: conf.autojoin,
      ));

      // 2. 保存群组信息到 Groups 表
      // classId 应由班级群同步服务设置（基于业务 API 返回的数据）
      final groupInfo = GroupInfo(
        roomBareJid: roomBareJid,
        name: conf.name,
        classId: null, // Bookmark 不包含 classId 信息
      );
      actions.add(SaveGroupInfo(groupInfo));

      // 3. 创建会话条目到 Conversations 表（确保群组出现在会话列表）
      actions.add(UpsertConversation(
        conversationBareJid: roomBareJid,
        displayName: conf.name,
      ));
    }

    // 添加 Bookmarks 同步完成事件
    // DataSyncCoordinator 等待此事件而非固定延时
    events.add(BookmarksSyncCompleted(stanza.conferences.length));

    return ProcessResult(events: events, actions: actions);
  }

  /// 处理 MUC Admin Query 响应（affiliations 列表）
  ///
  /// XEP-0045: Admin Query 返回群成员的 affiliation 信息
  /// 用于获取完整的群成员列表（包括不在线的成员）
  ///
  /// ⭐ Phase 27: 标记来源为 affiliations，保留已有的 isOnline 状态
  ProcessResult _processMucAdmin(ParsedMucAdminIQ stanza) {
    debugPrint('📥 [IQ] _processMucAdmin() 收到响应:');
    debugPrint('   id: ${stanza.id}');
    debugPrint('   from: ${stanza.from}');
    debugPrint('   type: ${stanza.type}');
    debugPrint('   itemsCount: ${stanza.items.length}');
    debugPrint('   isSuccess: ${stanza.isSuccess}');
    debugPrint('   isError: ${stanza.isError}');

    imLog('🔍 _processMucAdmin: from=${stanza.from}, type=${stanza.type}, itemsCount=${stanza.items.length}, isSuccess=${stanza.isSuccess}', tag: 'IQProcessor');

    if (!stanza.isSuccess) {
      debugPrint('❌ [IQ] _processMucAdmin() 非成功响应，跳过处理');
      imLogWarn('⚠️ _processMucAdmin: 非成功响应，跳过处理', tag: 'IQProcessor');
      return const ProcessResult.empty();
    }

    final roomJid = stanza.from;
    if (roomJid == null || roomJid.isEmpty) {
      debugPrint('❌ [IQ] _processMucAdmin() roomJid 为空，跳过处理');
      imLogWarn('⚠️ _processMucAdmin: roomJid 为空，跳过处理', tag: 'IQProcessor');
      return const ProcessResult.empty();
    }

    // ⭐ 规范化房间 JID
    final roomBareJid = JidHelper.normalizeBareJid(roomJid);
    debugPrint('   roomBareJid (规范化): $roomBareJid');
    imLog('🔍 _processMucAdmin: 处理群 $roomBareJid 的 ${stanza.items.length} 个成员', tag: 'IQProcessor');

    final actions = <PersistenceAction>[];

    // 打印所有成员信息
    debugPrint('   📋 成员列表:');
    for (var i = 0; i < stanza.items.length; i++) {
      final item = stanza.items[i];
      debugPrint('      [$i] jid=${item.xmppJid}, nick=${item.nick}, affiliation=${item.affiliation}, role=${item.role}');
    }

    // 将每个 affiliation item 转换为 GroupMember
    for (final item in stanza.items) {
      final rawMemberJid = item.xmppJid;
      if (rawMemberJid == null || rawMemberJid.isEmpty) {
        debugPrint('   ⚠️ 成员 JID 为空，跳过: nick=${item.nick}');
        imLogWarn('⚠️ _processMucAdmin: 成员 JID 为空，跳过: nick=${item.nick}', tag: 'IQProcessor');
        continue;
      }

      // ⭐ 规范化成员 JID
      final memberBareJid = JidHelper.normalizeBareJid(rawMemberJid);
      imLog('  📋 创建 SaveGroupMember: $memberBareJid (affiliation=${item.affiliation})', tag: 'IQProcessor');

      final member = GroupMember(
        roomBareJid: roomBareJid,
        memberBareJid: memberBareJid,
        nickname: item.nick,
        role: item.role ?? 'none', // Affiliations 查询通常不返回 role
        affiliation: item.affiliation ?? 'member',
        isAnonymous: false, // Affiliations 查询返回的是真实 JID
        source: GroupMemberSource.affiliations, // ⭐ Phase 27: 标记来源
      );

      actions.add(SaveGroupMember(member));
    }

    debugPrint('✅ [IQ] _processMucAdmin() 完成，创建了 ${actions.length} 个 SaveGroupMember actions');
    imLogSuccess('✅ _processMucAdmin: 创建了 ${actions.length} 个 SaveGroupMember actions', tag: 'IQProcessor');
    return ProcessResult(events: const [], actions: actions);
  }

  /// 处理 Ping 响应
  ProcessResult _processPing(ParsedPingIQ stanza) {
    final event = PingResult(
      stanza.from ?? '',
      stanza.isSuccess,
    );

    return ProcessResult.single(event: event);
  }

  /// 处理 MAM Fin 响应（消息历史分页完成）
  ///
  /// 当收到 MAM 查询的 Fin 响应时，发送 MamPageCompleted 事件。
  /// MamManager 等待此事件来判断是否继续分页。
  ///
  /// ⭐ 反向分页注意：使用 resultSet.first 作为下一次查询的 beforeId
  /// XEP-0059 RSM: <before>first_id</before> 获取上一页（更旧的消息）
  ProcessResult _processMAMFin(ParsedMAMQueryIQ stanza) {
    if (!stanza.isSuccess) {
      return const ProcessResult.empty();
    }

    final event = MamPageCompleted(
      queryId: stanza.queryId ?? stanza.id,
      complete: stanza.complete,
      // ⭐ 反向分页：使用 first（最旧消息ID）作为下一次 beforeId
      // 而非 last（最新消息ID），确保正确获取上一页
      lastStanzaId: stanza.resultSet?.first,
      // Phase R11: 正向分页时，last 是本页最新消息的 stanzaId
      // 用于更新 lastOnlineStanzaId
      firstStanzaId: stanza.resultSet?.last,
      messageCount: stanza.results?.length ?? 0,
      conversationBareJid: stanza.from,
    );

    return ProcessResult.single(event: event);
  }

  /// 处理 MAM Metadata 响应（Gap Detection）
  ///
  /// 当收到 MAM Metadata 响应时，发送 MamMetadataReceived 事件。
  /// MamManager 使用此事件进行 Gap Detection。
  ProcessResult _processMAMMetadata(ParsedMAMMetadataIQ stanza) {
    if (!stanza.isSuccess) {
      return const ProcessResult.empty();
    }

    final event = MamMetadataReceived(
      // 单聊：from 为空；群聊：from 为 roomBareJid
      conversationBareJid: stanza.from,
      latestStanzaId: stanza.end?.id,
      latestTimestamp: stanza.end?.timestamp,
      earliestStanzaId: stanza.start?.id,
      earliestTimestamp: stanza.start?.timestamp,
      isEmpty: stanza.isEmpty,
    );

    return ProcessResult.single(event: event);
  }

  /// 处理 IQ 错误响应
  ProcessResult _processError(ParsedErrorIQ stanza) {
    // 检查是否是 MAM 查询错误（IQ id 以 mam_ 开头）
    if (stanza.id.startsWith('mam_')) {
      final mamError = MamQueryError(
        queryId: stanza.id,
        errorCondition: stanza.errorCondition,
        errorText: stanza.errorText,
        conversationBareJid: stanza.from,
      );
      imLog(
        '❌ MAM 查询失败: ${stanza.errorCondition} - ${stanza.errorText}',
        tag: 'MAM',
      );
      return ProcessResult.single(event: mamError);
    }

    // 其他 IQ 错误
    final event = MessageProcessingError(
      stanza.errorCondition,
      stanza.errorText ?? 'IQ error',
    );

    return ProcessResult.single(event: event);
  }

}
