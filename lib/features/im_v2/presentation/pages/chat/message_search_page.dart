/// 消息搜索页 - Phase 16.2 + 群聊功能增强
///
/// 全局/会话内消息搜索，支持：
/// - 关键词搜索
/// - 结果高亮显示
/// - 点击跳转到会话
/// - 可选：限定在特定会话内搜索
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/common/async_value_builder.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../data/features/groups/datasources/group_info_data_source_provider.dart'
    show groupInfoDataSourceProvider, groupInfoStreamProvider;
import '../../../domain/entities/conversation.dart';
import '../../../domain/usecases/message/search_messages_usecase.dart';
import '../../providers/message/message_search_provider.dart';
import '../../providers/conversation/conversation_provider.dart';
import '../../providers/group/group_members_provider.dart' show cachedUserCacheProvider;
import '../../theme/im_design_tokens.dart';
import '../../widgets/base/im_avatar.dart';
import '../../utils/time_formatter.dart';
import 'chat_detail_page.dart';

/// 消息搜索页
///
/// 支持两种模式：
/// - 全局搜索：不传 [conversationBareJid]，搜索所有会话
/// - 会话内搜索：传入 [conversationBareJid]，只搜索该会话的消息
class MessageSearchPage extends ConsumerStatefulWidget {
  const MessageSearchPage({
    super.key,
    this.conversationBareJid,
  });

  /// 会话 JID（可选）
  ///
  /// 如果提供，则只搜索该会话内的消息
  /// 如果不提供，则搜索所有会话
  final String? conversationBareJid;

  @override
  ConsumerState<MessageSearchPage> createState() => _MessageSearchPageState();
}

class _MessageSearchPageState extends ConsumerState<MessageSearchPage> {
  final _searchController = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    // 清除之前的搜索状态，避免页面重用时显示旧结果
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(messageSearchQueryProvider.notifier).state = '';
      ref.read(messageSearchConversationJidProvider.notifier).state = widget.conversationBareJid;
      _focusNode.requestFocus();
    });
  }

  /// 是否为会话内搜索模式
  bool get _isConversationScoped => widget.conversationBareJid != null;

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    // 清除搜索状态
    ref.read(messageSearchQueryProvider.notifier).state = '';
    ref.read(messageSearchConversationJidProvider.notifier).state = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);

    final resultsAsync = ref.watch(messageSearchResultsProvider);
    final query = ref.watch(messageSearchQueryProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors, l10n),
      body: Column(
        children: [
          _buildSearchBar(colors, l10n),
          Expanded(
            child: AsyncValueBuilder<List<MessageSearchResult>>(
              value: resultsAsync,
              onRetry: () => ref.invalidate(messageSearchResultsProvider),
              builder: (results) => _buildResults(results, query, colors),
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ImColorScheme colors, AppLocalizations l10n) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      title: Text(
        _isConversationScoped ? l10n.searchChatHistory : l10n.searchMessages,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
    );
  }

  Widget _buildSearchBar(ImColorScheme colors, AppLocalizations l10n) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.all(12),
      child: TextField(
        controller: _searchController,
        focusNode: _focusNode,
        decoration: InputDecoration(
          hintText: l10n.searchChatHistory,
          hintStyle: TextStyle(color: colors.textTertiary),
          prefixIcon: Icon(Icons.search, color: colors.textTertiary),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear, color: colors.textTertiary),
                  onPressed: _clearSearch,
                )
              : null,
          filled: true,
          fillColor: colors.surfaceVariant,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
        style: TextStyle(color: colors.textPrimary),
        onChanged: _onSearchChanged,
        textInputAction: TextInputAction.search,
        onSubmitted: _onSearchChanged,
      ),
    );
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(messageSearchQueryProvider.notifier).state = '';
    setState(() {});
  }

  void _onSearchChanged(String value) {
    ref.read(messageSearchQueryProvider.notifier).state = value;
    setState(() {});
  }

  Widget _buildResults(
    List<MessageSearchResult> results,
    String query,
    ImColorScheme colors,
  ) {
    if (query.isEmpty) {
      return _buildEmptyHint(colors);
    }

    if (results.isEmpty) {
      return _buildNoResults(colors);
    }

    return ListView.separated(
      itemCount: results.length,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        indent: 72,
        color: colors.divider,
      ),
      itemBuilder: (context, index) {
        final result = results[index];
        return _buildResultTile(result, query, colors);
      },
    );
  }

  Widget _buildResultTile(
    MessageSearchResult result,
    String query,
    ImColorScheme colors,
  ) {
    final message = result.message;
    final isGroupChat = JidHelper.isGroupJid(result.conversationBareJid);

    // 获取显示名称
    String displayName;
    if (isGroupChat) {
      // 群聊：使用 groupInfoStreamProvider（自动适配 apiIncremental/hybrid/xmpp 模式）
      final groupInfoAsync = ref.watch(groupInfoStreamProvider(result.conversationBareJid));
      displayName = groupInfoAsync.whenOrNull(
            data: (groupInfo) => groupInfo?.name,
          ) ??
          JidHelper.getJidLocalpart(result.conversationBareJid) ??
          result.conversationBareJid;
    } else {
      // 单聊：优先会话名称，其次用户缓存昵称
      final conversation = ref.watch(conversationByIdProvider(result.conversationBareJid));
      if (conversation?.name != null && conversation!.name.isNotEmpty) {
        displayName = conversation.name;
      } else {
        final userCache = ref.watch(cachedUserCacheProvider(result.conversationBareJid));
        displayName = userCache?.nickname ??
            JidHelper.getJidLocalpart(result.conversationBareJid) ??
            result.conversationBareJid;
      }
    }

    return ListTile(
      leading: ImAvatar(
        bareJid: result.conversationBareJid,
        name: displayName,
        size: 48,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              displayName,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: colors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            TimeFormatter.formatTime(message.timestamp),
            style: TextStyle(
              fontSize: 12,
              color: colors.textTertiary,
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: _buildHighlightedText(
          message.body,
          query,
          colors,
        ),
      ),
      onTap: () => _onResultTap(result),
    );
  }

  /// 构建高亮文本
  Widget _buildHighlightedText(
    String text,
    String query,
    ImColorScheme colors,
  ) {
    if (query.isEmpty) {
      return Text(
        text,
        style: TextStyle(fontSize: 14, color: colors.textSecondary),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }

    final spans = <TextSpan>[];
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();

    int start = 0;
    while (true) {
      final index = lowerText.indexOf(lowerQuery, start);
      if (index == -1) {
        // 添加剩余文本
        if (start < text.length) {
          spans.add(TextSpan(
            text: text.substring(start),
            style: TextStyle(color: colors.textSecondary),
          ));
        }
        break;
      }

      // 添加高亮前的文本
      if (index > start) {
        spans.add(TextSpan(
          text: text.substring(start, index),
          style: TextStyle(color: colors.textSecondary),
        ));
      }

      // 添加高亮文本
      spans.add(TextSpan(
        text: text.substring(index, index + query.length),
        style: TextStyle(
          color: colors.primary,
          fontWeight: FontWeight.w600,
          backgroundColor: colors.primary.withValues(alpha: 0.1),
        ),
      ));

      start = index + query.length;
    }

    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 14),
        children: spans,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// 点击搜索结果
  Future<void> _onResultTap(MessageSearchResult result) async {
    // 获取或创建会话
    final repository = ref.read(conversationRepositoryProvider);
    var conversation = await repository.getConversationByJid(
      result.conversationBareJid,
    );

    // 如果会话不存在，创建临时会话对象
    if (conversation == null) {
      final isGroupChat = JidHelper.isGroupJid(result.conversationBareJid);

      String name;
      if (isGroupChat) {
        // 群聊：使用 groupInfoDataSourceProvider（自动适配 apiIncremental/hybrid/xmpp 模式）
        final groupInfoSource = ref.read(groupInfoDataSourceProvider);
        final groupInfo = await groupInfoSource.getGroupInfo(result.conversationBareJid);
        name = groupInfo?.name ??
            JidHelper.getJidLocalpart(result.conversationBareJid) ??
            result.conversationBareJid;
      } else {
        // 单聊：优先会话名称，其次用户缓存昵称
        final cachedConversation = ref.read(conversationByIdProvider(result.conversationBareJid));
        if (cachedConversation?.name != null && cachedConversation!.name.isNotEmpty) {
          name = cachedConversation.name;
        } else {
          final userCache = ref.read(cachedUserCacheProvider(result.conversationBareJid));
          name = userCache?.nickname ??
              JidHelper.getJidLocalpart(result.conversationBareJid) ??
              result.conversationBareJid;
        }
      }

      conversation = Conversation(
        id: result.conversationBareJid,
        name: name,
        lastMessageTime: DateTime.now().toUtc(),
      );
    }

    if (!mounted) return;

    // 导航到聊天页面，跳转到搜索结果所在的消息
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(
          conversation: conversation!,
          scrollToMessageId: result.message.id,
        ),
      ),
    );
  }

  Widget _buildEmptyHint(ImColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search, size: 64, color: colors.textTertiary),
          const SizedBox(height: 16),
          Text(
            AppLocalizations.of(context).searchChatHistoryHint,
            style: TextStyle(fontSize: 16, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildNoResults(ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off, size: 64, color: colors.textTertiary),
          const SizedBox(height: 16),
          Text(
            l10n.noMessagesFound,
            style: TextStyle(fontSize: 18, color: colors.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tryOtherKeywords,
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}
