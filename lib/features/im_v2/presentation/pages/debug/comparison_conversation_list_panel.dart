/// 对比会话列表面板
///
/// 显示单个数据源的会话列表，用于对比调试页面的 Tab 内容。
/// 点击会话时使用 [ComparisonNavigator] 导航，保持数据源模式。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../widgets/base/im_avatar.dart';
import 'comparison_navigation.dart';

/// 对比会话列表面板
///
/// 显示指定数据源模式的会话列表，包含：
/// - 数据源名称和状态标签
/// - 加载状态/错误显示
/// - 会话数统计
/// - 点击事件使用 [ComparisonNavigator] 导航
class ComparisonConversationListPanel extends ConsumerWidget {
  const ComparisonConversationListPanel({
    super.key,
    required this.mode,
    required this.conversationsAsync,
    this.onRefresh,
  });

  /// 数据源模式
  final DataSourceMode mode;

  /// 会话列表（异步状态）
  final AsyncValue<List<ConversationDto>> conversationsAsync;

  /// 刷新回调
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        // 头部状态栏
        _buildHeader(context),
        const Divider(height: 1),
        // 会话列表
        Expanded(
          child: conversationsAsync.when(
            data: (conversations) => _buildList(context, conversations),
            loading: () => _buildLoading(),
            error: (error, stack) => _buildError(context, error),
          ),
        ),
      ],
    );
  }

  /// 构建头部状态栏
  Widget _buildHeader(BuildContext context) {
    final modeColor = getDataSourceModeColor(mode);
    final count = conversationsAsync.valueOrNull?.length ?? 0;
    final isLoading = conversationsAsync.isLoading;
    final hasError = conversationsAsync.hasError;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: modeColor.withValues(alpha: 0.1),
      child: Row(
        children: [
          // 数据源图标
          Icon(
            getDataSourceModeIcon(mode),
            size: 20,
            color: modeColor,
          ),
          const SizedBox(width: 8),
          // 数据源名称
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mode.displayName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: modeColor,
                  ),
                ),
                Text(
                  mode.description,
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
          // 状态标签
          if (isLoading)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (hasError)
            const Icon(Icons.error, size: 20, color: Colors.red)
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: modeColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count 会话',
                style: TextStyle(
                  fontSize: 12,
                  color: modeColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          // 刷新按钮
          if (onRefresh != null) ...[
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: onRefresh,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ],
      ),
    );
  }

  /// 构建会话列表
  Widget _buildList(BuildContext context, List<ConversationDto> conversations) {
    if (conversations.isEmpty) {
      return _buildEmpty();
    }

    // 按置顶和最后消息时间排序
    final sorted = List<ConversationDto>.from(conversations)
      ..sort((a, b) {
        // 置顶优先
        if (a.isPinned && !b.isPinned) return -1;
        if (!a.isPinned && b.isPinned) return 1;
        // 按最后消息时间降序
        final aTime = a.lastMessageTime;
        final bTime = b.lastMessageTime;
        if (aTime == null && bTime == null) return 0;
        if (aTime == null) return 1;
        if (bTime == null) return -1;
        return bTime.compareTo(aTime);
      });

    return ListView.builder(
      itemCount: sorted.length,
      itemBuilder: (context, index) {
        final conversation = sorted[index];
        return _ConversationTile(
          conversation: conversation,
          mode: mode,
        );
      },
    );
  }

  /// 构建加载中状态
  Widget _buildLoading() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('加载中...', style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  /// 构建错误状态
  Widget _buildError(BuildContext context, Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              '加载失败',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[700],
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              style: const TextStyle(fontSize: 12, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            if (onRefresh != null) ...[
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh),
                label: const Text('重试'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 构建空状态
  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox, size: 48, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            '暂无会话',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }
}

/// 会话列表项
class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.mode,
  });

  final ConversationDto conversation;
  final DataSourceMode mode;

  @override
  Widget build(BuildContext context) {
    final modeColor = getDataSourceModeColor(mode);

    return ListTile(
      dense: true,
      leading: Stack(
        children: [
          ImAvatar.small(
            bareJid: conversation.roomBareJid,
            name: conversation.name,
            avatarUrl: conversation.avatar,
          ),
          // 未读数角标
          if (conversation.unreadCount > 0)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(8),
                ),
                constraints: const BoxConstraints(minWidth: 16),
                child: Text(
                  conversation.unreadCount > 99
                      ? '99+'
                      : '${conversation.unreadCount}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              conversation.name,
              style: const TextStyle(fontSize: 14),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // 置顶标记
          if (conversation.isPinned)
            Container(
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
              child: const Text(
                '置顶',
                style: TextStyle(fontSize: 10, color: Colors.orange),
              ),
            ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 最后消息
          if (conversation.lastMessage != null)
            Text(
              conversation.lastMessage!,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          // 元信息
          Row(
            children: [
              // 会话类型
              Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: modeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(
                  ConversationType.fromValue(conversation.type).displayName,
                  style: TextStyle(fontSize: 9, color: modeColor),
                ),
              ),
              // 成员数
              if (conversation.memberCount != null)
                Text(
                  '${conversation.memberCount}人',
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              // 我的角色
              if (conversation.isAdmin)
                Container(
                  margin: const EdgeInsets.only(left: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Text(
                    conversation.isOwner ? '群主' : '管理员',
                    style: const TextStyle(fontSize: 9, color: Colors.green),
                  ),
                ),
            ],
          ),
        ],
      ),
      trailing: conversation.lastMessageTime != null
          ? Text(
              _formatTime(conversation.lastMessageTime!),
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            )
          : null,
      onTap: () => _onTap(context),
    );
  }

  void _onTap(BuildContext context) {
    // 使用 ComparisonNavigator 导航，保持数据源模式
    if (conversation.isGroup) {
      ComparisonNavigator.toGroupDetailFromDto(
        context,
        conversationDto: conversation,
        mode: mode,
      );
    } else {
      ComparisonNavigator.toChatDetailFromDto(
        context,
        conversationDto: conversation,
        mode: mode,
      );
    }
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inMinutes < 1) {
      return '刚刚';
    } else if (diff.inHours < 1) {
      return '${diff.inMinutes}分钟前';
    } else if (diff.inDays < 1) {
      return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}天前';
    } else {
      return '${time.month}/${time.day}';
    }
  }
}
