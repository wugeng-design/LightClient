/// 消息数据映射器
///
/// 负责 Drift 数据库模型 ↔ Domain 实体的转换
///
/// 架构位置: Data 层
/// - 将 Drift 依赖隔离在 Data 层
/// - Domain 实体保持纯净，不依赖任何框架
///
/// 命名约定:
/// - Drift model: db.Message (来自 app_database.g.dart)
/// - Domain entity: ImMessage (来自 domain/entities/im_message.dart)
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/utils/jid_helper.dart';
import '../../domain/entities/im_message.dart';
import '../infrastructure/database/app_database.dart' as db;

/// 消息映射器
///
/// 提供 ImMessage ↔ Drift Message 的转换
class MessageMapper {
  const MessageMapper._();

  /// Domain → Drift Companion (用于数据库写入)
  ///
  /// 将业务实体转换为数据库可以接受的格式：
  /// - 枚举 → 字符串
  /// - 嵌套对象 → 扁平字段
  /// - DateTime → 毫秒时间戳
  static db.MessagesCompanion toCompanion(ImMessage message) {
    // 🔧 JID 规范化：确保存储时 JID 小写化，与查询时一致
    // - fromJid: 使用 normalizeJid 保留 resource（群聊占用者 JID）
    // - toJid: 使用 normalizeBareJid 转为裸 JID
    // - 空字符串跳过规范化（某些群聊回显消息 toJid 可能为空）
    final normalizedFromJid = message.fromJid.isNotEmpty
        ? JidHelper.normalizeJid(message.fromJid)
        : message.fromJid;
    final normalizedToJid = message.toJid.isNotEmpty
        ? JidHelper.normalizeBareJid(message.toJid)
        : message.toJid;

    return db.MessagesCompanion(
      id: Value(message.id),
      fromJid: Value(normalizedFromJid),
      toJid: Value(normalizedToJid),
      body: Value(message.body),
      timestamp: Value(message.timestamp.millisecondsSinceEpoch),
      type: Value(message.type),
      isRead: Value(message.isRead),
      isSentByMe: Value(message.isSentByMe),
      status: Value(message.status.name),
      errorMessage: Value(message.errorMessage),
      senderNickname: Value(message.senderNickname),
      contentType: Value(message.contentType.name),
      // 媒体信息（嵌套 → 扁平）
      fileUrl: Value(message.media?.fileUrl),
      localFilePath: Value(message.media?.localFilePath),
      fileName: Value(message.media?.fileName),
      fileSize: Value(message.media?.fileSize),
      mimeType: Value(message.media?.mimeType),
      thumbnailUrl: Value(message.media?.thumbnailUrl),
      localThumbnailPath: Value(message.media?.localThumbnailPath),
      mediaWidth: Value(message.media?.mediaWidth),
      mediaHeight: Value(message.media?.mediaHeight),
      mediaDuration: Value(message.media?.mediaDuration),
      audioWaveform: Value(
        message.media?.audioWaveform != null
            ? jsonEncode(message.media!.audioWaveform)
            : null,
      ),
      // 编辑/撤回
      isEdited: Value(message.isEdited),
      originalMessageId: Value(message.originalMessageId),
      isRetracted: Value(message.isRetracted),
      lastEditedAt: Value(message.lastEditedAt?.millisecondsSinceEpoch),
      // 回复信息（嵌套 → 扁平）
      replyToId: Value(message.reply?.replyToId),
      replyToBody: Value(message.reply?.replyToBody),
      replyToSenderName: Value(message.reply?.replyToSenderName),
      // MAM stanza-id
      stanzaId: Value(message.stanzaId),
      stanzaIdBy: Value(message.stanzaIdBy),
      // 创建时间
      createdAt: Value(message.createdAt),
      // 软删除标记
      isDeleted: Value(message.isDeleted),
    );
  }

  /// Drift → Domain (用于数据库读取)
  ///
  /// 将数据库查询结果转换为业务实体：
  /// - 字符串 → 枚举
  /// - 扁平字段 → 嵌套对象
  /// - 毫秒时间戳 → DateTime
  static ImMessage toDomain(db.Message row) {
    return ImMessage(
      id: row.id,
      fromJid: row.fromJid,
      toJid: row.toJid,
      body: row.body,
      timestamp: DateTime.fromMillisecondsSinceEpoch(row.timestamp),
      type: row.type,
      isRead: row.isRead,
      isSentByMe: row.isSentByMe,
      status: MessageStatus.values.byName(row.status),
      errorMessage: row.errorMessage,
      senderNickname: row.senderNickname,
      contentType: MessageContentType.values.byName(row.contentType),
      // 媒体信息（扁平 → 嵌套）
      // 注意：fileUrl 可能为空字符串（发送中），但 localFilePath 有值
      // 需要同时检查 fileUrl 和 localFilePath
      media: _hasMediaInfo(row)
          ? MessageMediaInfo(
              fileUrl: row.fileUrl ?? '',
              localFilePath: row.localFilePath,
              fileName: row.fileName,
              fileSize: row.fileSize,
              mimeType: row.mimeType,
              thumbnailUrl: row.thumbnailUrl,
              localThumbnailPath: row.localThumbnailPath,
              mediaWidth: row.mediaWidth,
              mediaHeight: row.mediaHeight,
              mediaDuration: row.mediaDuration,
              audioWaveform: row.audioWaveform != null
                  ? (jsonDecode(row.audioWaveform!) as List<dynamic>)
                      .map((e) => (e as num).toDouble())
                      .toList()
                  : null,
            )
          : null,
      // 编辑/撤回
      isEdited: row.isEdited,
      originalMessageId: row.originalMessageId,
      isRetracted: row.isRetracted,
      lastEditedAt: row.lastEditedAt != null
          ? DateTime.fromMillisecondsSinceEpoch(row.lastEditedAt!)
          : null,
      // 回复信息（扁平 → 嵌套）
      reply: row.replyToId != null
          ? MessageReplyInfo(
              replyToId: row.replyToId!,
              replyToBody: row.replyToBody,
              replyToSenderName: row.replyToSenderName,
            )
          : null,
      // MAM stanza-id
      stanzaId: row.stanzaId,
      stanzaIdBy: row.stanzaIdBy,
      // 创建时间
      createdAt: row.createdAt,
      // 软删除标记
      isDeleted: row.isDeleted,
    );
  }

  /// 检查数据库行是否包含媒体信息
  ///
  /// 当 fileUrl 或 localFilePath 任一有值时，认为有媒体信息
  /// 这样可以正确处理发送中（fileUrl 为空但 localFilePath 有值）的情况
  static bool _hasMediaInfo(db.Message row) {
    final hasFileUrl = row.fileUrl != null && row.fileUrl!.isNotEmpty;
    final hasLocalPath = row.localFilePath != null && row.localFilePath!.isNotEmpty;
    return hasFileUrl || hasLocalPath;
  }

  /// 批量转换 Drift → Domain
  static List<ImMessage> toDomainList(List<db.Message> rows) {
    return rows.map(toDomain).toList();
  }
}
