/// 消息列表构建 Mixin
///
/// Phase 12: 聊天核心功能
/// Phase 优化: 代码拆分重构 (2025-12-07)
///
/// 职责：
/// - 构建消息列表 UI
/// - 管理 ChatController
/// - 协调滚动模式和 Builders 工厂
///
/// 相关文件：
/// - [ChatScrollModeMixin] - 滚动状态机
/// - [ChatBuildersFactory] - 消息渲染 Builders
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/im_message.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/business/chat_state_widgets.dart';
import '../../providers/message/messages_provider.dart'
    show conversationMessagesProvider, JumpToMessageParams, jumpToMessagesProvider, preloadMessagesProvider;
import '../../providers/connection/connection_provider.dart' show connectedImJidProvider, connectionProvider;
import '../../providers/user/im_session_provider.dart' show imXmppDomainRequiredProvider;
import '../../../domain/entities/group_member.dart' show ImGroupMember;
import '../../providers/group/group_members_provider.dart'
    show groupMemberNicknameProvider, cachedApiUserProvider, groupMemberMapProvider;
import '../../mappers/message_mapper.dart' show MessageMapper, GroupMemberResolver;
import '../../utils/date_separator_helper.dart';
import 'chat_detail_base.dart';
import 'chat_session_cache.dart';
import 'chat_scroll_mode_mixin.dart';
import 'chat_builders_factory.dart';

/// 消息列表构建 Mixin
///
/// 提供消息列表的构建逻辑，包括：
/// - 消息数据加载和转换
/// - ChatController 管理
/// - 协调 [ChatScrollModeMixin] 和 [ChatBuildersFactory]
///
/// ## 依赖关系
///
/// 此 Mixin 需要与 [ChatScrollModeMixin] 一起使用：
/// ```dart
/// class _ChatDetailPageState extends ChatDetailStateBase<ChatDetailPage>
///     with
///         ChatScrollModeMixin<ChatDetailPage>,
///         ChatMessageListMixin<ChatDetailPage>,
///         // ... 其他 mixins
/// ```
mixin ChatMessageListMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T>, ChatScrollModeMixin<T>
    implements SelectionModeProvider {
  // ===========================================================================
  // 消息列表构建
  // ===========================================================================

  /// 构建消息列表
  Widget buildMessageList(ImColorScheme colors) {
    final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

    // 群聊时 watch 群成员列表，确保成员同步完成后自动刷新消息列表
    // 这样 _buildGroupMemberResolver() 能获取到最新的成员数据
    if (isGroupChat) {
      ref.watch(groupMemberMapProvider(conversationId));
    }

    // 根据当前模式选择不同的 Provider
    if (scrollMode == ScrollMode.jumpMode && scrollToMessageId != null) {
      return _buildJumpModeList(colors, currentUserBareJid);
    } else {
      return _buildNormalModeList(colors, currentUserBareJid);
    }
  }

  /// 正常模式：使用 Stream 实时更新
  ///
  /// 🔧 优化：loading 时使用缓存消息，避免白屏闪烁
  /// 优先级：sessionCache > preloadMessagesProvider > loading 指示器
  ///
  /// 🔧 优化：连接恢复期间显示 loading，避免错误页面闪烁
  Widget _buildNormalModeList(ImColorScheme colors, String currentUserBareJid) {
    final messagesAsync = ref.watch(conversationMessagesProvider(conversationId));
    final connectionState = ref.watch(connectionProvider);

    return messagesAsync.when(
      data: (messages) {
        return _buildMessageListContent(messages, colors, currentUserBareJid);
      },
      loading: () {
        // 优先使用 sessionCache 中的缓存消息（从 jumpMode 切换时）
        final cachedMessages = sessionCache.cachedMessages;
        if (cachedMessages != null && cachedMessages.isNotEmpty) {
          return _buildMessageListContent(cachedMessages, colors, currentUserBareJid);
        }

        // 其次使用 preloadMessagesProvider 的缓存（首次进入页面时）
        final preloadAsync = ref.watch(preloadMessagesProvider(conversationId));
        return preloadAsync.when(
          data: (messages) {
            if (messages.isNotEmpty) {
              return _buildMessageListContent(messages, colors, currentUserBareJid);
            }
            return const Center(child: CircularProgressIndicator());
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: CircularProgressIndicator()),
        );
      },
      error: (error, stack) {
        // 🔧 优化：连接恢复期间显示 loading，避免错误页面闪烁
        // 当连接处于 error 或正在重连状态时，可能是 App 从后台恢复
        // 此时显示 loading 而不是错误页面，与 ImConnectionBanner 的防抖保持一致
        if (connectionState.hasError || connectionState.isReconnecting) {
          // 尝试使用缓存消息
          final cachedMessages = sessionCache.cachedMessages;
          if (cachedMessages != null && cachedMessages.isNotEmpty) {
            return _buildMessageListContent(cachedMessages, colors, currentUserBareJid);
          }
          return const Center(child: CircularProgressIndicator());
        }
        return ChatErrorState(error: error, colors: colors);
      },
    );
  }

  /// 跳转模式：加载目标消息及上下文
  Widget _buildJumpModeList(ImColorScheme colors, String currentUserBareJid) {
    final params = JumpToMessageParams(
      conversationBareJid: conversationId,
      targetMessageId: scrollToMessageId!,
    );
    final messagesAsync = ref.watch(jumpToMessagesProvider(params));
    final connectionState = ref.watch(connectionProvider);

    return messagesAsync.when(
      data: (messages) {
        if (messages.isEmpty) {
          // 目标消息不存在，安排切换到正常模式
          handleTargetMessageNotFound();
          return const Center(child: CircularProgressIndicator());
        }
        return _buildMessageListContent(messages, colors, currentUserBareJid);
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) {
        // 🔧 优化：连接恢复期间显示 loading，避免错误页面闪烁
        if (connectionState.hasError || connectionState.isReconnecting) {
          return const Center(child: CircularProgressIndicator());
        }
        return ChatErrorState(error: error, colors: colors);
      },
    );
  }

  /// 构建消息列表内容（公共逻辑）
  ///
  /// 🔧 性能优化：使用 sessionCache 避免重复计算
  /// 🔧 防灰屏：关键代码用 try-catch 保护
  Widget _buildMessageListContent(
    List<ImMessage> messages,
    ImColorScheme colors,
    String currentUserBareJid,
  ) {
    if (messages.isEmpty) {
      // 空消息状态：支持下拉刷新从服务器拉取历史消息
      return _buildEmptyStateWithRefresh(colors);
    }

    try {
      // 🔧 性能优化：计算缓存 key，判断消息是否真正变化
      // 🔧 修复：群聊时加入成员数量，确保成员加载后刷新 isSentByMe
      var cacheKey = ChatSessionCache.buildCacheKey(messages);
      if (isGroupChat) {
        final membersAsync = ref.read(groupMemberMapProvider(conversationId));
        final memberCount = membersAsync.whenOrNull(data: (m) => m.length) ?? 0;
        cacheKey = '${cacheKey}_members$memberCount';
      }

      if (sessionCache.needsRecompute(cacheKey)) {
        // 按时间升序排序（最老的在前，最新的在后）
        messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));

        // 🔧 性能优化：更新消息缓存（用于回复消息 O(1) 查找）
        sessionCache.updateMessages(messages);

        // 构建群成员解析器（群聊时使用，用于判断 isSentByMe）
        final groupMemberResolver = _buildGroupMemberResolver();

        // 转换为 flutter_chat_core 消息格式
        var chatMessages = MessageMapper.toChatCoreMessages(
          messages,
          currentUserBareJid,
          groupMemberResolver: groupMemberResolver,
        );

        // 插入日期分隔符
        chatMessages = DateSeparatorHelper.insertDateSeparators(chatMessages, currentUserBareJid);

        // 初始化或更新 ChatController
        _updateChatController(chatMessages, messages);
      }

      // 跳转模式：首次加载后滚动到目标消息
      if (chatController != null) {
        triggerScrollToTarget();
      }

      return buildChatWidget(colors, currentUserBareJid);
    } catch (e, stackTrace) {
      // 🔧 防灰屏：捕获消息处理异常
      debugPrint('🔴 [ChatMessageList] 消息处理异常: $e');
      debugPrint('🔴 [ChatMessageList] Stack: $stackTrace');

      // 🔧 优化：连接恢复期间显示 loading，避免错误页面闪烁
      // 当 App 从后台恢复时，数据库可能暂时不可用
      final connectionState = ref.read(connectionProvider);
      if (connectionState.hasError || connectionState.isReconnecting) {
        return const Center(child: CircularProgressIndicator());
      }

      // 显示错误界面
      return ChatRenderErrorState(
        colors: colors,
        error: e,
        onBack: () {
          if (mounted) {
            Navigator.of(context).pop();
          }
        },
      );
    }
  }

  /// 构建带下拉刷新的空消息状态
  ///
  /// 当会话无消息时，用户仍可下拉刷新从服务器拉取历史消息
  Widget _buildEmptyStateWithRefresh(ImColorScheme colors) {
    return RefreshIndicator(
      onRefresh: _onEmptyStateRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 使用 SingleChildScrollView + ConstrainedBox 确保可以滚动触发刷新
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: ChatEmptyState(
                colors: colors,
              ),
            ),
          );
        },
      ),
    );
  }

  /// 空状态下拉刷新回调
  ///
  /// 触发 MAM 同步从服务器拉取历史消息
  Future<void> _onEmptyStateRefresh() async {
    // 调用 ChatPaginationMixin 的 refreshFromServer 方法
    if (this is ChatRefreshCapable) {
      await (this as ChatRefreshCapable).refreshFromServer();
    }
  }

  // ===========================================================================
  // ChatController 管理
  // ===========================================================================

  /// 更新 ChatController
  ///
  /// 智能更新策略：
  /// - 消息数量变化（新增/删除）: 使用 setMessages 全量更新
  /// - 仅消息内容变化: 使用 updateMessage 增量更新，避免跳动
  void _updateChatController(
    List<chat_core.Message> messages,
    List<ImMessage> originalMessages,
  ) {
    if (chatController == null) {
      chatController = chat_core.InMemoryChatController(messages: messages);
    } else {
      final controller = chatController as chat_core.InMemoryChatController;
      final oldMessages = controller.messages;

      // 判断是否只是内容更新
      final isContentUpdateOnly = _isContentUpdateOnly(oldMessages, messages);

      if (isContentUpdateOnly) {
        _applyIncrementalUpdates(controller, oldMessages, messages);
      } else {
        controller.setMessages(messages, animated: false);
      }
    }

    // 更新分页用的最旧消息 ID
    if (this is ChatPaginationUpdater) {
      (this as ChatPaginationUpdater).updateOldestMessageId(originalMessages);
    }
  }

  /// 判断是否只是消息内容更新（ID 列表完全相同）
  bool _isContentUpdateOnly(
    List<chat_core.Message> oldMessages,
    List<chat_core.Message> newMessages,
  ) {
    if (oldMessages.length != newMessages.length) return false;

    for (var i = 0; i < oldMessages.length; i++) {
      if (oldMessages[i].id != newMessages[i].id) return false;
    }
    return true;
  }

  /// 应用增量更新
  void _applyIncrementalUpdates(
    chat_core.InMemoryChatController controller,
    List<chat_core.Message> oldMessages,
    List<chat_core.Message> newMessages,
  ) {
    for (var i = 0; i < oldMessages.length; i++) {
      final oldMsg = oldMessages[i];
      final newMsg = newMessages[i];

      if (oldMsg != newMsg) {
        controller.updateMessage(oldMsg, newMsg);
      }
    }
  }

  // ===========================================================================
  // 抽象方法（由子类实现）
  // ===========================================================================

  /// 构建 Chat widget
  ///
  /// 子类需要使用 [ChatBuildersFactory] 构建 builders：
  /// ```dart
  /// @override
  /// Widget buildChatWidget(ImColorScheme colors, String currentUserBareJid) {
  ///   final factory = ChatBuildersFactory(
  ///     scrollController: chatScrollController,
  ///     selectionProvider: this,
  ///   );
  ///   return Chat(
  ///     builders: factory.build(colors, ...),
  ///     theme: ChatBuildersFactory.buildTheme(colors),
  ///     ...
  ///   );
  /// }
  /// ```
  Widget buildChatWidget(ImColorScheme colors, String currentUserBareJid);

  // ===========================================================================
  // SelectionModeProvider 实现（委托给 ChatMultiSelectMixin）
  // ===========================================================================

  @override
  bool get isSelectionMode;

  @override
  Set<String> get selectedMessageIds;

  @override
  void toggleMessageSelection(String messageId);

  // ===========================================================================
  // 用户信息解析
  // ===========================================================================

  /// 用户信息解析器
  ///
  /// v6 更新：从 ImUserProfiles 获取用户信息（包含头像）
  /// v7 更新：正确处理群聊 occupant JID（room@conference/nickname）
  Future<chat_core.User> resolveUser(
    String id,
    String currentUserBareJid,
    String conversationName,
  ) async {
    // 🔧 修复：currentUserBareJid 为空时（连接断开/登出），跳过当前用户检查
    // 避免 JidHelper.equalsBareJid('', xxx) 抛出 ArgumentError
    if (currentUserBareJid.isEmpty) {
      // 无法判断是否为当前用户，使用 fallback 逻辑
      if (isGroupChat) {
        return _resolveGroupMemberUser(id);
      }
      return chat_core.User(id: id, name: conversationName);
    }

    // 当前用户
    if (JidHelper.equalsBareJid(id, currentUserBareJid)) {
      // 尝试获取当前用户头像
      final userCache = ref.read(cachedApiUserProvider(currentUserBareJid));
      return chat_core.User(
        id: id,
        name: '我',
        imageSource: userCache?.avatar,
      );
    }

    // 群聊: 需要特殊处理 occupant JID
    if (isGroupChat) {
      return _resolveGroupMemberUser(id);
    }

    // 单聊: 使用会话名称或 UserCache 昵称
    final userCache = ref.read(cachedApiUserProvider(id));
    return chat_core.User(
      id: id,
      name: userCache?.name ?? conversationName,
      imageSource: userCache?.avatar,
    );
  }

  /// 解析群成员用户信息
  ///
  /// 群聊消息的 authorId 格式为 occupant JID：`room@conference.server/nickname`
  /// 需要：
  /// 1. 从 occupant JID 提取昵称（resource 部分）
  /// 2. 尝试通过昵称在群成员列表中查找真实用户，获取头像和昵称
  ///
  /// 非匿名成员（能获取 bare JID）：
  /// - 头像：从 ImUserCache 获取业务头像
  /// - 昵称：业务昵称 > XMPP 群昵称 > occupant 昵称
  ///
  /// 匿名成员（只有 occupant JID）：
  /// - 头像：无法获取，显示占位符
  /// - 昵称：XMPP 群昵称 > occupant 昵称
  chat_core.User _resolveGroupMemberUser(String occupantJidOrBareJid) {
    // 检测是否是 occupant JID（群 JID + 昵称）
    final isOccupantJid = JidHelper.isOccupantFullJid(occupantJidOrBareJid);

    if (isOccupantJid) {
      // 从 occupant JID 提取昵称
      final xmppNickname = JidHelper.getJidResource(occupantJidOrBareJid) ?? '';

      // 尝试通过昵称查找群成员，获取其 bareJid 和头像
      final member = _findGroupMemberByNickname(xmppNickname);
      if (member != null) {
        // v13: member.nickname 已从 ImUserCache 获取（DAO LEFT JOIN），无需重复查询
        // member.avatar 同样已从 ImUserCache 获取
        final displayName = member.nickname; // 为空时显示空字符串（不 fallback 到 JID）

        return chat_core.User(
          id: occupantJidOrBareJid,
          name: displayName,
          imageSource: member.avatar, // v13: 直接使用 member.avatar
        );
      }

      // 未找到成员：尝试从 ApiUsers 获取用户信息
      // v25.3: 支持非群成员的用户（如系统管理员 admin）
      final xmppDomain = ref.read(imXmppDomainRequiredProvider);
      final inferredBareJid = '$xmppNickname@$xmppDomain';
      final userCache = ref.read(cachedApiUserProvider(inferredBareJid));

      // 如果 ApiUsers 有数据，使用业务昵称和头像
      if (userCache?.name?.isNotEmpty == true) {
        // 🔍 Debug: 追踪头像数据
        assert(() {
          // ignore: avoid_print
          print('[_resolveGroupMemberUser] jid=$inferredBareJid, '
              'name=${userCache!.name}, avatar=${userCache.avatar}');
          return true;
        }());
        return chat_core.User(
          id: occupantJidOrBareJid,
          name: userCache!.name!,
          imageSource: userCache.avatar,
        );
      }

      // 兜底：使用 XMPP 昵称
      return chat_core.User(
        id: occupantJidOrBareJid,
        name: xmppNickname,
        imageSource: null,
      );
    }

    // 不是 occupant JID，按 bareJid 查找（兼容旧数据或非匿名群）
    final userCache = ref.read(cachedApiUserProvider(occupantJidOrBareJid));
    final xmppNickname = ref.read(groupMemberNicknameProvider((
      groupBareJid: conversationId,
      memberJid: occupantJidOrBareJid,
    )));
    return chat_core.User(
      id: occupantJidOrBareJid,
      name: userCache?.name ?? xmppNickname,
      imageSource: userCache?.avatar,
    );
  }

  /// 通过 XMPP 昵称查找群成员
  ///
  /// XMPP 昵称 = occupant JID 的 resource 部分 = 用户入群时使用的昵称
  ///
  /// 匹配逻辑：
  /// 1. 优先按 memberJid 的 localpart 匹配（因为入群昵称 = JID localpart）
  /// 2. 如果匹配失败，尝试按 nickname 字段匹配（兼容旧数据）
  ///
  /// 例如：
  /// - 消息 occupant JID: `room@conference/user52`
  /// - 提取 xmppNickname = `user52`
  /// - 匹配 memberJid = `user52@domain`，localpart = `user52` ✅
  ImGroupMember? _findGroupMemberByNickname(String xmppNickname) {
    final membersMapAsync = ref.read(groupMemberMapProvider(conversationId));
    return membersMapAsync.whenOrNull(
      data: (membersMap) {
        // 🔧 修复：大小写不敏感匹配
        // memberJid 存储时通过 normalizeBareJid 转为小写
        // xmppNickname 可能保留原始大小写，需要统一为小写比较
        final xmppNicknameLower = xmppNickname.toLowerCase();

        // 优先按 memberJid 的 localpart 匹配（大小写不敏感）
        for (final member in membersMap.values) {
          final memberLocalpart = JidHelper.getJidLocalpart(member.memberXmppJid);
          if (memberLocalpart == xmppNicknameLower) {
            return member;
          }
        }
        // 兼容：按 nickname 字段匹配（大小写不敏感）
        for (final member in membersMap.values) {
          if (member.nickname.toLowerCase() == xmppNicknameLower) {
            return member;
          }
        }
        return null;
      },
    );
  }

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

  /// 🔧 修复：解析发送者的业务昵称
  ///
  /// 用于回复消息引用区域显示正确的发送者名称
  /// 而非 XMPP 内部 ID（如 user3）
  ///
  /// [jid] 发送者 JID（bareJid 或 occupantJid）
  /// 返回：业务昵称，或 null（未找到）
  String? resolveSenderName(String jid) {
    // 群聊: 从 occupant JID 解析成员昵称
    if (isGroupChat) {
      // 检测是否是 occupant JID（room@conference/nickname）
      final isOccupantJid = JidHelper.isOccupantFullJid(jid);

      if (isOccupantJid) {
        // 从 occupant JID 提取 XMPP 昵称
        final xmppNickname = JidHelper.getJidResource(jid) ?? '';

        // 通过 XMPP 昵称查找群成员，获取业务昵称
        final member = _findGroupMemberByNickname(xmppNickname);
        if (member != null && member.nickname.isNotEmpty) {
          return member.nickname;
        }

        // 未找到成员或昵称为空，返回 XMPP 昵称作为 fallback
        return xmppNickname.isNotEmpty ? xmppNickname : null;
      }

      // 不是 occupant JID，按 bareJid 查找（兼容旧数据）
      final userCache = ref.read(cachedApiUserProvider(jid));
      if (userCache?.name?.isNotEmpty == true) {
        return userCache!.name;
      }

      // 尝试从群成员获取
      final memberNickname = ref.read(groupMemberNicknameProvider((
        groupBareJid: conversationId,
        memberJid: jid,
      )));
      return memberNickname.isNotEmpty ? memberNickname : null;
    }

    // 单聊: 从 ImUserCache 获取业务昵称
    final userCache = ref.read(cachedApiUserProvider(jid));
    if (userCache?.name?.isNotEmpty == true) {
      return userCache!.name;
    }

    // 返回 null，让调用方使用 fallback（如 message.metadata['replyToSenderName']）
    return null;
  }
}

/// 分页更新接口（避免循环依赖）
abstract class ChatPaginationUpdater {
  void updateOldestMessageId(List<ImMessage> originalMessages);
}

/// 刷新能力接口（避免循环依赖）
///
/// 由 ChatPaginationMixin 实现，供空状态下拉刷新使用
abstract class ChatRefreshCapable {
  Future<int> refreshFromServer();
}
