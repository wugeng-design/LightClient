/// 单聊设置页 - Phase 20
///
/// 显示单聊会话设置，包含:
/// - 联系人头像和名称
/// - 免打扰开关
/// - 置顶聊天开关
/// - 查找聊天内容
/// - 媒体文件列表
/// - 清空聊天记录
///
/// 注意：聊天背景设置功能暂不实现（Phase 20 决策：暂时不做）
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/config/dist_config.dart';
import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/contact_info.dart';
import '../../../domain/entities/conversation.dart' as domain;
import '../../providers/conversation/conversation_provider.dart';
import '../../providers/contact/subscription_provider.dart';
import '../../providers/group/group_members_provider.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/base/im_avatar.dart';
import '../contact/contact_detail_page.dart';
import 'media_list_page.dart';
import 'message_search_page.dart';

/// 单聊设置页
class ChatSettingsPage extends ConsumerStatefulWidget {
  const ChatSettingsPage({
    super.key,
    required this.conversation,
  });

  /// 会话信息
  final domain.Conversation conversation;

  @override
  ConsumerState<ChatSettingsPage> createState() => _ChatSettingsPageState();
}

class _ChatSettingsPageState extends ConsumerState<ChatSettingsPage> {
  // 本地状态用于乐观更新（立即响应 UI）
  // 实际值来自 Provider（响应式更新）
  bool? _localMuted;
  bool? _localPinned;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);

    // 监听实时会话数据（响应式更新）
    final liveConversation =
        ref.watch(conversationByIdProvider(widget.conversation.id));

    // 优先使用本地状态（乐观更新），否则使用 Provider 数据
    final isMuted =
        _localMuted ?? liveConversation?.isMuted ?? widget.conversation.isMuted;
    final isPinned = _localPinned ??
        liveConversation?.isPinned ??
        widget.conversation.isPinned;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          l10n.chatSettings,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          // Debug 按钮（仅非审核非 Release 模式显示）
          if (DistConfig.shouldShowDebugFeatures)
            IconButton(
              icon: Icon(Icons.bug_report, color: colors.textSecondary),
              onPressed: () => _showDebugInfo(colors, l10n),
              tooltip: 'Debug Info',
            ),
        ],
      ),
      body: ListView(
        children: [
          // 联系人信息卡片
          _buildContactCard(colors, l10n),
          const SizedBox(height: 12),
          // 设置项
          _buildSettingsSection(colors, l10n, isMuted, isPinned),
          const SizedBox(height: 12),
          // 订阅管理 - 移至 Debug 页面
          // _buildSubscriptionSection(colors, l10n),
          // const SizedBox(height: 12),
          // 操作按钮
          _buildActionsSection(colors, l10n),
        ],
      ),
    );
  }

  /// 联系人信息卡片
  ///
  /// 优先从 ApiUsers 获取业务用户信息，fallback 到 conversation 数据
  Widget _buildContactCard(ImColorScheme colors, AppLocalizations l10n) {
    // 从 ApiUsers 获取业务用户信息
    final apiUser = ref.watch(cachedApiUserProvider(widget.conversation.id));

    // 优先使用 ApiUsers 数据，fallback 到 conversation 数据
    final displayName = (apiUser?.name?.isNotEmpty ?? false)
        ? apiUser!.name!
        : widget.conversation.name;
    final displayAvatar = apiUser?.avatar ?? widget.conversation.avatarUrl;

    return InkWell(
      onTap: _onContactTap,
      child: Container(
        color: colors.surface,
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // 头像
            ImAvatar(
              bareJid: widget.conversation.id,
              name: displayName,
              avatarUrl: displayAvatar,
              size: 64,
            ),
            const SizedBox(width: 16),
            // 信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    // 显示 bareJid（不含 resource）
                    JidHelper.normalizeBareJid(widget.conversation.id),
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            // 右箭头提示可点击
            Icon(
              Icons.chevron_right,
              color: colors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  /// 点击联系人信息，跳转到联系人详情页
  void _onContactTap() {
    final bareJid = JidHelper.normalizeBareJid(widget.conversation.id);

    // v2.7.1: 直接构造 ContactInfo，使用 conversation 数据
    final contact = ContactInfo(
      uid: 0, // 默认值，详情页会通过 bareJid 查询真实 uid
      userBareJid: bareJid,
      nickname: widget.conversation.name, // 为空时不显示，避免暴露技术 ID
      avatar: widget.conversation.avatarUrl,
      gender: Gender.unknown,
      email: null,
      role: UserRole.student,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ContactDetailPage(contact: contact),
      ),
    );
  }

  /// 设置项区域
  Widget _buildSettingsSection(
    ImColorScheme colors,
    AppLocalizations l10n,
    bool isMuted,
    bool isPinned,
  ) {
    return Container(
      color: colors.surface,
      child: Column(
        children: [
          // 免打扰 - 本期不做，隐藏
          // _buildSwitchTile(
          //   title: l10n.muteNotifications,
          //   value: isMuted,
          //   onChanged: _onMutedChanged,
          //   colors: colors,
          // ),
          // Divider(height: 1, indent: 16, color: colors.divider),
          // 置顶聊天
          _buildSwitchTile(
            title: l10n.pinChat,
            value: isPinned,
            onChanged: _onPinnedChanged,
            colors: colors,
          ),
          Divider(height: 1, indent: 16, color: colors.divider),
          // 查找聊天内容
          _buildNavigationTile(
            title: l10n.searchChatHistory,
            onTap: _onSearchTap,
            colors: colors,
          ),
          Divider(height: 1, indent: 16, color: colors.divider),
          // 媒体文件
          _buildNavigationTile(
            title: l10n.mediaFiles,
            onTap: _onMediaFilesTap,
            colors: colors,
          ),
        ],
      ),
    );
  }

  /// 操作按钮区域
  Widget _buildActionsSection(ImColorScheme colors, AppLocalizations l10n) {
    return Container(
      color: colors.surface,
      child: Column(
        children: [
          // 清空聊天记录
          _buildActionTile(
            title: l10n.clearChatHistory,
            color: colors.error,
            onTap: () => _showClearConfirmDialog(l10n),
          ),
        ],
      ),
    );
  }

  /// 开关设置项
  Widget _buildSwitchTile({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
    required ImColorScheme colors,
  }) {
    return ListTile(
      title: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          color: colors.textPrimary,
        ),
      ),
      trailing: Switch.adaptive(
        value: value,
        onChanged: onChanged,
        activeTrackColor: colors.primary.withValues(alpha: 0.5),
        activeThumbColor: colors.primary,
      ),
    );
  }

  /// 导航设置项
  Widget _buildNavigationTile({
    required String title,
    required VoidCallback onTap,
    required ImColorScheme colors,
  }) {
    return ListTile(
      title: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          color: colors.textPrimary,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: colors.textTertiary,
      ),
      onTap: onTap,
    );
  }

  /// 操作按钮
  Widget _buildActionTile({
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      title: Center(
        child: Text(
          title,
          style: TextStyle(
            fontSize: 16,
            color: color,
          ),
        ),
      ),
      onTap: onTap,
    );
  }

  /// 免打扰开关变化
  ///
  /// Phase 8: 使用 conversationOperationsProvider 替代直接 Repository 调用
  Future<void> _onMutedChanged(bool value) async {
    // 乐观更新：立即更新 UI
    setState(() => _localMuted = value);

    try {
      final ops = ref.read(conversationOperationsProvider);
      await ops.setMuted(widget.conversation.id, value);
    } catch (e) {
      // 失败时回滚
      if (mounted) {
        setState(() => _localMuted = !value);
      }
      rethrow;
    }

    // 数据库更新后，清除本地状态，让 Provider 接管
    if (mounted) {
      setState(() => _localMuted = null);
    }
  }

  /// 置顶开关变化
  ///
  /// Phase 8: 使用 conversationOperationsProvider 替代直接 Repository 调用
  ///
  /// 🔧 修复：使用 togglePin 的返回值来设置 _localPinned
  /// 原因：确保 UI 显示与数据库状态一致
  Future<void> _onPinnedChanged(bool value) async {
    // 乐观更新：立即更新 UI
    setState(() => _localPinned = value);

    try {
      final ops = ref.read(conversationOperationsProvider);
      // 🔧 修复：使用返回值（实际的新置顶状态）
      final newPinnedState = await ops.togglePin(widget.conversation.id);
      if (mounted) {
        setState(() {
          _localPinned = newPinnedState; // 使用实际结果
        });
      }
    } catch (e) {
      // 失败时回滚
      if (mounted) {
        setState(() => _localPinned = !value);
      }
      rethrow;
    }
  }

  /// 搜索聊天内容
  void _onSearchTap() {
    // TODO: 实现会话内搜索（当前使用全局搜索）
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const MessageSearchPage(),
      ),
    );
  }

  /// 媒体文件列表
  void _onMediaFilesTap() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MediaListPage(
          conversationBareJid: widget.conversation.id,
          conversationName: widget.conversation.name,
        ),
      ),
    );
  }

  /// 显示清空确认对话框
  void _showClearConfirmDialog(AppLocalizations l10n) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.clearChatHistory),
        content: Text(l10n.clearChatHistoryConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _clearChatHistory(l10n);
            },
            child: Text(
              l10n.clear,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 清空聊天记录
  Future<void> _clearChatHistory(AppLocalizations l10n) async {
    final ops = ref.read(conversationOperationsProvider);
    await ops.delete(widget.conversation.id);

    if (!mounted) return;

    // 返回会话列表
    Navigator.of(context).popUntil((route) => route.isFirst);
    AppToast.success(context, l10n.chatHistoryCleared);
  }

  // ===========================================================================
  // Debug 信息
  // ===========================================================================

  /// 截断字符串
  String _truncateString(String? str, int maxLength) {
    if (str == null) return 'null';
    if (str.length <= maxLength) return str;
    return '${str.substring(0, maxLength)}...';
  }

  /// 显示 Debug 信息对话框
  void _showDebugInfo(ImColorScheme colors, AppLocalizations l10n) {
    final bareJid = JidHelper.normalizeBareJid(widget.conversation.id);
    final liveConversation = ref.read(conversationByIdProvider(bareJid));

    // 保存页面 context
    final pageContext = context;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.surface,
        title: Row(
          children: [
            Icon(Icons.bug_report, color: colors.primary),
            const SizedBox(width: 8),
            Text('Debug Info', style: TextStyle(color: colors.textPrimary)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 会话基础信息
              _buildDebugSection('Conversation', [
                'bareJid: $bareJid',
                'name: ${widget.conversation.name}',
                'avatarUrl: ${widget.conversation.avatarUrl ?? "null"}',
                'isGroup: ${widget.conversation.isGroup}',
              ], colors),
              const SizedBox(height: 16),
              // 会话状态
              _buildDebugSection('Conversation State', [
                'isMuted: ${liveConversation?.isMuted ?? widget.conversation.isMuted}',
                'isPinned: ${liveConversation?.isPinned ?? widget.conversation.isPinned}',
                'unreadCount: ${liveConversation?.unreadCount ?? widget.conversation.unreadCount}',
                'lastMessageTime: ${liveConversation?.lastMessageTime ?? widget.conversation.lastMessageTime}',
                'lastMessage: ${_truncateString(liveConversation?.lastMessage ?? widget.conversation.lastMessage, 30)}',
              ], colors),
              const SizedBox(height: 16),
              // 用户缓存（使用 Consumer 监听异步数据）
              // v18: VCard 只存储 XMPP 协议数据（nickname, fullName, avatar）
              // 业务数据（uid, gender）存储在 ApiUsers 表
              Consumer(
                builder: (context, ref, _) {
                  final userCacheAsync = ref.watch(userCacheByJidProvider(bareJid));
                  return _buildDebugSection('VCard (XMPP)', [
                    userCacheAsync.when(
                      data: (cache) => cache != null
                          ? 'nickname: ${cache.nickname}\nfullName: ${cache.fullName ?? "null"}\navatar: ${cache.avatar ?? "null"}'
                          : '❌ Not in cache',
                      loading: () => 'Loading...',
                      error: (e, _) => 'Error: $e',
                    ),
                  ], colors);
                },
              ),
              const SizedBox(height: 16),
              // 在线状态订阅（使用 Consumer 监听异步数据）
              Consumer(
                builder: (context, ref, _) {
                  return _buildSubscriptionDebugSectionWithRef(colors, l10n, bareJid, pageContext, ref);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              // 刷新数据
              ref.invalidate(conversationByIdProvider(bareJid));
              ref.invalidate(userCacheByJidProvider(bareJid));
              ref.invalidate(rosterSubscriptionStreamProvider(bareJid));
              Navigator.of(dialogContext).pop();
              AppToast.success(pageContext, 'Refreshed');
            },
            child: Text('Refresh', style: TextStyle(color: colors.primary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text('Close', style: TextStyle(color: colors.textSecondary)),
          ),
        ],
      ),
    );
  }

  /// Debug 信息区块
  Widget _buildDebugSection(String title, List<String> items, ImColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: colors.primary,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 4),
        ...items.map((item) => Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Text(
                item,
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12,
                ),
              ),
            )),
      ],
    );
  }

  /// 订阅状态 Debug 区域（带操作按钮）- 使用传入的 ref
  Widget _buildSubscriptionDebugSectionWithRef(
    ImColorScheme colors,
    AppLocalizations l10n,
    String bareJid,
    BuildContext pageContext,
    WidgetRef widgetRef,
  ) {
    final subscriptionAsync = widgetRef.watch(rosterSubscriptionStreamProvider(bareJid));

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sync_alt, color: colors.textSecondary, size: 20),
              const SizedBox(width: 8),
              Text(
                '📡 ${l10n.presenceSubscription}',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          subscriptionAsync.when(
            data: (state) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _buildSubscriptionStatusIcon(state, colors),
                    const SizedBox(width: 8),
                    Text(
                      _getSubscriptionStatusText(state, l10n),
                      style: TextStyle(
                        fontSize: 12,
                        color: _getSubscriptionStatusColor(state, colors),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'to: ${state.hasSubscribedTo}, from: ${state.isSubscribedBy}',
                  style: TextStyle(fontSize: 11, color: colors.textTertiary),
                ),
                const SizedBox(height: 12),
                // 操作按钮
                Row(
                  children: [
                    if (!state.hasSubscribedTo)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _onSubscribe(bareJid, l10n);
                          },
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: colors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          child: Text(
                            l10n.subscribePresence,
                            style: TextStyle(color: colors.primary, fontSize: 12),
                          ),
                        ),
                      ),
                    if (state.hasSubscribedTo)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _showUnsubscribeConfirmDialog(bareJid, l10n);
                          },
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: colors.textSecondary),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          child: Text(
                            l10n.unsubscribePresence,
                            style: TextStyle(color: colors.textSecondary, fontSize: 12),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(child: CircularProgressIndicator.adaptive()),
            ),
            error: (e, _) => Text('Error: $e', style: TextStyle(color: colors.error, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  /// 订阅状态 Debug 区域（带操作按钮）- 旧版本，保留兼容
  // ignore: unused_element
  Widget _buildSubscriptionDebugSection(
    ImColorScheme colors,
    AppLocalizations l10n,
    String bareJid,
    BuildContext pageContext,
  ) {
    final subscriptionAsync = ref.watch(rosterSubscriptionStreamProvider(bareJid));

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sync_alt, color: colors.textSecondary, size: 20),
              const SizedBox(width: 8),
              Text(
                '📡 ${l10n.presenceSubscription}',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          subscriptionAsync.when(
            data: (state) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _buildSubscriptionStatusIcon(state, colors),
                    const SizedBox(width: 8),
                    Text(
                      _getSubscriptionStatusText(state, l10n),
                      style: TextStyle(
                        fontSize: 12,
                        color: _getSubscriptionStatusColor(state, colors),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'to: ${state.hasSubscribedTo}, from: ${state.isSubscribedBy}',
                  style: TextStyle(fontSize: 11, color: colors.textTertiary),
                ),
                const SizedBox(height: 12),
                // 操作按钮
                Row(
                  children: [
                    if (!state.hasSubscribedTo)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _onSubscribe(bareJid, l10n);
                          },
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: colors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          child: Text(
                            l10n.subscribePresence,
                            style: TextStyle(color: colors.primary, fontSize: 12),
                          ),
                        ),
                      ),
                    if (state.hasSubscribedTo)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _showUnsubscribeConfirmDialog(bareJid, l10n);
                          },
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: colors.textSecondary),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          child: Text(
                            l10n.unsubscribePresence,
                            style: TextStyle(color: colors.textSecondary, fontSize: 12),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            loading: () => const Center(child: CircularProgressIndicator.adaptive()),
            error: (e, _) => Text('Error: $e', style: TextStyle(color: colors.error, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 订阅管理（供 Debug 调用）
  // ===========================================================================

  /// 订阅管理区域（保留但不再显示在正常视图）
  // ignore: unused_element
  Widget _buildSubscriptionSection(ImColorScheme colors, AppLocalizations l10n) {
    final bareJid = JidHelper.normalizeBareJid(widget.conversation.id);
    final subscriptionAsync = ref.watch(rosterSubscriptionStreamProvider(bareJid));

    return Container(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              l10n.presenceSubscription,
              style: TextStyle(
                fontSize: 13,
                color: colors.textSecondary,
              ),
            ),
          ),
          // 订阅状态和操作
          subscriptionAsync.when(
            data: (state) => _buildSubscriptionContent(colors, l10n, state, bareJid),
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator.adaptive()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Error: $e',
                style: TextStyle(color: colors.error),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 订阅内容区域
  Widget _buildSubscriptionContent(
    ImColorScheme colors,
    AppLocalizations l10n,
    ContactSubscriptionState state,
    String bareJid,
  ) {
    return Column(
      children: [
        // 当前状态显示
        ListTile(
          title: Text(
            l10n.currentStatus,
            style: TextStyle(fontSize: 16, color: colors.textPrimary),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSubscriptionStatusIcon(state, colors),
              const SizedBox(width: 8),
              Text(
                _getSubscriptionStatusText(state, l10n),
                style: TextStyle(
                  fontSize: 14,
                  color: _getSubscriptionStatusColor(state, colors),
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, indent: 16, color: colors.divider),
        // 操作按钮：根据状态显示不同按钮
        if (!state.hasSubscribedTo)
          _buildActionTile(
            title: l10n.subscribePresence,
            color: colors.primary,
            onTap: () => _onSubscribe(bareJid, l10n),
          ),
        if (state.hasSubscribedTo)
          _buildActionTile(
            title: l10n.unsubscribePresence,
            color: colors.textSecondary,
            onTap: () => _showUnsubscribeConfirmDialog(bareJid, l10n),
          ),
      ],
    );
  }

  /// 订阅状态图标
  Widget _buildSubscriptionStatusIcon(ContactSubscriptionState state, ImColorScheme colors) {
    IconData icon;
    Color color;

    if (state.isBoth) {
      icon = Icons.sync;
      color = colors.success;
    } else if (state.hasSubscribedTo) {
      icon = Icons.arrow_forward;
      color = colors.info;
    } else if (state.isSubscribedBy) {
      icon = Icons.arrow_back;
      color = colors.warning;
    } else {
      icon = Icons.link_off;
      color = colors.textTertiary;
    }

    return Icon(icon, size: 18, color: color);
  }

  /// 获取订阅状态文本
  String _getSubscriptionStatusText(ContactSubscriptionState state, AppLocalizations l10n) {
    if (state.isBoth) {
      return l10n.subscriptionBoth;
    } else if (state.hasSubscribedTo) {
      return l10n.subscriptionTo;
    } else if (state.isSubscribedBy) {
      return l10n.subscriptionFrom;
    } else {
      return l10n.subscriptionNone;
    }
  }

  /// 获取状态颜色
  Color _getSubscriptionStatusColor(ContactSubscriptionState state, ImColorScheme colors) {
    if (state.isBoth) return colors.success;
    if (state.hasSubscribedTo) return colors.info;
    if (state.isSubscribedBy) return colors.warning;
    return colors.textTertiary;
  }

  /// 发送订阅请求
  void _onSubscribe(String bareJid, AppLocalizations l10n) {
    final rosterSender = ref.read(rosterSenderProvider);
    rosterSender.sendSubscribe(bareJid);

    AppToast.success(context, l10n.subscriptionRequestSent);
  }

  /// 显示取消订阅确认对话框
  void _showUnsubscribeConfirmDialog(String bareJid, AppLocalizations l10n) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.unsubscribePresence),
        content: Text(l10n.unsubscribeConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _onUnsubscribe(bareJid, l10n);
            },
            child: Text(
              l10n.confirm,
              style: TextStyle(color: colors.error),
            ),
          ),
        ],
      ),
    );
  }

  /// 取消订阅
  void _onUnsubscribe(String bareJid, AppLocalizations l10n) {
    final rosterSender = ref.read(rosterSenderProvider);
    rosterSender.sendUnsubscribe(bareJid);

    AppToast.info(context, l10n.unsubscribed);
  }
}
