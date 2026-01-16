/// 对比会话列表面板
///
/// 显示单个数据源的会话列表，用于对比调试页面的 Tab 内容。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../widgets/base/im_avatar.dart';

/// 对比会话列表面板
///
/// 显示指定数据源的会话列表，包含：
/// - 数据源名称和状态标签
/// - 加载状态/错误显示
/// - 会话数统计
class ComparisonConversationListPanel extends ConsumerWidget {
  const ComparisonConversationListPanel({
    super.key,
    required this.sourceName,
    required this.sourceDescription,
    required this.sourceColor,
    required this.conversationsAsync,
    this.onRefresh,
  });

  /// 数据源名称（XMPP / API）
  final String sourceName;

  /// 数据源描述
  final String sourceDescription;

  /// 数据源主题色
  final Color sourceColor;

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
    final count = conversationsAsync.valueOrNull?.length ?? 0;
    final isLoading = conversationsAsync.isLoading;
    final hasError = conversationsAsync.hasError;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: sourceColor.withValues(alpha: 0.1),
      child: Row(
        children: [
          // 数据源图标
          Icon(
            sourceName == 'XMPP' ? Icons.storage : Icons.cloud,
            size: 20,
            color: sourceColor,
          ),
          const SizedBox(width: 8),
          // 数据源名称
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sourceName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: sourceColor,
                  ),
                ),
                Text(
                  sourceDescription,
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
                color: sourceColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count 会话',
                style: TextStyle(
                  fontSize: 12,
                  color: sourceColor,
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
          sourceColor: sourceColor,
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
    required this.sourceColor,
  });

  final ConversationDto conversation;
  final Color sourceColor;

  @override
  Widget build(BuildContext context) {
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
                  color: sourceColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(
                  ConversationType.fromValue(conversation.type).displayName,
                  style: TextStyle(fontSize: 9, color: sourceColor),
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
      // 点击显示详情（可选）
      onTap: () => _showDetail(context),
    );
  }

  void _showDetail(BuildContext context) {
    // 显示会话详情弹窗（用于调试查看完整数据）
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(conversation.name),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow('JID', conversation.roomBareJid),
              _buildDetailRow('业务ID', conversation.id.toString()),
              _buildDetailRow('类型', ConversationType.fromValue(conversation.type).displayName),
              _buildDetailRow('社区ID', conversation.communityId?.toString() ?? '-'),
              _buildDetailRow('来源ID', conversation.sourceId?.toString() ?? '-'),
              _buildDetailRow('成员数', conversation.memberCount?.toString() ?? '-'),
              _buildDetailRow('成员版本', conversation.memberVersion?.toString() ?? '-'),
              _buildDetailRow('我的角色', conversation.myRole.toString()),
              _buildDetailRow('未读数', conversation.unreadCount.toString()),
              _buildDetailRow('置顶', conversation.isPinned ? '是' : '否'),
              _buildDetailRow('免打扰', conversation.myMuted ? '是' : '否'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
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
