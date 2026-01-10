/// 同步序列化器
///
/// 职责：序列化数据同步相关的 Stanza
/// - MAM 查询 (XEP-0313) - 使用 whixp MAMQuery/Form/RSMSet
///
/// 注意：以下功能已迁移到 whixp Manager：
/// - Roster 请求/订阅 → RosterManager
/// - Bookmarks 请求 → BookmarksManager
library;

import 'package:whixp/whixp.dart' as whixp;

/// 同步序列化器
class SyncSerializer {
  /// MAM 实例，用于创建过滤器
  final whixp.MAM _mam = const whixp.MAM();

  /// 序列化单聊 MAM 查询
  ///
  /// XEP-0313: Message Archive Management
  /// 查询用户自己的 archive，使用 with 过滤对方 bareJid
  ///
  /// [with_]: 对方的 bareJid（如 user@server.com）
  ///
  /// 时间过滤参数:
  /// - [before]: 结束时间（获取此时间之前的消息）
  /// - [after]: 开始时间（获取此时间之后的消息）
  ///
  /// RSM 分页参数:
  /// - [beforeId]: 获取此消息 ID 之前的消息（向后翻页，获取更旧的）
  ///   传空字符串 '' 表示从最新开始
  /// - [afterId]: 获取此消息 ID 之后的消息（向前翻页，获取更新的）
  whixp.IQ serializeMamQuery({
    required String with_,
    DateTime? before,
    DateTime? after,
    int max = 50,
    String? beforeId,
    String? afterId,
    String? queryId,
  }) {
    // 使用 whixp MAM.createFilter 创建过滤器
    final filter = _mam.createFilter(
      wth: with_,
      start: after?.toUtc().toIso8601String(),
      end: before?.toUtc().toIso8601String(),
    );

    // 使用 whixp RSMSet 创建分页参数
    final rsm = whixp.RSMSet(
      max: max,
      before: beforeId, // null=不设置, ''=从最新, 'id'=此id之前
      after: afterId?.isNotEmpty == true ? afterId : null,
    );

    // 创建 MAMQuery
    final query = whixp.MAMQuery(form: filter, rsm: rsm);

    // 构建 IQ stanza（发送到自己的 archive）
    // 如果提供了 queryId，使用它作为 IQ id；否则自动生成
    final iq = queryId != null
        ? (whixp.IQ()..id = queryId)
        : whixp.IQ(generateID: true);
    return iq
      ..type = 'set'
      ..payload = query;
  }

  /// 序列化群聊 (MUC) MAM 查询
  ///
  /// XEP-0313 + XEP-0045: 查询群聊房间的 archive
  /// IQ 发送到群聊房间的 bareJid，不需要 with 过滤器
  ///
  /// [mucBareJid]: 群聊房间的 bareJid（如 room@conference.server.com）
  ///
  /// 时间过滤参数:
  /// - [before]: 结束时间（获取此时间之前的消息）
  /// - [after]: 开始时间（获取此时间之后的消息）
  ///
  /// RSM 分页参数:
  /// - [beforeId]: 获取此消息 ID 之前的消息（向后翻页）
  ///   传空字符串 '' 表示从最新开始
  /// - [afterId]: 获取此消息 ID 之后的消息（向前翻页）
  whixp.IQ serializeMucMamQuery({
    required String mucBareJid,
    DateTime? before,
    DateTime? after,
    int max = 50,
    String? beforeId,
    String? afterId,
    String? queryId,
  }) {
    // MUC MAM 不需要 with 过滤器，只需要时间过滤
    final filter = _mam.createFilter(
      start: after?.toUtc().toIso8601String(),
      end: before?.toUtc().toIso8601String(),
    );

    // 使用 whixp RSMSet 创建分页参数
    final rsm = whixp.RSMSet(
      max: max,
      before: beforeId, // null=不设置, ''=从最新, 'id'=此id之前
      after: afterId?.isNotEmpty == true ? afterId : null,
    );

    // 创建 MAMQuery
    final query = whixp.MAMQuery(form: filter, rsm: rsm);

    // 构建 IQ stanza，发送到群聊房间
    // 如果提供了 queryId，使用它作为 IQ id；否则自动生成
    final iq = queryId != null
        ? (whixp.IQ()..id = queryId)
        : whixp.IQ(generateID: true);
    return iq
      ..type = 'set'
      ..to = whixp.JabberID(mucBareJid)
      ..payload = query;
  }

  /// 序列化单聊 MAM Metadata 查询
  ///
  /// XEP-0313: 查询 archive 的元数据（首条/末条消息信息）
  /// 用于 Gap Detection：获取服务器最新的 stanzaId
  whixp.IQ serializeMamMetadataQuery() {
    return whixp.IQ(generateID: true)
      ..type = 'get'
      ..payload = const whixp.MAMMetadata();
  }

  /// 序列化群聊 (MUC) MAM Metadata 查询
  ///
  /// XEP-0313 + XEP-0045: 查询群聊房间 archive 的元数据
  ///
  /// [mucBareJid]: 群聊房间的 bareJid
  whixp.IQ serializeMucMamMetadataQuery({required String mucBareJid}) {
    return whixp.IQ(generateID: true)
      ..type = 'get'
      ..to = whixp.JabberID(mucBareJid)
      ..payload = const whixp.MAMMetadata();
  }
}
