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
import 'package:visibility_detector/visibility_detector.dart';

import '../../../../app/layout/main_layout.dart' show currentTabIndexProvider;
import '../../../../core/i18n/app_localizations.dart';
import '../../../../core/config/dist_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/di/shared_dependency_injection.dart' show classRepositoryProvider;
import '../../../../shared/utils/role_utils.dart' show unreadMessageCountProvider;
import '../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, conversationListItemsProvider, conversationListDataSourceProvider, totalUnreadCountProvider;
import '../../data/features/conversations/datasources/data_source_mode.dart';
import '../../domain/entities/conversation_list_item.dart';
import '../providers/conversation/conversation_provider.dart';
import '../providers/conversation/conversation_usecase_providers.dart'
    show conversationListSelfHealingTriggerProvider;
import '../../core/async/cancellation_token.dart';
import '../providers/connection/connection_provider.dart' show connectionProvider;
import '../providers/infrastructure/coordinator_providers.dart' show dataSyncOrchestratorProvider, mamManagerProvider, autoSyncTriggerProvider, syncProgressProvider;
import '../providers/sync/class_group_sync_provider.dart';
import '../providers/user/im_permission_provider.dart';
import '../providers/contact/subscription_provider.dart';
import '../services/im_navigation_service.dart';
import '../theme/im_design_tokens.dart';
import '../theme/message_styles.dart';
import '../theme/shader_warmup_widget.dart';
import '../widgets/business/conversation_tile.dart';
import '../widgets/business/community_tile.dart';
import '../widgets/business/im_connection_banner.dart';
import '../widgets/business/conversation_list_states.dart';
import 'chat/chat_detail_page.dart';
import 'community/community_detail_page.dart';
import 'contact/contact_list_page.dart';
import 'chat/message_search_page.dart';
import 'contact/pending_subscriptions_page.dart';
import 'debug/debug_unread_messages_page.dart';
import 'im_debug_page_v2.dart';

/// 当前打开的 Slidable Controller（用于手动关闭）
///
/// 当一个 Slidable 打开时，将其 controller 存储到这里。
/// 点击其他会话时，先关闭当前打开的 Slidable，再执行导航。
final _openSlidableControllerProvider = StateProvider<SlidableController?>((ref) => null);

/// 会话列表页
class ConversationListPage extends ConsumerWidget {
  const ConversationListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 激活自动同步触发器：监听连接状态，连接成功时自动启动数据同步
    // 这解决了 imModuleManagerProvider 的循环依赖问题
    ref.watch(autoSyncTriggerProvider);

    // 🔧 触发会话列表自愈：检测并修复 lastMessage 为空的会话
    // 后台执行，不阻塞 UI
    ref.watch(conversationListSelfHealingTriggerProvider);

    // 监听总未读数并同步到全局 Provider（用于底部导航栏红点）
    final totalUnread = ref.watch(totalUnreadCountProvider);
    ref.listen<int>(totalUnreadCountProvider, (previous, next) {
      ref.read(unreadMessageCountProvider.notifier).state = next;
    });
    // 初始化时也同步一次
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(unreadMessageCountProvider.notifier).state = totalUnread;
    });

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
    );
  }

  /// 构建主体内容
  ///
  /// 连接状态处理：
  /// - connecting/reconnecting → 显示等待状态
  /// - connected → 显示会话列表
  /// - disconnected/error → 直接显示列表（顶部 Banner 已提示）
  ///
  /// 🔧 优化：连接恢复期间显示骨架屏，避免闪烁
  /// - 当连接处于 error 状态但数据库暂时不可用时
  /// - 显示骨架屏而不是错误页面，与 Banner 的防抖保持一致
  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    ImColorScheme colors,
    AsyncValue<List<ConversationListItem>> listItemsAsync,
  ) {
    final connectionState = ref.watch(connectionProvider);

    // 正在连接或重连时显示等待状态
    if (connectionState.isConnecting || connectionState.isReconnecting) {
      return _buildConnectingState(context, colors);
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
      // 🔧 优化：使用骨架屏替代简单的 loading，避免白屏
      loading: () => ConversationListSkeleton(colors: colors),
      error: (error, stack) {
        // 🔧 优化：以下情况显示骨架屏而不是错误页面
        // 1. 连接处于 error 状态（可能正在恢复中）
        // 2. 数据库未初始化（IM 模块正在初始化中）
        final isDatabaseNotReady = error is StateError &&
            error.toString().contains('数据库未初始化');
        if (connectionState.hasError || isDatabaseNotReady) {
          return ConversationListSkeleton(colors: colors);
        }
        return ConversationListErrorState(error: error, colors: colors);
      },
    );
  }

  /// 构建连接中状态
  Widget _buildConnectingState(BuildContext context, ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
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
            l10n.imConnecting,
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
    final l10n = AppLocalizations.of(context);
    final showSubscriptionUI = ref.watch(showSubscriptionUIProvider);
    final pendingCount = ref.watch(pendingSubscriptionCountProvider);

    return AppBar(
      title: Text(l10n.tabMessages),
      centerTitle: true,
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
        // "+" 菜单：通讯录 + 创建群聊
        if (_shouldShowAddMenu(ref))
          _buildAddMenu(context, ref, colors),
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

  /// 是否显示 "+" 菜单（通讯录或创建群聊任一可用）
  bool _shouldShowAddMenu(WidgetRef ref) {
    // 管理员可以看通讯录
    if (_shouldShowContacts(ref)) return true;

    // 或者有创建群聊权限
    final mode = ref.watch(conversationListDataSourceModeProvider);
    if (mode == DataSourceMode.apiIncremental) {
      final permissions = ref.watch(imPermissionsProvider);
      if (permissions.canCreateGroup) return true;
    }

    return false;
  }

  /// 构建 "+" 菜单（通讯录 + 创建群聊）
  ///
  /// Figma 设计：深色背景弹窗 + 白色图标文字 + 顶部小三角
  Widget _buildAddMenu(BuildContext context, WidgetRef ref, ImColorScheme colors) {
    // 使用 Builder 获取按钮的正确 context，用于计算弹窗位置
    return Builder(
      builder: (buttonContext) => IconButton(
        icon: Image.asset(
          'assets/im/ic_add.png',
          width: 24,
          height: 24,
          color: colors.textPrimary,
        ),
        tooltip: '添加',
        onPressed: () => _showAddMenuPopup(buttonContext, ref),
      ),
    );
  }

  /// 显示自定义深色弹窗菜单
  void _showAddMenuPopup(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final RenderBox button = context.findRenderObject() as RenderBox;
    // 使用全局屏幕坐标计算按钮位置
    final buttonPosition = button.localToGlobal(Offset.zero);
    final buttonSize = button.size;
    final screenWidth = MediaQuery.of(context).size.width;

    // 构建菜单项
    final menuItems = <_AddMenuItem>[];

    // 创建群聊（仅 apiIncremental 模式 + 有权限）
    final mode = ref.read(conversationListDataSourceModeProvider);
    if (mode == DataSourceMode.apiIncremental) {
      final permissions = ref.read(imPermissionsProvider);
      if (permissions.canCreateGroup) {
        menuItems.add(_AddMenuItem(
          icon: 'assets/im/ic_contacts.png',
          label: l10n.createGroup,
          onTap: () {
            Navigator.of(context).pop();
            _createGroup(context, ref);
          },
        ));
      }
    }

    // 通讯录（仅管理员）
    if (_shouldShowContacts(ref)) {
      menuItems.add(_AddMenuItem(
        icon: 'assets/im/ic_create_group.png',
        label: l10n.contacts,
        onTap: () {
          Navigator.of(context).pop();
          _navigateToContacts(context);
        },
      ));
    }

    if (menuItems.isEmpty) return;

    // 计算弹窗位置（按钮下方，右对齐，紧贴按钮）
    const popupWidth = 120.0;
    const arrowSize = 7.0;
    // 使用全局屏幕坐标计算右边距：弹窗右边缘在按钮右边缘向左 8px
    final popupRight = screenWidth - buttonPosition.dx - buttonSize.width + 8;
    // 按钮底部 + 4px 间距
    final popupTop = buttonPosition.dy + buttonSize.height + 4;

    showGeneralDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: '关闭菜单',
      pageBuilder: (context, animation, secondaryAnimation) => Stack(
        children: [
          // 点击空白处关闭
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              behavior: HitTestBehavior.opaque,
              child: const SizedBox.expand(),
            ),
          ),
          // 弹窗内容
          Positioned(
            top: popupTop,
            right: popupRight,
            child: Material(
              color: Colors.transparent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // 小三角
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: CustomPaint(
                      size: const Size(arrowSize, arrowSize - 1),
                      painter: _TrianglePainter(color: const Color(0xFF222222).withValues(alpha: 0.9)),
                    ),
                  ),
                  // 菜单主体
                  Container(
                    width: popupWidth,
                    decoration: BoxDecoration(
                      color: const Color(0xFF222222).withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: menuItems,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 新建群聊
  ///
  /// 直接打开选人建群页面，创建普通群聊 (type=1, source=2 临时群)
  /// 创建成功后自动跳转到新群聊
  Future<void> _createGroup(BuildContext context, WidgetRef ref) async {
    final roomBareJid = await ImNavigationService.openCreateGroup(
      context: context,
      ref: ref,
    );

    // 创建成功后跳转到新群聊
    if (roomBareJid != null && context.mounted) {
      await ImNavigationService.openGroupChat(
        context: context,
        ref: ref,
        groupBareJid: roomBareJid,
      );
    }
  }

  /// 是否显示通讯录入口（只有业务管理员可见）
  bool _shouldShowContacts(WidgetRef ref) {
    final authState = ref.watch(authProvider);
    return authState.user?.isAdmin ?? false;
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
      // 🔧 优化：检查是否正在同步
      // 新装 App 时，同步过程中显示"正在同步..."而不是"暂无会话"
      final syncProgress = ref.watch(syncProgressProvider);
      final isSyncing = syncProgress.whenOrNull(
        data: (progress) => progress.isSyncing,
      ) ?? false;

      if (isSyncing) {
        return ConversationListSyncingState(colors: colors);
      }
      return ConversationListEmptyState(colors: colors);
    }

    // v2.7 优化：添加下拉刷新，强制刷新所有数据
    // v2.8: 同步状态由 ImConnectionBanner 显示（"正在同步消息..."）
    //       不使用 Toast，因为同步是事件驱动，数据来自本地数据库流
    // v2.9: 根据数据源模式选择刷新策略
    //       - apiIncremental: 轻量级 API 刷新（单次请求）
    //       - 其他模式: 完整 XMPP 同步（Roster + Bookmarks + MAM）
    final mode = ref.watch(conversationListDataSourceModeProvider);

    return RefreshIndicator(
      onRefresh: () async {
        // 根据数据源模式选择刷新策略
        if (mode == DataSourceMode.apiIncremental) {
          // apiIncremental 模式：轻量级 API 刷新
          // conversations API 已包含班级群信息，无需单独刷新 classes
          List<String> conversationJids = [];
          try {
            final dataSource = ref.read(conversationListDataSourceProvider);
            final conversations = await dataSource.forceRefresh();
            conversationJids = conversations.map((c) => c.roomBareJid).toList();
          } catch (e) {
            // API 刷新失败静默处理，保留旧数据
          }

          // 触发 MAM 刷新最新消息（轻量级，仅获取增量）
          if (conversationJids.isNotEmpty) {
            try {
              final mamManager = ref.read(mamManagerProvider);
              final token = CancellationToken();
              // 不等待完成，后台执行
              mamManager.fetchForConversations(conversationJids, token, priority: true);
            } catch (e) {
              // MAM 刷新失败静默处理
            }
          }
        } else {
          // 其他模式：完整 XMPP 同步（Roster + Bookmarks + MAM）
          // 1. 强制刷新班级信息（绕过15天缓存，直接调用API）
          try {
            final classRepository = ref.read(classRepositoryProvider);
            await classRepository.forceRefresh();
          } catch (e) {
            // 班级刷新失败不阻断流程，继续同步
          }

          // 2. 同步进度由 ImConnectionBanner 的 _buildSyncProgressBanner 展示
          try {
            final syncOrchestrator = ref.read(dataSyncOrchestratorProvider);
            await syncOrchestrator.startSync();
          } catch (e) {
            // 同步失败静默处理，Banner 会自动隐藏进度提示
          }
        }

        // 刷新会话列表 UI（无论成功失败都刷新，因为数据来自本地数据库）
        ref.invalidate(conversationProvider);
        ref.invalidate(conversationListItemsProvider);
      },
      // VisibilityDetector: 页面不可见时关闭所有 Slidable（类似 iOS viewDidDisappear）
      child: VisibilityDetector(
        key: const Key('conversation_list_visibility'),
        onVisibilityChanged: (info) {
          if (info.visibleFraction == 0) {
            // 回调可能在 widget disposed 后触发，需要捕获异常
            try {
              ref.read(_openSlidableControllerProvider)?.close();
              ref.read(_openSlidableControllerProvider.notifier).state = null;
            } catch (_) {
              // Widget 已 disposed，忽略
            }
          }
        },
        // SlidableAutoCloseBehavior 确保同一 groupTag 的 Slidable 互斥
        child: SlidableAutoCloseBehavior(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollStartNotification) {
                // 滚动开始时关闭已打开的 Slidable
                ref.read(_openSlidableControllerProvider)?.close();
                ref.read(_openSlidableControllerProvider.notifier).state = null;
              }
              return false; // 不阻止事件继续传递
            },
            child: ListView.separated(
            // Tab 切换时重建列表，关闭所有已打开的 Slidable
            key: ValueKey('list_${ref.watch(currentTabIndexProvider)}'),
            itemCount: items.length,
            separatorBuilder: (context, index) => _buildSeparator(items, index, colors),
            itemBuilder: (context, index) {
              final item = items[index];
              return _buildListItem(context, ref, item, colors);
            },
            ),
          ),
        ),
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

    // 通栏分割线（无缩进）
    return Divider(
      height: 1,
      thickness: 1,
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
        _buildCommunityItem(context, ref, item, colors),
    };
  }

  /// 构建社区聚合项
  ///
  /// 点击进入社区详情页，显示社区内的群聊列表
  Widget _buildCommunityItem(
    BuildContext context,
    WidgetRef ref,
    CommunityAggregateItem item,
    ImColorScheme colors,
  ) {
    return CommunityTile(
      item: item,
      onTap: () {
        // 先关闭已打开的 Slidable（不阻止导航）
        try {
          final openController = ref.read(_openSlidableControllerProvider);
          if (openController != null) {
            openController.close();
            ref.read(_openSlidableControllerProvider.notifier).state = null;
          }
        } catch (_) {
          // Widget 已 disposed，忽略
        }
        // 执行导航
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CommunityDetailPage(communityId: item.community.id),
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

    // ClipRect 防止 Slidable 滑动时内容越界（如越过侧边栏）
    return ClipRect(
      child: Slidable(
        key: ValueKey(conversation.id),
        // groupTag 确保同一组只有一个 Slidable 打开，滑动另一个时自动关闭前一个
        groupTag: 'conversations',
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
        // 使用 Builder 获取 Slidable 子树的 context，跟踪打开状态
        child: Builder(
          builder: (slidableContext) {
            final controller = Slidable.of(slidableContext);

            // 监听 Slidable 打开/关闭状态
            // 当打开时，存储到 provider 中，供其他项点击时关闭
            WidgetsBinding.instance.addPostFrameCallback((_) {
              try {
                if (controller != null && controller.animation.value > 0) {
                  final current = ref.read(_openSlidableControllerProvider);
                  if (current != controller) {
                    // 关闭之前打开的
                    current?.close();
                    ref.read(_openSlidableControllerProvider.notifier).state = controller;
                  }
                }
              } catch (_) {
                // Widget 已 disposed，忽略
              }
            });

            return ConversationTile(
              conversation: conversation,
              onTap: () {
                // 先关闭其他已打开的 Slidable（不阻止导航）
                try {
                  final openController = ref.read(_openSlidableControllerProvider);
                  if (openController != null) {
                    openController.close();
                    ref.read(_openSlidableControllerProvider.notifier).state = null;
                  }
                } catch (_) {
                  // Widget 已 disposed，忽略
                }
                // 关闭自己的 Slidable（如果打开）
                controller?.close();
                // 执行导航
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
            );
          },
        ),
      ),
    );
  }
}

/// 添加菜单项（Figma 设计：深色背景 + 白色图标文字）
class _AddMenuItem extends StatelessWidget {
  const _AddMenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // 固定宽度容器，确保图标垂直对齐
            SizedBox(
              width: 24,
              height: 24,
              child: Center(
                child: Image.asset(
                  icon,
                  width: 20,
                  height: 20,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 小三角绘制器（向上的三角形）
class _TrianglePainter extends CustomPainter {
  _TrianglePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
