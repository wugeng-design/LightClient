/// 消息转发选择器 - Phase 20
///
/// 底部弹出的会话选择器，用于选择转发目标
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/common/async_value_builder.dart';
import '../../../../../shared/widgets/overlay/bottom_sheet_title.dart';
import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListItemsProvider;
import '../../../domain/entities/conversation_list_item.dart';
import '../../theme/im_design_tokens.dart';
import '../base/im_avatar.dart';
import '../base/im_group_avatar.dart';

/// 转发消息选择器
///
/// 使用与会话列表相同的数据源，保持一致性。
/// 支持排除当前会话（避免转发给自己）。
///
/// 使用方式：
/// ```dart
/// final selectedConversation = await ForwardMessageSheet.show(
///   context: context,
///   ref: ref,
///   messagePreview: '消息内容预览',
///   excludeConversationId: currentConversationId,  // 可选：排除当前会话
/// );
/// ```
class ForwardMessageSheet extends ConsumerStatefulWidget {
  const ForwardMessageSheet({
    super.key,
    required this.messagePreview,
    this.excludeConversationId,
  });

  /// 消息预览内容
  final String messagePreview;

  /// 要排除的会话 ID（通常是当前会话，避免转发给自己）
  final String? excludeConversationId;

  /// 显示转发选择器
  ///
  /// 返回选中的会话 [ConversationDto]，null 表示取消
  ///
  /// 返回完整的 ConversationDto 而非 JID，以便调用方直接使用，
  /// 避免从数据库重新查询（在 apiIncremental 模式下 conversations 表可能没有完整数据）
  static Future<ConversationDto?> show({
    required BuildContext context,
    required WidgetRef ref,
    required String messagePreview,
    String? excludeConversationId,
  }) async {
    return showModalBottomSheet<ConversationDto>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ForwardMessageSheet(
        messagePreview: messagePreview,
        excludeConversationId: excludeConversationId,
      ),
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
    // 使用与会话列表相同的数据源
    final listItemsAsync = ref.watch(conversationListItemsProvider);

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
            child: AsyncValueBuilder<List<ConversationListItem>>(
              value: listItemsAsync,
              onRetry: () => ref.invalidate(conversationListItemsProvider),
              builder: (listItems) {
                // 展开社区聚合项，获取所有会话
                final allConversations = _extractConversations(listItems);
                final filtered = _filterConversations(allConversations);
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
            ),
          ),
        ],
      ),
    );
  }

  /// 从 ConversationListItem 列表中提取所有会话
  ///
  /// - SingleConversationItem: 直接提取会话
  /// - CommunityAggregateItem: 展开所有子群（公告群 + 普通群）
  List<ConversationDto> _extractConversations(List<ConversationListItem> items) {
    final result = <ConversationDto>[];
    for (final item in items) {
      switch (item) {
        case SingleConversationItem(:final conversation):
          result.add(conversation);
        case CommunityAggregateItem():
          result.addAll(item.allConversations);
      }
    }
    return result;
  }

  /// 过滤会话列表（排除当前会话 + 搜索）
  List<ConversationDto> _filterConversations(List<ConversationDto> conversations) {
    var filtered = conversations;

    // 排除当前会话
    if (widget.excludeConversationId != null) {
      filtered = filtered
          .where((c) => c.roomBareJid != widget.excludeConversationId)
          .toList();
    }

    // 搜索过滤
    // 🔧 修复：只通过 name 搜索，不通过 roomBareJid 搜索
    // 避免通过试探暴露内部 JID 信息
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filtered = filtered.where((c) {
        final name = c.name.toLowerCase();
        return name.contains(query);
      }).toList();
    }

    return filtered;
  }

  /// 选中会话
  void _onConversationSelected(ConversationDto conversation) {
    Navigator.pop(context, conversation);
  }
}

/// 会话列表项
class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.colors,
    required this.onTap,
  });

  final ConversationDto conversation;
  final ImColorScheme colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // type=1 是群聊，type=0 是单聊
    final isGroup = conversation.type == 1;
    return ListTile(
      leading: isGroup
          ? ImGroupAvatar(
              roomBareJid: conversation.roomBareJid,
              members: const [], // 简化显示
              size: 44,
            )
          : ImAvatar(
              bareJid: conversation.roomBareJid,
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
      subtitle: isGroup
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
