/// 消息转发选择器 - Phase 20
///
/// 底部弹出的会话选择器，用于选择转发目标
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/bottom_sheet_title.dart';
import '../../../domain/entities/conversation.dart';
import '../../providers/conversation_provider.dart';
import '../../theme/im_design_tokens.dart';
import '../base/im_avatar.dart';
import '../base/im_group_avatar.dart';

/// 转发消息选择器
///
/// 使用方式：
/// ```dart
/// final selectedConversation = await ForwardMessageSheet.show(
///   context: context,
///   ref: ref,
///   messagePreview: '消息内容预览',
/// );
/// ```
class ForwardMessageSheet extends ConsumerStatefulWidget {
  const ForwardMessageSheet({
    super.key,
    required this.messagePreview,
  });

  /// 消息预览内容
  final String messagePreview;

  /// 显示转发选择器
  ///
  /// 返回选中的会话 JID，null 表示取消
  static Future<String?> show({
    required BuildContext context,
    required WidgetRef ref,
    required String messagePreview,
  }) async {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ForwardMessageSheet(messagePreview: messagePreview),
    );
  }

  @override
  ConsumerState<ForwardMessageSheet> createState() =>
      _ForwardMessageSheetState();
}

class _ForwardMessageSheetState extends ConsumerState<ForwardMessageSheet> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final conversationsAsync = ref.watch(conversationProvider);

    // 获取底部安全区域高度，确保不被导航栏遮挡
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75 + bottomPadding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        children: [
          // 标题
          BottomSheetTitle(
            title: AppLocalizations.of(context).forwardTo,
            onClose: () => Navigator.pop(context),
          ),
          // 搜索框
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: AppLocalizations.of(context).searchConversations,
                prefixIcon: Icon(Icons.search, color: colors.textTertiary),
                filled: true,
                fillColor: colors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onChanged: (value) => setState(() => _searchQuery = value),
            ),
          ),
          // 消息预览
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.chat_bubble_outline,
                    size: 16, color: colors.textTertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.messagePreview,
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.textSecondary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.divider),
          // 会话列表
          Expanded(
            child: conversationsAsync.when(
              data: (conversations) {
                final filtered = _filterConversations(conversations);
                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      AppLocalizations.of(context).noConversations,
                      style: TextStyle(color: colors.textSecondary),
                    ),
                  );
                }
                return ListView.builder(
                  padding: EdgeInsets.only(bottom: bottomPadding),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) => _ConversationTile(
                    conversation: filtered[index],
                    colors: colors,
                    onTap: () => _onConversationSelected(filtered[index]),
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, s) => Center(
                child: Text(
                  AppLocalizations.of(context).loadFailed,
                  style: TextStyle(color: colors.error),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 过滤会话列表
  List<Conversation> _filterConversations(List<Conversation> conversations) {
    if (_searchQuery.isEmpty) return conversations;
    final query = _searchQuery.toLowerCase();
    return conversations.where((c) {
      final name = c.name.toLowerCase();
      final id = c.id.toLowerCase();
      return name.contains(query) || id.contains(query);
    }).toList();
  }

  /// 选中会话
  void _onConversationSelected(Conversation conversation) {
    Navigator.pop(context, conversation.id);
  }
}

/// 会话列表项
class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.colors,
    required this.onTap,
  });

  final Conversation conversation;
  final ImColorScheme colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: conversation.isGroup
          ? ImGroupAvatar(
              roomBareJid: conversation.id,
              members: const [], // 简化显示
              size: 44,
            )
          : ImAvatar(
              bareJid: conversation.id,
              name: conversation.name,
              size: 44,
            ),
      title: Text(
        conversation.name,
        style: TextStyle(
          fontSize: 16,
          color: colors.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: conversation.isGroup
          ? Text(
              AppLocalizations.of(context).groupChat,
              style: TextStyle(
                fontSize: 13,
                color: colors.textSecondary,
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}
