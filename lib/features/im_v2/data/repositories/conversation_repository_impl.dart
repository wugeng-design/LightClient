import '../../core/jid_helper.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/conversation_repository.dart';
import '../database/daos/conversations_dao.dart';
import '../database/daos/groups_dao.dart';
import '../mappers/conversation_mapper.dart';

/// 会话仓库实现
///
/// 使用 Drift 数据库实现会话数据访问
/// 依赖: ConversationsDao (数据访问), ConversationMapper (数据映射)
///
/// Phase 11-B: 集成 ContactRepository 获取真实联系人信息
/// Phase 17: 集成 GroupsDao 获取群聊名称
/// Phase 26: 简化 Repository，异步数据增强逻辑移至 Provider 层
///          - watchConversations() 只做同步映射
///          - enrichConversations() 静态方法供 Provider 调用
class ConversationRepositoryImpl implements ConversationRepository {
  final ConversationsDao _dao;

  /// 构造函数
  ///
  /// Phase 26: 简化参数，GroupsDao/ContactRepository/currentUserUid
  /// 改为通过 enrichConversations() 静态方法的参数传入
  /// 这样 Provider 层可以使用 ref.watch() 获取最新实例
  ConversationRepositoryImpl(this._dao);

  @override
  Stream<List<Conversation>> watchConversations() {
    // Phase 26: 简化 Repository，只做基础映射
    // 异步数据增强（联系人同步、群组信息）移至 Provider 层
    // 这样 Provider 重建时，整个 Stream 转换链都会重建，避免旧引用问题
    return _dao.watchConversations().map((dbConvList) {
      // 基础转换：Drift 实体 → Domain 实体（无联系人/群组信息）
      final conversations = dbConvList.map((dbConv) {
        return ConversationMapper.toDomain(dbConv, null, null);
      }).toList();

      // 排序：置顶优先 → 时间降序
      conversations.sort((a, b) {
        if (a.isPinned != b.isPinned) {
          return a.isPinned ? -1 : 1;
        }
        return b.lastMessageTime.compareTo(a.lastMessageTime);
      });

      return conversations;
    });
  }

  /// 数据增强：填充联系人和群组信息
  ///
  /// Phase 26: 提取为独立方法，供 Provider 层调用
  /// Provider 层可以使用 ref.watch() 获取最新的依赖实例
  ///
  /// [conversations] 基础会话列表（无联系人/群组信息）
  /// [contactRepository] 联系人仓库（从 Provider 传入，确保最新实例）
  /// [groupsDao] 群组 DAO（从 Provider 传入，确保最新实例）
  /// [currentUserUid] 当前用户 UID
  ///
  /// 返回增强后的会话列表
  static Future<List<Conversation>> enrichConversations({
    required List<Conversation> conversations,
    required ContactRepository? contactRepository,
    required GroupsDao? groupsDao,
    required int currentUserUid,
  }) async {
    if (conversations.isEmpty) return conversations;

    // 分类：单聊 vs 群聊
    final singleChatJids = conversations
        .where((conv) => !JidHelper.isGroupJid(conv.id))
        .map((conv) => conv.id)
        .toList();

    final groupBareJids = conversations
        .where((conv) => JidHelper.isGroupJid(conv.id))
        .map((conv) => conv.id)
        .toList();

    // 同步并获取联系人信息（单聊）
    Map<String, dynamic> contactsMap = {};
    if (contactRepository != null && singleChatJids.isNotEmpty) {
      try {
        await contactRepository.syncContactsByJids(
          jids: singleChatJids,
          requesterUid: currentUserUid,
        );
        contactsMap = await contactRepository.getContactsByJids(singleChatJids);
      } catch (e) {
        // 数据库关闭等错误：跳过，使用空 map
        // ignore: avoid_print
        print('📋 [enrichConversations] ⚠️ 联系人同步失败: $e');
      }
    }

    // 获取群组信息（群聊）
    final groupsMap = <String, dynamic>{};
    if (groupsDao != null && groupBareJids.isNotEmpty) {
      try {
        for (final roomBareJid in groupBareJids) {
          final group = await groupsDao.getGroup(roomBareJid);
          if (group != null) {
            groupsMap[roomBareJid] = group;
          }
        }
      } catch (e) {
        // ignore: avoid_print
        print('📋 [enrichConversations] ⚠️ 群组查询失败: $e');
      }
    }

    // 重新映射，填充联系人/群组信息
    return conversations.map((conv) {
      final contactInfo = contactsMap[conv.id];
      final groupInfo = groupsMap[conv.id];

      // 如果没有额外信息，直接返回原对象
      if (contactInfo == null && groupInfo == null) {
        return conv;
      }

      // 有额外信息，更新 name 和 avatarUrl
      String name = conv.name;
      String? avatarUrl = conv.avatarUrl;

      if (contactInfo != null) {
        // 联系人信息：ImUserCacheData
        name = contactInfo.nickname ?? name;
        avatarUrl = contactInfo.avatar ?? avatarUrl;
      }

      if (groupInfo != null) {
        // 群组信息：Group（只有 name，没有 avatar 字段）
        // 群头像由 GroupAvatarService 单独处理（九宫格成员头像）
        name = groupInfo.name;
      }

      return conv.copyWith(
        name: name,
        avatarUrl: avatarUrl,
      );
    }).toList();
  }

  @override
  Future<List<Conversation>> getAllConversations() async {
    final dbConvList = await _dao.getAllConversations();
    final conversations = ConversationMapper.toDomainList(dbConvList);

    // 排序：置顶优先 → 时间降序
    conversations.sort((a, b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      return b.lastMessageTime.compareTo(a.lastMessageTime);
    });

    return conversations;
  }

  @override
  Future<Conversation?> getConversationByJid(String conversationBareJid) async {
    final dbConv = await _dao.getConversationByJid(conversationBareJid);
    return dbConv != null ? ConversationMapper.toDomain(dbConv) : null;
  }

  @override
  Future<void> togglePin(String conversationBareJid) async {
    final conversation = await getConversationByJid(conversationBareJid);
    if (conversation != null) {
      // 使用 updateConversation 更新置顶状态
      final companion = ConversationMapper.toCompanion(
        conversation.copyWith(isPinned: !conversation.isPinned),
      );
      await _dao.updateConversation(companion);
    }
  }

  @override
  Future<void> deleteConversation(String conversationBareJid) async {
    await _dao.deleteConversation(conversationBareJid);
  }

  @override
  Future<void> updateLastMessage({
    required String conversationBareJid,
    required String lastMessageBody,
    required int lastMessageTimestamp,
  }) async {
    await _dao.updateLastMessage(conversationBareJid, lastMessageBody, lastMessageTimestamp);
  }

  @override
  Future<void> incrementUnreadCount(String conversationBareJid) async {
    await _dao.incrementUnreadCount(conversationBareJid);
  }

  @override
  Future<void> resetUnreadCount(String conversationBareJid) async {
    await _dao.resetUnreadCount(conversationBareJid);
  }

  @override
  Future<void> saveDraft(String conversationBareJid, String draft) async {
    await _dao.saveDraft(conversationBareJid, draft);
  }

  @override
  Future<String?> getDraft(String conversationBareJid) async {
    return await _dao.getDraft(conversationBareJid);
  }

  @override
  Future<void> clearDraft(String conversationBareJid) async {
    await _dao.clearDraft(conversationBareJid);
  }

  @override
  Future<void> setMuted(String conversationBareJid, bool isMuted) async {
    final conversation = await getConversationByJid(conversationBareJid);
    if (conversation != null) {
      final companion = ConversationMapper.toCompanion(
        conversation.copyWith(isMuted: isMuted),
      );
      await _dao.updateConversation(companion);
    }
  }
}
