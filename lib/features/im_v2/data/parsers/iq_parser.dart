/// IQ Stanza 解析器
///
/// 负责解析 whixp IQ 对象，根据 payload 类型分发到具体的子解析器
///
/// 使用 whixp 的 IQ.payload 属性直接获取已解析的扩展对象，
/// 避免 toXML() 转换。
library;

import 'package:whixp/whixp.dart' as whixp;

import '../../core/im_logger.dart';

import 'package:arise_edx/features/im_v2/data/stanzas/parsed_xmpp_stanza.dart';
import 'stanza_parser.dart';

/// IQ Stanza 解析器
///
/// 使用 whixp IQ.payload 类型检查来分发到对应的解析逻辑
class IQParser extends StanzaParser<whixp.IQ, ParsedIQ> {
  @override
  ParsedIQ parse(whixp.IQ iq) {
    // 直接使用 whixp IQ 属性
    final id = iq.id;
    final from = iq.from?.toString();
    final to = iq.to?.toString();
    final type = iq.type;

    if (id == null) {
      throw FormatException('Required attribute "id" not found in IQ');
    }

    if (type == null) {
      throw FormatException('Required attribute "type" not found in IQ');
    }

    // 处理错误响应
    if (type == 'error') {
      return _parseError(id, from, to, iq);
    }

    // 使用 payload 类型分发
    final payload = iq.payload;

    // 🔍 调试：打印 payload 类型
    imLog('🔍 IQParser: id=$id, from=$from, type=$type, payloadType=${payload?.runtimeType}', tag: 'IQParser');

    if (payload == null) {
      // 空 IQ（可能是 result 响应）
      return ParsedGenericIQ(id: id, from: from, to: to, type: type);
    }

    // 根据 payload 类型分发到对应的解析器
    if (payload is whixp.RosterQuery) {
      return _parseRoster(id, from, to, type, payload);
    } else if (payload is whixp.MucAdminQuery) {
      return _parseMucAdmin(id, from, to, type, payload);
    } else if (payload is whixp.DiscoInformation) {
      return _parseDiscoInfo(id, from, to, type, payload);
    } else if (payload is whixp.DiscoItems) {
      return _parseDiscoItems(id, from, to, type, payload);
    } else if (payload is whixp.HttpUploadSlot) {
      return _parseFileUpload(id, from, to, type, payload);
    } else if (payload is whixp.LastActivityStanza) {
      return _parseLastActivity(id, from, to, type, payload);
    } else if (payload is whixp.PingStanza) {
      return ParsedPingIQ(id: id, from: from, to: to, type: type);
    } else if (payload is whixp.Version) {
      return _parseVersion(id, from, to, type, payload);
    } else if (payload is whixp.MAMFin) {
      return _parseMAMFin(id, from, to, type, payload);
    } else if (payload is whixp.MAMMetadata) {
      return _parseMAMMetadata(id, from, to, type, payload);
    } else if (payload is whixp.PrivateStorageQuery) {
      return _parsePrivateStorage(id, from, to, type, payload);
    }

    // 未识别的 payload 类型
    // 尝试从 IQStanza 获取 tag，否则使用 null
    final xmlns = payload is whixp.IQStanza ? payload.tag : null;
    return ParsedGenericIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      xmlns: xmlns,
    );
  }

  /// 解析错误 IQ
  ParsedErrorIQ _parseError(String id, String? from, String? to, whixp.IQ iq) {
    final error = iq.error;
    if (error == null) {
      throw FormatException('Error IQ missing error stanza');
    }

    return ParsedErrorIQ(
      id: id,
      from: from,
      to: to,
      errorType: error.type ?? 'cancel',
      errorCondition: error.reason ?? 'undefined-condition',
      errorText: error.text,
      appError: null,
    );
  }

  /// 解析 Roster IQ
  ParsedRosterIQ _parseRoster(
      String id, String? from, String? to, String type, whixp.RosterQuery roster) {
    final items = <ParsedRosterItem>[];

    for (final item in roster.items) {
      items.add(ParsedRosterItem(
        xmppJid: item.jid,
        name: item.name,
        subscription: item.subscription ?? 'none',
        groups: item.groups,
        ask: item.ask,
      ));
    }

    return ParsedRosterIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      items: items,
      ver: roster.ver,
    );
  }

  /// 解析 Disco Info IQ
  ParsedDiscoInfoIQ _parseDiscoInfo(
      String id, String? from, String? to, String type, whixp.DiscoInformation disco) {
    // 🔍 调试：打印 disco#info 详情
    imLog('🔍 _parseDiscoInfo: from=$from, identitiesCount=${disco.identities.length}, featuresCount=${disco.features.length}', tag: 'IQParser');

    final identities = <DiscoIdentity>[];
    for (final identity in disco.identities) {
      // 🔍 调试：打印每个 identity
      imLog('  📋 Identity: category=${identity.category}, type=${identity.type}, name=${identity.name}', tag: 'IQParser');
      identities.add(DiscoIdentity(
        category: identity.category ?? 'unknown',
        type: identity.type ?? 'unknown',
        name: identity.name,
      ));
    }

    // 从 Feature 对象提取 variable 字符串
    final features = disco.features
        .map((f) => f.variable ?? '')
        .where((v) => v.isNotEmpty)
        .toList();

    imLog('🔍 _parseDiscoInfo 完成: ${identities.length} 个 identity, ${features.length} 个 feature', tag: 'IQParser');

    return ParsedDiscoInfoIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      identities: identities,
      features: features,
      node: disco.node,
    );
  }

  /// 解析 Disco Items IQ
  ParsedDiscoItemsIQ _parseDiscoItems(
      String id, String? from, String? to, String type, whixp.DiscoItems disco) {
    final items = <DiscoItem>[];
    for (final item in disco.items) {
      // 跳过没有 jid 的项目
      if (item.jid == null || item.jid!.isEmpty) continue;
      items.add(DiscoItem(
        xmppJid: item.jid!,
        name: item.name,
        node: item.node,
      ));
    }

    return ParsedDiscoItemsIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      items: items,
      node: disco.node,
    );
  }

  /// 解析 File Upload IQ (HttpUploadSlot)
  ParsedFileUploadIQ _parseFileUpload(
      String id, String? from, String? to, String type, whixp.HttpUploadSlot slot) {
    return ParsedFileUploadIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      putUrl: slot.putUrl,
      getUrl: slot.getUrl,
      headers: slot.headers,
    );
  }

  /// 解析 Version IQ
  ParsedVersionIQ _parseVersion(
      String id, String? from, String? to, String type, whixp.Version version) {
    return ParsedVersionIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      name: version.versionName,
      version: version.version,
      os: version.os,
    );
  }

  /// 解析 Last Activity IQ
  ParsedLastActivityIQ _parseLastActivity(
      String id, String? from, String? to, String type, whixp.LastActivityStanza lastActivity) {
    return ParsedLastActivityIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      seconds: lastActivity.seconds,
      status: lastActivity.status,
    );
  }

  /// 解析 MAM Fin IQ (MAM 查询结果)
  ParsedMAMQueryIQ _parseMAMFin(
      String id, String? from, String? to, String type, whixp.MAMFin fin) {
    MAMResultSet? resultSet;

    // MAMFin 使用 last 字段存储 RSMSet
    if (fin.last != null) {
      final rsm = fin.last!;
      resultSet = MAMResultSet(
        first: rsm.firstItem,
        firstIndex: rsm.firstIndex,
        last: rsm.lastItem,
        count: rsm.count,
      );
    }

    return ParsedMAMQueryIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      queryId: null, // MAMFin 不包含 queryId
      resultSet: resultSet,
      complete: fin.complete,
    );
  }

  /// 解析 MUC Admin Query IQ (affiliations 列表)
  ParsedMucAdminIQ _parseMucAdmin(
      String id, String? from, String? to, String type, whixp.MucAdminQuery admin) {
    imLog('🔍 _parseMucAdmin: from=$from, type=$type, itemsCount=${admin.items.length}', tag: 'IQParser');

    final items = <MucAdminItem>[];

    for (final item in admin.items) {
      imLog('  📋 MucAdminItem: jid=${item.jid}, nick=${item.nick}, affiliation=${item.affiliation?.value}, role=${item.role?.value}', tag: 'IQParser');
      items.add(MucAdminItem(
        xmppJid: item.jid,
        nick: item.nick,
        affiliation: item.affiliation?.value,
        role: item.role?.value,
      ));
    }

    imLog('🔍 _parseMucAdmin 解析完成: ${items.length} 个成员', tag: 'IQParser');
    return ParsedMucAdminIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      items: items,
    );
  }

  /// 解析 MAM Metadata IQ (Gap Detection)
  ///
  /// MAMMetadata 包含 archive 的首条/末条消息信息
  /// 用于 Gap Detection：比较本地和服务器的最新 stanzaId
  ParsedMAMMetadataIQ _parseMAMMetadata(
      String id, String? from, String? to, String type, whixp.MAMMetadata metadata) {
    MAMMetadataNode? start;
    MAMMetadataNode? end;

    // 解析 start 节点
    if (metadata.start != null) {
      final startNode = metadata.start!;
      final startId = startNode.attributes['id'];
      if (startId != null) {
        start = MAMMetadataNode(
          id: startId,
          timestamp: _parseTimestamp(startNode.attributes['timestamp']),
        );
      }
    }

    // 解析 end 节点
    if (metadata.end != null) {
      final endNode = metadata.end!;
      final endId = endNode.attributes['id'];
      if (endId != null) {
        end = MAMMetadataNode(
          id: endId,
          timestamp: _parseTimestamp(endNode.attributes['timestamp']),
        );
      }
    }

    return ParsedMAMMetadataIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      start: start,
      end: end,
    );
  }

  /// 解析 XEP-0082 时间戳
  DateTime? _parseTimestamp(String? timestamp) {
    if (timestamp == null) return null;
    try {
      return DateTime.parse(timestamp);
    } catch (e) {
      imLogWarn('无法解析时间戳: $timestamp', tag: 'IQParser');
      return null;
    }
  }

  /// 解析 Private XML Storage IQ (XEP-0049)
  ParsedIQ _parsePrivateStorage(
      String id, String? from, String? to, String type, whixp.PrivateStorageQuery storage) {
    // 检查是否包含 Bookmarks
    // whixp PrivateStorageQuery.bookmarks 是 List<ConferenceBookmark>?
    if (storage.bookmarks != null && storage.bookmarks!.isNotEmpty) {
      final conferences = <ConferenceBookmark>[];

      for (final conf in storage.bookmarks!) {
        conferences.add(ConferenceBookmark(
          xmppJid: conf.jid,
          name: conf.name,
          autojoin: conf.autojoin,
          nickname: conf.nick,
          password: conf.password,
        ));
      }

      imLog('解析完成: ${conferences.length} 个群组', tag: 'Bookmarks');

      return ParsedBookmarksIQ(
        id: id,
        from: from,
        to: to,
        type: type,
        conferences: conferences,
        urls: const [], // PrivateStorageQuery 不包含 URL 书签
      );
    }

    return ParsedGenericIQ(
      id: id,
      from: from,
      to: to,
      type: type,
      xmlns: storage.tag,
    );
  }
}
