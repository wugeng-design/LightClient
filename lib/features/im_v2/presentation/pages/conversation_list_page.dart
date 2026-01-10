/// 会话列表页（IM 主入口）
///
/// 微信风格的会话列表
///
/// 功能:
/// - 显示所有会话（置顶在前）
/// - 点击进入聊天详情
/// - 左滑操作：置顶/取消置顶、删除
/// - 社区聚合显示（仅 apiIncremental 模式）
import 'package:flutter/material.dart';

import '../../../../core/config/dist_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/di/shared_dependency_injection.dart' show classRepositoryProvider;
import '../../core/config/im_config.dart';
import '../../core/utils/jid_helper.dart';
import '../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListItemsProvider;
import '../../domain/entities/conversation_list_item.dart';
import '../providers/conversation/conversation_provider.dart' hide imConfigProvider;
import '../providers/connection/connection_provider.dart' show connectionProvider;
import '../providers/user/im_session_provider.dart' show imSessionProvider;
import '../providers/infrastructure/coordinator_providers.dart' show dataSyncOrchestratorProvider;
import '../providers/sync/class_group_sync_provider.dart';
import '../providers/user/im_permission_provider.dart';
import '../providers/contact/subscription_provider.dart';
import '../providers/usecase_providers.dart';
import '../services/im_navigation_service.dart';
import '../theme/im_design_tokens.dart';
import '../theme/message_styles.dart';
import '../theme/shader_warmup_widget.dart';
import '../widgets/business/conversation_tile.dart';
import '../widgets/business/community_tile.dart';
import '../widgets/business/im_connection_banner.dart';
import '../widgets/business/start_chat_by_id_dialog.dart';
import '../widgets/business/join_group_dialog.dart';
import '../widgets/business/conversation_list_states.dart';
import 'chat/chat_detail_page.dart';
import 'community/community_detail_page.dart';
import 'contact/contact_list_page.dart';
import 'chat/message_search_page.dart';
import 'contact/pending_subscriptions_page.dart';
import 'debug/debug_unread_messages_page.dart';
import 'im_debug_page_v2.dart';

/// 会话列表页
class ConversationListPage extends ConsumerWidget {
  const ConversationListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    // 使用聚合 Provider：支持社区聚合显示（apiIncremental 模式）
    final listItemsAsync = ref.watch(conversationListItemsProvider);

    // 预热 MessageStyles 缓存，避免首次进入聊天页时滑动卡顿
    MessageStyles.prewarm(colors);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(context, ref, colors),
      body: Stack(
        children: [
          // Shader 预热：在 Offstage 中渲染消息气泡，预编译 GPU shader
          // 避免首次进入聊天页时因 shader 编译导致的卡顿
          Offstage(
            offstage: true,
            child: ShaderWarmupWidget(colors: colors),
          ),
          // 原有内容
          Column(
            children: [
              const ImConnectionBanner(),
              Expanded(
                child: _buildBody(context, ref, colors, listItemsAsync),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _buildFloatingButton(context, ref, colors),
    );
  }

  /// 构建主体内容
  ///
  /// 连接状态处理：
  /// - connecting/reconnecting → 显示等待状态
  /// - connected → 显示会话列表
  /// - disconnected/error → 直接显示列表（顶部 Banner 已提示）
  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    ImColorScheme colors,
    AsyncValue<List<ConversationListItem>> listItemsAsync,
  ) {
    final connectionState = ref.watch(connectionProvider);

    // 正在连接或重连时显示等待状态
    if (connectionState.isConnecting || connectionState.isReconnecting) {
      return _buildConnectingState(colors);
    }

    // 已连接时触发班级群同步检查（5 分钟内不重复）
    // 防止用户错过班级群邀请
    if (connectionState.isConnected) {
      // 触发同步，静默执行不影响 UI
      ref.watch(classGroupSyncTriggerProvider);
    }

    // 已连接、断开、错误状态都显示会话列表
    // 断开/错误时顶部 ImConnectionBanner 会提示用户
    return listItemsAsync.when(
      data: (items) => _buildConversationList(context, ref, items, colors),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => ConversationListErrorState(error: error, colors: colors),
    );
  }

  /// 构建连接中状态
  Widget _buildConnectingState(ImColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: colors.textTertiary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '正在连接...',
            style: TextStyle(
              fontSize: 14,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建 AppBar
  PreferredSizeWidget _buildAppBar(BuildContext context, WidgetRef ref, ImColorScheme colors) {
    final showSubscriptionUI = ref.watch(showSubscriptionUIProvider);
    final pendingCount = ref.watch(pendingSubscriptionCountProvider);

    return AppBar(
      title: const Text('消息'),
      backgroundColor: colors.surface,
      elevation: 0,
      actions: [
        IconButton(
          icon: Icon(Icons.search, color: colors.textPrimary),
          tooltip: '搜索',
          onPressed: () => _navigateToSearch(context),
        ),
        // 好友请求入口（仅 DEBUG 模式显示）
        if (showSubscriptionUI)
          _buildSubscriptionButton(context, pendingCount, colors),
        if (_shouldShowContacts(ref))
          IconButton(
            icon: Icon(Icons.contacts, color: colors.textPrimary),
            tooltip: '通讯录',
            onPressed: () => _navigateToContacts(context),
          ),
        // Debug 工具入口（仅非审核非 Release 模式显示）
        if (DistConfig.shouldShowDebugFeatures)
          IconButton(
            icon: Icon(Icons.build_outlined, color: colors.textPrimary),
            tooltip: 'Debug 工具',
            onPressed: () => _navigateToDebugTools(context),
          ),
      ],
    );
  }

  /// 构建订阅请求按钮（带角标）
  Widget _buildSubscriptionButton(BuildContext context, int pendingCount, ImColorScheme colors) {
    return Stack(
      children: [
        IconButton(
          icon: Icon(Icons.person_add, color: colors.textPrimary),
          tooltip: '好友请求',
          onPressed: () => _navigateToPendingSubscriptions(context),
        ),
        if (pendingCount > 0)
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: colors.error,
                shape: BoxShape.circle,
              ),
              constraints: const BoxConstraints(
                minWidth: 18,
                minHeight: 18,
              ),
              child: Text(
                pendingCount > 99 ? '99+' : '$pendingCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  /// 导航到待审批请求页面
  void _navigateToPendingSubscriptions(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const PendingSubscriptionsPage()),
    );
  }

  /// 构建悬浮按钮（管理员专用）
  Widget? _buildFloatingButton(BuildContext context, WidgetRef ref, ImColorScheme colors) {
    final permissions = ref.watch(imPermissionsProvider);
    if (!permissions.canCreateGroup) return null;

    return FloatingActionButton(
      backgroundColor: colors.primary,
      child: const Icon(Icons.add, color: Colors.white),
      onPressed: () => _showNewChatOptions(context, ref, colors),
    );
  }

  /// 是否显示通讯录入口（只有业务管理员可见）
  bool _shouldShowContacts(WidgetRef ref) {
    final authState = ref.watch(authProvider);
    return authState.user?.isAdmin ?? false;
  }

  /// 显示发起会话选项
  void _showNewChatOptions(BuildContext context, WidgetRef ref, ImColorScheme colors) {
    showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.chat_bubble_outline, color: colors.primary),
              title: const Text('发起单聊'),
              subtitle: const Text('输入用户ID开始私聊'),
              onTap: () {
                Navigator.pop(context);
                showStartChatByIdDialog(context, ref);
              },
            ),
            ListTile(
              leading: Icon(Icons.group_add, color: colors.primary),
              title: const Text('新建群聊'),
              subtitle: const Text('创建班级讨论群'),
              onTap: () async {
                Navigator.pop(context);
                await ImNavigationService.openCreateGroup(
                  context: context,
                  ref: ref,
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.group, color: colors.primary),
              title: const Text('加入群聊'),
              subtitle: const Text('输入群ID加入已有群组'),
              onTap: () {
                Navigator.pop(context);
                _showJoinGroupDialog(context, ref, colors);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 显示加入群聊对话框
  void _showJoinGroupDialog(BuildContext context, WidgetRef ref, ImColorScheme colors) {
    final config = ref.read(imConfigProvider);
    final joinGroupUseCase = ref.read(joinGroupUseCaseProvider);

    // 从 ImSession 获取 domain（统一来源）
    final session = ref.read(imSessionProvider);
    final mucDomain = session?.mucDomain ?? '';
    // 使用 bareJid 的 localpart 作为默认昵称（用于群内身份识别）
    final defaultNickname = session != null
        ? JidHelper.getJidLocalpart(session.userBareJid) ?? 'user'
        : 'user';

    showJoinGroupDialog(
      context: context,
      ref: ref,
      colors: colors,
      config: config,
      joinGroupUseCase: joinGroupUseCase,
      defaultNickname: defaultNickname,
      mucDomain: mucDomain,
    );
  }

  /// 导航到通讯录页面
  void _navigateToContacts(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const ContactListPage()),
    );
  }

  /// 导航到搜索页面
  void _navigateToSearch(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const MessageSearchPage()),
    );
  }

  /// 导航到 Debug 工具页面
  void _navigateToDebugTools(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const ImDebugPageV2()),
    );
  }

  /// 导航到未读消息调试页面（仅开发模式）
  void _navigateToUnreadDebug(BuildContext context, dynamic conversation) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => DebugUnreadMessagesPage(
          conversationBareJid: conversation.id,
          conversationName: conversation.name,
          unreadCount: conversation.unreadCount,
        ),
      ),
    );
  }

  /// 构建会话列表
  ///
  /// 支持两种列表项类型：
  /// - [SingleConversationItem]: 普通会话（单聊/群聊）
  /// - [CommunityAggregateItem]: 社区聚合项（仅 apiIncremental 模式）
  Widget _buildConversationList(
    BuildContext context,
    WidgetRef ref,
    List<ConversationListItem> items,
    ImColorScheme colors,
  ) {
    if (items.isEmpty) {
      return ConversationListEmptyState(colors: colors);
    }

    // v2.7 优化：添加下拉刷新，强制刷新所有数据
    // v2.8: 同步状态由 ImConnectionBanner 显示（"正在同步消息..."）
    //       不使用 Toast，因为同步是事件驱动，数据来自本地数据库流
    return RefreshIndicator(
      onRefresh: () async {
        // 1. 强制刷新班级信息（绕过15天缓存，直接调用API）
        try {
          final classRepository = ref.read(classRepositoryProvider);
          await classRepository.forceRefresh();
        } catch (e) {
          // 班级刷新失败不阻断流程，继续同步
        }

        // 2. 触发完整同步（Roster + Bookmarks + MAM）
        // 同步进度由 ImConnectionBanner 的 _buildSyncProgressBanner 展示
        try {
          final syncOrchestrator = ref.read(dataSyncOrchestratorProvider);
          await syncOrchestrator.startSync();
        } catch (e) {
          // 同步失败静默处理，Banner 会自动隐藏进度提示
        }

        // 3. 刷新会话列表 UI（无论成功失败都刷新，因为数据来自本地数据库）
        ref.invalidate(conversationProvider);
        ref.invalidate(conversationListItemsProvider);
      },
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (context, index) => _buildSeparator(items, index, colors),
        itemBuilder: (context, index) {
          final item = items[index];
          return _buildListItem(context, ref, item, colors);
        },
      ),
    );
  }

  /// 构建列表分隔线
  Widget _buildSeparator(List<ConversationListItem> items, int index, ImColorScheme colors) {
    final current = items[index];
    final next = index + 1 < items.length ? items[index + 1] : null;

    // 置顶和非置顶之间不显示分隔线
    if (current.isPinned && next != null && !next.isPinned) {
      return const SizedBox.shrink();
    }

    return Divider(
      height: 1,
      indent: ImDesignTokens.pagePadding + ImDesignTokens.avatarSizeMedium + ImDesignTokens.spacing12,
      color: colors.divider,
    );
  }

  /// 根据列表项类型构建对应的 Widget
  ///
  /// 使用 Dart 3 的 switch 表达式进行模式匹配
  Widget _buildListItem(
    BuildContext context,
    WidgetRef ref,
    ConversationListItem item,
    ImColorScheme colors,
  ) {
    return switch (item) {
      SingleConversationItem(:final conversation) =>
        _buildConversationItem(context, ref, conversation.toDomain(), colors),
      CommunityAggregateItem() =>
        _buildCommunityItem(context, item, colors),
    };
  }

  /// 构建社区聚合项
  ///
  /// 点击进入社区详情页，显示社区内的群聊列表
  Widget _buildCommunityItem(
    BuildContext context,
    CommunityAggregateItem item,
    ImColorScheme colors,
  ) {
    return CommunityTile(
      item: item,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CommunityDetailPage(communityItem: item),
          ),
        );
      },
    );
  }

  /// 构建会话列表项
  Widget _buildConversationItem(
    BuildContext context,
    WidgetRef ref,
    dynamic conversation,
    ImColorScheme colors,
  ) {
    // IM Debug 开关: 使用统一的审核模式配置
    const enableImDebug = DistConfig.shouldShowDebugFeatures;

    return Slidable(
      key: ValueKey(conversation.id),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        children: [
          SlidableAction(
            onPressed: (_) async {
              final ops = ref.read(conversationOperationsProvider);
              await ops.togglePin(conversation.id);
            },
            backgroundColor: colors.slidableMute,
            foregroundColor: Colors.white,
            icon: conversation.isPinned ? Icons.push_pin_outlined : Icons.push_pin,
            label: conversation.isPinned ? '取消置顶' : '置顶',
          ),
          SlidableAction(
            onPressed: (_) async {
              final ops = ref.read(conversationOperationsProvider);
              await ops.delete(conversation.id);
            },
            backgroundColor: colors.slidableDelete,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline,
            label: '删除',
          ),
        ],
      ),
      child: ConversationTile(
        conversation: conversation,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatDetailPage(conversation: conversation),
            ),
          );
        },
        // Debug: 长按未读角标查看未读消息详情（编译时常量控制）
        onBadgeLongPress:
            enableImDebug && conversation.unreadCount > 0
                ? () => _navigateToUnreadDebug(context, conversation)
                : null,
      ),
    );
  }
}
