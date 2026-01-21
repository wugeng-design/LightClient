/// 聊天历史消息分页 Mixin
///
/// Phase 12.1.6: 下拉加载更多（历史消息分页）
/// Phase 3 MAM Catchup: 服务器历史消息加载
///
/// 功能：
/// - 跟踪最旧消息 ID
/// - 实现 onEndReached 回调
/// - 分页查询历史消息
/// - 插入到列表顶部（无动画）
/// - Phase 3: 检测服务器是否有更多历史消息
/// - Phase 3: 支持从服务器加载更多历史
import 'package:flutter/foundation.dart' show protected;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../domain/entities/im_message.dart';
import '../../../domain/entities/group_member.dart' show ImGroupMember;
import '../../providers/usecase_providers.dart';
import '../../providers/group/group_members_provider.dart' show groupMemberMapProvider;
import '../../../domain/usecases/sync/sync_usecases.dart' show RequestHistoryParams;
import '../../mappers/message_mapper.dart' show MessageMapper, GroupMemberResolver;
import '../../utils/date_separator_helper.dart';
import '../../providers/connection/connection_provider.dart' show connectedImJidProvider;
import 'chat_detail_base.dart';
import 'chat_message_list_mixin.dart' show ChatRefreshCapable;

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
    on ChatDetailStateBase<T>
    implements ChatRefreshCapable {
  // ===========================================================================
  // 分页状态
  // ===========================================================================

  /// 是否还有更多本地历史消息
  bool _hasMoreHistory = true;

  /// 是否正在加载历史消息
  bool _isLoadingHistory = false;

  /// 最旧消息的 ID（用于分页查询）
  String? _oldestMessageId;

  /// 每次加载的消息数量
  static const int _pageSize = 20;

  // ===========================================================================
  // Phase 3: 服务器历史消息状态
  // ===========================================================================

  /// 服务器是否还有更多历史消息
  ///
  /// 当本地消息耗尽但服务器还有更多消息时为 true
  /// UI 应显示"加载更多历史"按钮
  bool _hasMoreOnServer = false;

  /// 是否正在从服务器加载历史消息
  bool _isLoadingFromServer = false;

  // ===========================================================================
  // 公开方法
  // ===========================================================================

  /// 是否还有更多本地历史消息
  bool get hasMoreHistory => _hasMoreHistory;

  /// 是否正在加载历史消息
  bool get isLoadingHistory => _isLoadingHistory;

  // ===========================================================================
  // Phase 3: 服务器历史消息公开属性
  // ===========================================================================

  /// 服务器是否还有更多历史消息
  ///
  /// 当本地消息耗尽但服务器还有更多消息时为 true
  /// UI 应在此时显示"加载更多历史"按钮
  bool get hasMoreOnServer => _hasMoreOnServer;

  /// 是否正在从服务器加载历史消息
  bool get isLoadingFromServer => _isLoadingFromServer;

  /// 是否需要显示"加载更多历史"按钮
  ///
  /// 条件：
  /// 1. 本地消息已全部加载（!hasMoreHistory）
  /// 2. 服务器还有更多消息（hasMoreOnServer）
  /// 3. 当前没有正在加载（!isLoadingFromServer）
  bool get shouldShowLoadMoreFromServer =>
      !_hasMoreHistory && _hasMoreOnServer && !_isLoadingFromServer;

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

        // Phase 3: 本地消息耗尽，检查服务器是否有更多
        await _checkServerHasMoreHistory();
        return;
      }

      // 如果返回数量少于请求数量，说明没有更多了
      if (olderMessages.length < _pageSize) {
        _hasMoreHistory = false;
        // Phase 3: 本地消息耗尽，检查服务器是否有更多
        await _checkServerHasMoreHistory();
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
  // Phase 3: 服务器历史消息加载
  // ===========================================================================

  /// 检查服务器是否还有更多历史消息
  ///
  /// 当本地消息耗尽时调用，读取 hasMessagesLeftOnServer 状态
  Future<void> _checkServerHasMoreHistory() async {
    try {
      final hasMoreAsync = ref.read(hasMessagesLeftOnServerProvider(conversationId));

      // FutureProvider 可能还在加载中，需要等待结果
      final hasMore = await hasMoreAsync.when(
        data: (value) async => value,
        loading: () async {
          // 等待 Provider 加载完成
          final result = await ref
              .read(hasMessagesLeftOnServerProvider(conversationId).future);
          return result;
        },
        error: (_, __) async => false,
      );

      if (hasMore != _hasMoreOnServer) {
        _hasMoreOnServer = hasMore;
        // 通知 UI 更新（如果需要）
        if (mounted) {
          onServerHistoryStateChanged(hasMore);
        }
        imLog(
          'Phase 3: 服务器历史状态更新 hasMoreOnServer=$hasMore',
          tag: 'Pagination',
        );
      }
    } catch (e) {
      imLogWarn('检查服务器历史状态失败', tag: 'Pagination', error: e);
      // 失败时保持原状态
    }
  }

  /// 从服务器加载更多历史消息
  ///
  /// 当用户点击"加载更多历史"按钮时调用
  ///
  /// 流程：
  /// 1. 调用 loadMoreServerHistoryProvider 触发 MAM 同步
  /// 2. 同步完成后，新消息会通过 EventBus 通知
  /// 3. UI 需要监听消息变化或刷新消息列表
  ///
  /// 返回：创建的任务 ID，失败返回 -1
  Future<int> loadMoreFromServer() async {
    if (_isLoadingFromServer) {
      imLogWarn('已在加载服务器历史，跳过', tag: 'Pagination');
      return -1;
    }

    _isLoadingFromServer = true;
    onServerHistoryLoadingChanged(true);

    try {
      imLog('Phase 3: 开始从服务器加载更多历史...', tag: 'Pagination');

      final loadMore = ref.read(loadMoreServerHistoryProvider(conversationId));
      final taskId = await loadMore();

      if (taskId > 0) {
        imLogSuccess('Phase 3: MAM 同步任务已创建 taskId=$taskId', tag: 'Pagination');

        // 同步任务创建成功后，重置状态让 UI 可以再次加载
        // 注意：实际消息会通过 EventBus 异步到达
        _hasMoreHistory = true; // 重置本地分页状态，允许继续分页
      } else {
        imLogWarn('Phase 3: 创建 MAM 同步任务失败', tag: 'Pagination');
      }

      return taskId;
    } catch (e) {
      imLogError('从服务器加载历史失败', tag: 'Pagination', error: e);
      onServerHistoryLoadError(e);
      return -1;
    } finally {
      _isLoadingFromServer = false;
      onServerHistoryLoadingChanged(false);

      // 重新检查服务器状态（同步完成后可能已更新）
      await _refreshServerHistoryState();
    }
  }

  /// 刷新服务器历史状态
  ///
  /// 同步完成后调用，更新 hasMessagesLeftOnServer 状态
  Future<void> _refreshServerHistoryState() async {
    // 使 Provider 失效，强制重新获取
    ref.invalidate(hasMessagesLeftOnServerProvider(conversationId));
    await _checkServerHasMoreHistory();
  }

  /// 服务器历史状态变化回调（子类可覆盖）
  ///
  /// 当 hasMoreOnServer 状态变化时调用
  /// 子类可覆盖此方法来触发 setState 更新 UI
  @protected
  void onServerHistoryStateChanged(bool hasMore) {
    // 默认空实现，子类可覆盖
  }

  /// 服务器历史加载状态变化回调（子类可覆盖）
  ///
  /// 当 isLoadingFromServer 状态变化时调用
  @protected
  void onServerHistoryLoadingChanged(bool isLoading) {
    // 默认空实现，子类可覆盖
  }

  /// 服务器历史加载错误回调（子类可覆盖）
  @protected
  void onServerHistoryLoadError(dynamic error) {
    // 默认空实现，子类可覆盖显示错误提示
  }

  // ===========================================================================
  // 下拉刷新：从服务器拉取最新消息
  // ===========================================================================

  /// 是否正在刷新
  bool _isRefreshing = false;

  /// 是否正在刷新
  bool get isRefreshing => _isRefreshing;

  /// 从服务器拉取最新消息（下拉刷新）
  ///
  /// 调用 MAM 同步拉取该会话的历史消息。
  /// 与 loadMoreFromServer() 不同，这个方法用于用户主动刷新，
  /// 拉取所有服务器上的消息（不限制 beforeTime）。
  ///
  /// 返回：创建的任务 ID，失败返回 -1
  @override
  Future<int> refreshFromServer() async {
    if (_isRefreshing) {
      imLogWarn('已在刷新中，跳过', tag: 'Pagination');
      return -1;
    }

    _isRefreshing = true;
    onRefreshingChanged(true);

    try {
      imLog('🔄 开始从服务器刷新消息...', tag: 'Pagination');

      final useCase = ref.read(requestConversationHistoryUseCaseProvider);

      // 不指定 beforeTime，拉取所有可用的历史消息
      final result = await useCase.execute(
        RequestHistoryParams(
          conversationBareJid: conversationId,
          beforeTime: null, // 不限制时间，拉取所有
        ),
      );

      final taskId = result.fold(
        onSuccess: (id) => id,
        onFailure: (_) => -1,
      );

      if (taskId > 0) {
        imLogSuccess('🔄 MAM 刷新任务已创建 taskId=$taskId', tag: 'Pagination');
        // 重置本地分页状态，允许继续分页
        _hasMoreHistory = true;
      } else {
        imLogWarn('🔄 创建 MAM 刷新任务失败', tag: 'Pagination');
      }

      return taskId;
    } catch (e) {
      imLogError('刷新失败', tag: 'Pagination', error: e);
      onRefreshError(e);
      return -1;
    } finally {
      _isRefreshing = false;
      onRefreshingChanged(false);
    }
  }

  /// 刷新状态变化回调（子类可覆盖）
  @protected
  void onRefreshingChanged(bool isRefreshing) {
    // 默认空实现，子类可覆盖
  }

  /// 刷新错误回调（子类可覆盖）
  @protected
  void onRefreshError(dynamic error) {
    // 默认空实现，子类可覆盖显示错误提示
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

      // 🔧 修复：检查 memberXmppJid 是否为空，避免 ArgumentError
      if (member.memberXmppJid.isEmpty) {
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
