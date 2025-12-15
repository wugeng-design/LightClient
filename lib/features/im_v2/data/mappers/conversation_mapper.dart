import 'package:drift/drift.dart';
import '../../core/jid_helper.dart';
import '../../domain/entities/contact_info.dart';
import '../../domain/entities/conversation.dart' as domain;
import '../database/app_database.dart' as db;

/// 会话数据映射器
///
/// 负责 Drift 数据库模型 ↔ Domain 实体的转换
///
/// 命名约定:
/// - Drift model: db.Conversation (来自 app_database.g.dart)
/// - Domain entity: domain.Conversation (来自 domain/entities/conversation.dart)
class ConversationMapper {
  /// Drift → Domain
  ///
  /// 将数据库模型转换为领域实体
  ///
  /// 字段映射:
  /// - jid → id
  /// - lastMessageBody → lastMessage
  /// - lastMessageTimestamp (int毫秒) → lastMessageTime (DateTime UTC)
  /// - draft (空字符串 → null)
  ///
  /// Phase 11-B: 集成 ContactInfo 获取真实的 name 和 avatarUrl
  /// Phase 17: 集成 Group 获取群聊名称
  ///
  /// 参数:
  /// - dbConv: 数据库会话记录
  /// - contactInfo: 联系人信息（单聊时使用）
  /// - groupInfo: 群组信息（群聊时使用，类型为 db.Group）
  static domain.Conversation toDomain(
    db.Conversation dbConv, [
    ContactInfo? contactInfo,
    dynamic groupInfo, // db.Group from GroupsDao.getGroup()
  ]) {
    // 优先使用群名（群聊）或联系人昵称（单聊）
    String name;
    if (JidHelper.isGroupJid(dbConv.bareJid) && groupInfo != null) {
      // 群聊：使用群组名称
      name = (groupInfo as db.Group).name;
    } else if (contactInfo != null) {
      // 单聊：使用联系人昵称
      name = contactInfo.nickname;
    } else {
      // 兜底：从 JID 提取
      name = _extractNameFromJid(dbConv.bareJid);
    }

    return domain.Conversation(
      id: dbConv.bareJid,
      name: name,
      avatarUrl: contactInfo?.avatar, // 真实头像 URL（群头像暂不支持）
      lastMessage: dbConv.lastMessageBody.isEmpty ? null : dbConv.lastMessageBody,
      lastMessageTime: DateTime.fromMillisecondsSinceEpoch(
        dbConv.lastMessageTimestamp,
        isUtc: true,
      ),
      unreadCount: dbConv.unreadCount,
      isPinned: dbConv.isPinned,
      isMuted: dbConv.isMuted,
      isGroup: JidHelper.isGroupJid(dbConv.bareJid),
      draft: dbConv.draft.isEmpty ? null : dbConv.draft,
    );
  }

  /// Domain → Drift Companion (用于插入/更新)
  ///
  /// 注意: 不包含 updatedAt，由数据库自动设置
  static db.ConversationsCompanion toCompanion(domain.Conversation domainConv) {
    return db.ConversationsCompanion(
      bareJid: Value(domainConv.id),
      lastMessageBody: Value(domainConv.lastMessage ?? ''),
      lastMessageTimestamp: Value(domainConv.lastMessageTime.millisecondsSinceEpoch),
      unreadCount: Value(domainConv.unreadCount),
      isPinned: Value(domainConv.isPinned),
      isMuted: Value(domainConv.isMuted),
      draft: Value(domainConv.draft ?? ''),
    );
  }

  /// 批量转换 Drift → Domain
  static List<domain.Conversation> toDomainList(List<db.Conversation> dbConvList) {
    return dbConvList.map(toDomain).toList();
  }

  /// 从 JID 提取显示名称（临时方案）
  ///
  /// TODO: 等业务通讯录 API 完成后，改为从 ContactInfo 获取真实名称
  ///
  /// 规则:
  /// - user@server.com → user
  /// - room@conference.server.com → room
  static String _extractNameFromJid(String bareJid) {
    return JidHelper.getJidLocalpart(bareJid) ?? bareJid;
  }

}
