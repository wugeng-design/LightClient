/// 聊天历史消息分页 Mixin
///
/// Phase 12.1.6: 下拉加载更多（历史消息分页）
///
/// 功能：
/// - 跟踪最旧消息 ID
/// - 实现 onEndReached 回调
/// - 分页查询历史消息
/// - 插入到列表顶部（无动画）
import 'package:flutter/foundation.dart' show protected;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/im_logger.dart';
import '../../../core/jid_helper.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../domain/entities/im_message.dart';
import '../../../domain/entities/group_member.dart' show ImGroupMember;
import '../../providers/usecase_providers.dart';
import '../../providers/group_members_provider.dart' show groupMemberMapProvider;
import '../../mappers/message_mapper.dart' show MessageMapper, GroupMemberResolver;
import '../../utils/date_separator_helper.dart';
import '../../providers/connection_provider.dart' show connectedImJidProvider;
import 'chat_detail_base.dart';

/// 历史消息分页 Mixin
///
/// 使用方式：
/// ```dart
/// class _ChatDetailPageState extends ChatDetailStateBase<ChatDetailPage>
///     with ChatPaginationMixin {
///   // ...
/// }
/// ```
mixin ChatPaginationMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {
  // ===========================================================================
  // 分页状态
  // ===========================================================================

  /// 是否还有更多历史消息
  bool _hasMoreHistory = true;

  /// 是否正在加载历史消息
  bool _isLoadingHistory = false;

  /// 最旧消息的 ID（用于分页查询）
  String? _oldestMessageId;

  /// 每次加载的消息数量
  static const int _pageSize = 20;

  // ===========================================================================
  // 公开方法
  // ===========================================================================

  /// 是否还有更多历史消息
  bool get hasMoreHistory => _hasMoreHistory;

  /// 是否正在加载历史消息
  bool get isLoadingHistory => _isLoadingHistory;

  /// 更新最旧消息 ID（从消息列表中）
  ///
  /// 传入按时间升序排列的原始消息列表
  void updateOldestMessageId(List<ImMessage> messages) {
    if (messages.isNotEmpty) {
      // 按时间升序排列后，第一条是最旧的
      _oldestMessageId = messages.first.id;
    }
  }

  /// 加载更多历史消息
  ///
  /// 当用户滚动到顶部时触发（onEndReached 回调）
  ///
  /// 流程：
  /// 1. 检查是否可以加载更多
  /// 2. 从 MessageRepository 获取更旧的消息
  /// 3. 转换为 flutter_chat_core 格式
  /// 4. 插入到列表顶部（index: 0, animated: false）
  Future<void> loadMoreHistory() async {
    // 1. 检查是否可以加载
    if (!_hasMoreHistory || _isLoadingHistory || _oldestMessageId == null) {
      return;
    }

    _isLoadingHistory = true;

    try {
      // 2. 从 Repository 获取更旧的消息
      final messageRepository = ref.read(messageRepositoryProvider);
      final olderMessages = await messageRepository.getMessages(
        conversationId,
        limit: _pageSize,
        beforeMessageId: _oldestMessageId,
      );

      // 3. 检查是否还有更多
      if (olderMessages.isEmpty) {
        _hasMoreHistory = false;
        _isLoadingHistory = false;
        return;
      }

      // 如果返回数量少于请求数量，说明没有更多了
      if (olderMessages.length < _pageSize) {
        _hasMoreHistory = false;
      }

      // 4. 更新最旧消息 ID（列表已按时间倒序，最后一条是最旧的）
      _oldestMessageId = olderMessages.last.id;

      // 5. 转换为 flutter_chat_core 消息格式
      // Phase 17.4: 使用真实 XMPP JID
      final currentUserBareJid = ref.read(connectedImJidProvider) ?? '';

      // 按时间升序排列（最老的在前）
      olderMessages.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      // 构建群成员解析器（群聊时使用，用于判断 isSentByMe）
      final groupMemberResolver = _buildGroupMemberResolver();

      var chatMessages = MessageMapper.toChatCoreMessages(
        olderMessages,
        currentUserBareJid,
        groupMemberResolver: groupMemberResolver,
      );

      // 插入日期分隔符
      chatMessages = DateSeparatorHelper.insertDateSeparators(
        chatMessages,
        currentUserBareJid,
      );

      // 🔧 修复：reversed: true 模式下保持 ASC 排序
      // 不需要反转，历史消息插入到列表开头（= 视觉顶部）
      if (chatController != null && chatMessages.isNotEmpty) {
        // 转换为 InMemoryChatController 以使用 animated 参数
        final controller = chatController as chat_core.InMemoryChatController;
        await controller.insertAllMessages(
          chatMessages,
          index: 0, // 插入到列表开头 = 视觉顶部（reversed: true 时）
          animated: false, // 重要：分页加载不需要动画
        );
      }
    } catch (e) {
      imLogError('加载历史消息失败', tag: 'Pagination', error: e);
      // 可选：显示错误提示（由主类实现）
      onPaginationError(e);
    } finally {
      _isLoadingHistory = false;
    }
  }

  /// 分页加载出错回调（子类可覆盖）
  @protected
  void onPaginationError(dynamic error) {
    // 默认空实现，子类可覆盖显示 SnackBar 等
  }

  // ===========================================================================
  // 群成员解析（用于 isSentByMe 判断）
  // ===========================================================================

  /// 构建群成员解析器
  ///
  /// 用于 [MessageMapper.toChatCoreMessages] 解析群聊消息的发送者身份
  ///
  /// 返回一个函数，该函数：
  /// - 输入：发送者昵称（occupant JID 的 resource 部分）
  /// - 输出：发送者的真实 bare JID（如果能解析），或 null（匿名/未找到）
  ///
  /// 单聊时返回 null（不需要解析）
  GroupMemberResolver? _buildGroupMemberResolver() {
    // 单聊不需要解析器
    if (!isGroupChat) {
      return null;
    }

    // 群聊：返回基于 GroupMembers 的解析器
    return (String nickname) {
      final member = _findGroupMemberByNickname(nickname);

      // 未找到成员
      if (member == null) {
        return null;
      }

      // 匿名成员：memberXmppJid 是 occupant JID，无法获取真实 bare JID
      if (member.isAnonymous) {
        return null;
      }

      // 非匿名成员：返回真实 bare JID
      return JidHelper.normalizeBareJid(member.memberXmppJid);
    };
  }

  /// 通过 XMPP 昵称查找群成员
  ///
  /// XMPP 昵称 = occupant JID 的 resource 部分 = 用户入群时使用的昵称
  ///
  /// 匹配逻辑：
  /// 1. 优先按 memberJid 的 localpart 匹配（因为入群昵称 = JID localpart）
  /// 2. 如果匹配失败，尝试按 nickname 字段匹配（兼容旧数据）
  ImGroupMember? _findGroupMemberByNickname(String xmppNickname) {
    final membersMapAsync = ref.read(groupMemberMapProvider(conversationId));
    return membersMapAsync.whenOrNull(
      data: (membersMap) {
        // 优先按 memberJid 的 localpart 匹配
        for (final member in membersMap.values) {
          final memberLocalpart = JidHelper.getJidLocalpart(member.memberXmppJid);
          if (memberLocalpart == xmppNickname) {
            return member;
          }
        }
        // 兼容：按 nickname 字段匹配（旧数据或特殊配置）
        for (final member in membersMap.values) {
          if (member.nickname == xmppNickname) {
            return member;
          }
        }
        return null;
      },
    );
  }
}
