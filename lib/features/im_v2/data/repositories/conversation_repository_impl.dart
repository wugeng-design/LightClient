import '../../core/utils/jid_helper.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/conversation_repository.dart';
import '../../presentation/services/im_user_info_service.dart' show SyncMode;
import '../infrastructure/database/daos/conversations_dao.dart';
import '../infrastructure/database/daos/groups_dao.dart';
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
  /// v2.6 班级群优化：优先使用班级成员接口
  /// - 班级群：调用 /api/v1/classes/{classId}/members（一次性获取所有成员）
  /// - 非班级 JID：通过 batch-jid 接口补充
  ///
  /// v2.6.1 防抖优化：避免频繁触发
  /// - 会话列表首次加载：同步所有班级群（合理）
  /// - 进入群聊详情页标记已读：不应该再次同步（防抖）
  ///
  /// [conversations] 基础会话列表（无联系人/群组信息）
  /// [contactRepository] 联系人仓库（从 Provider 传入，确保最新实例）
  /// [groupsDao] 群组 DAO（从 Provider 传入，确保最新实例）
  /// [imUserInfoService] IM 用户信息服务（用于班级群成员同步）
  /// [currentUserUid] 当前用户 UID
  ///
  /// 返回增强后的会话列表
  static Future<List<Conversation>> enrichConversations({
    required List<Conversation> conversations,
    required ContactRepository? contactRepository,
    required GroupsDao? groupsDao,
    required dynamic imUserInfoService, // ImUserInfoService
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

    // v2.7.1 重构：单聊用户信息获取策略
    //
    // 问题：之前只读本地缓存，缓存未命中时触发懒加载（防抖队列）
    // 但 ImUserCache 变化不会触发 conversationProvider 刷新，导致 UI 不更新
    //
    // 解决方案：使用 ImUserInfoService.syncUserInfoByJids 同步获取
    // - 内部先查缓存，缓存未命中调用 batch-jid API
    // - 同步等待结果，立即拿到数据用于 UI 显示
    //
    // 设计考量：
    // - 单聊数量通常 < 20，同步获取不会明显阻塞
    // - 群聊使用 ensureGroupMembersInfo（班级群成员可能很多，有缓存机制）
    Map<String, dynamic> contactsMap = {};
    if (imUserInfoService != null && singleChatJids.isNotEmpty) {
      try {
        // 使用 ImUserInfoService 同步获取单聊用户信息
        // 内部会先查缓存，缓存未命中再调用 batch-jid API
        contactsMap = await imUserInfoService.syncUserInfoByJids(singleChatJids);
      } catch (e) {
        // 数据库关闭等错误：跳过，使用空 map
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
        // 群组查询失败：跳过
      }
    }

    // v2.6.1 优化：班级群成员同步（会话列表加载时）
    //
    // 设计决策：
    // - ✅ 会话列表首次加载时同步所有班级群成员（合理，用户可接受）
    // - ❌ 进入群聊详情页标记已读时不应该再触发（避免扩大化）
    //
    // 实现：使用 30 分钟被动缓存（ImUserInfoService SyncMode.passive）
    // - 缓存命中：跳过 API 调用
    // - 缓存过期：重新同步
    //
    // 优势：
    // 1. 会话列表可以提前显示成员昵称（异步加载，不阻塞）
    // 2. 进入群聊详情页时不会触发重复同步（30分钟缓存保护）
    // 3. 精准按需：进入群聊详情页时单独同步当前群（SyncMode.active 1分钟缓存）
    if (imUserInfoService != null && groupsMap.isNotEmpty) {
      for (final entry in groupsMap.entries) {
        final roomBareJid = entry.key;
        final group = entry.value;

        // 检查是否是班级群（有 classId）
        if (group.classId != null) {
          try {
            // 调用班级成员接口（被动同步：30分钟缓存，带短超时：1s）
            // 超时或失败不影响后续流程，会回退到懒加载
            await imUserInfoService
                .ensureGroupMembersInfo(
                  roomBareJid,
                  mode: SyncMode.passive, // 会话列表加载，30分钟缓存
                )
                .timeout(
                  const Duration(seconds: 1),
                  onTimeout: () => 0, // 超时不阻塞流程
                );
          } catch (e) {
            // 班级群成员同步失败：不阻塞流程
          }
        }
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
        // 联系人信息：ImContactsData
        name = contactInfo.nickname ?? name;
        avatarUrl = contactInfo.avatar ?? avatarUrl;
      }

      if (groupInfo != null) {
        // 群组信息：Group（只有 name，没有 avatar 字段）
        // 群头像由 GroupAvatarService 单独处理（九宫格成员头像）

        // v2.7: 班级群与普通群的名称处理分离
        // ⭐ 严格判断：classId 不为 null（v11: int? 类型，不需要 isNotEmpty）
        if (groupInfo.classId != null) {
          // 班级群：必须使用业务侧名称（businessName），不回退到 XMPP name
          // 业务保证：有 classId 必有 businessName（className）
          if (groupInfo.businessName != null && groupInfo.businessName!.isNotEmpty) {
            name = groupInfo.businessName!;
          } else {
            // businessName 未同步时的 fallback：避免显示 class39 这种 localPart
            // 检查 groupInfo.xmppName 是否看起来像 localPart（纯数字或 classXX 格式）
            final xmppName = groupInfo.xmppName;
            if (xmppName.startsWith('class') || int.tryParse(xmppName) != null) {
              // 是 localPart 格式，使用友好名称
              name = '班级群 ${groupInfo.classId}';
            } else {
              // 不是 localPart，可能是有意义的名称，使用它
              name = xmppName;
            }
          }
        } else {
          // 非班级群：使用 XMPP xmppName
          // TODO(business-name): 群名应从业务 API 获取，xmppName 可能是 JID localpart
          name = groupInfo.xmppName;
        }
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
    bool force = false,
  }) async {
    await _dao.updateLastMessage(conversationBareJid, lastMessageBody, lastMessageTimestamp, force: force);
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
