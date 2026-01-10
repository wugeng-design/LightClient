import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../data/infrastructure/database/app_database.dart';
import '../../providers/conversation/conversation_provider.dart';
import '../../providers/message/messages_provider.dart';
import '../../theme/im_design_tokens.dart';

/// 未读消息调试页面
///
/// 显示指定会话的所有未读消息，用于调试排查未读计数问题
class DebugUnreadMessagesPage extends ConsumerStatefulWidget {
  const DebugUnreadMessagesPage({
    super.key,
    required this.conversationBareJid,
    required this.conversationName,
    required this.unreadCount,
  });

  /// 会话 JID
  final String conversationBareJid;

  /// 会话名称（显示用）
  final String conversationName;

  /// 当前显示的未读数
  final int unreadCount;

  @override
  ConsumerState<DebugUnreadMessagesPage> createState() =>
      _DebugUnreadMessagesPageState();
}

class _DebugUnreadMessagesPageState
    extends ConsumerState<DebugUnreadMessagesPage> {
  List<Message>? _unreadMessages;
  bool _isLoading = true;
  String? _error;
  int? _syncedUnreadCount; // 同步后的实际未读数

  @override
  void initState() {
    super.initState();
    _loadUnreadMessages();
  }

  Future<void> _loadUnreadMessages() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final messagesDao = ref.read(messagesDaoProvider);
      final messages =
          await messagesDao.getUnreadMessages(widget.conversationBareJid);

      if (mounted) {
        setState(() {
          _unreadMessages = messages;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  /// 同步未读数：基于 Messages 表实际数据更新 Conversations 表
  Future<void> _syncUnreadCount() async {
    try {
      final messagesDao = ref.read(messagesDaoProvider);
      final conversationsDao = ref.read(conversationsDaoProvider);

      // 获取实际未读消息数
      final actualCount =
          await messagesDao.getUnreadCount(widget.conversationBareJid);

      // 更新 Conversations 表
      await conversationsDao.setUnreadCount(widget.conversationBareJid, actualCount);

      if (mounted) {
        setState(() {
          _syncedUnreadCount = actualCount;
        });
        AppToast.success(context, '已同步: $actualCount (原: ${widget.unreadCount})');
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '同步失败: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('未读消息调试'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            onPressed: _syncUnreadCount,
            tooltip: '同步未读数',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadUnreadMessages,
            tooltip: '刷新',
          ),
        ],
      ),
      body: Column(
        children: [
          // 信息卡片
          _buildInfoCard(colors),

          // 消息列表
          Expanded(
            child: _buildMessageList(colors),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard(ImColorScheme colors) {
    return Container(
      margin: const EdgeInsets.all(ImDesignTokens.pagePadding),
      padding: const EdgeInsets.all(ImDesignTokens.spacing12),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: ImDesignTokens.borderRadiusMedium,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoRow('会话名称', widget.conversationName, colors),
          const SizedBox(height: ImDesignTokens.spacing8),
          _buildInfoRow('会话 JID', widget.conversationBareJid, colors),
          const SizedBox(height: ImDesignTokens.spacing8),
          _buildInfoRow(
            'UI 显示未读数',
            _syncedUnreadCount != null
                ? '${widget.unreadCount} → $_syncedUnreadCount ✓'
                : widget.unreadCount.toString(),
            colors,
            highlight: _syncedUnreadCount != null,
          ),
          const SizedBox(height: ImDesignTokens.spacing8),
          _buildInfoRow(
            '数据库查询结果',
            _isLoading
                ? '加载中...'
                : (_unreadMessages?.length.toString() ?? '错误'),
            colors,
            highlight: !_isLoading &&
                _unreadMessages != null &&
                _unreadMessages!.length != widget.unreadCount,
          ),
          if (!_isLoading &&
              _unreadMessages != null &&
              _unreadMessages!.length != widget.unreadCount)
            Padding(
              padding: const EdgeInsets.only(top: ImDesignTokens.spacing8),
              child: Text(
                '⚠️ 数据不一致！点击同步按钮修复',
                style: TextStyle(
                  fontSize: ImDesignTokens.fontSizeCaption,
                  color: colors.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    String label,
    String value,
    ImColorScheme colors, {
    bool canCopy = true, // 默认都可复制
    bool highlight = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(
              fontSize: ImDesignTokens.fontSizeCaption,
              color: colors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: GestureDetector(
            onTap: canCopy
                ? () {
                    Clipboard.setData(ClipboardData(text: value));
                    AppToast.info(context, '已复制');
                  }
                : null,
            child: Text(
              value,
              style: TextStyle(
                fontSize: ImDesignTokens.fontSizeBody,
                color: highlight ? colors.error : colors.textPrimary,
                fontWeight:
                    highlight ? FontWeight.bold : ImDesignTokens.fontWeightRegular,
              ),
            ),
          ),
        ),
        if (canCopy)
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: value));
              AppToast.info(context, '已复制');
            },
            child: Icon(
              Icons.copy,
              size: 14,
              color: colors.textTertiary,
            ),
          ),
      ],
    );
  }

  Widget _buildMessageList(ImColorScheme colors) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: colors.error),
            const SizedBox(height: ImDesignTokens.spacing12),
            Text(
              '加载失败',
              style: TextStyle(
                fontSize: ImDesignTokens.fontSizeTitle,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: ImDesignTokens.spacing8),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: ImDesignTokens.pagePadding),
              child: Text(
                _error!,
                style: TextStyle(
                  fontSize: ImDesignTokens.fontSizeCaption,
                  color: colors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      );
    }

    if (_unreadMessages == null || _unreadMessages!.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline, size: 48, color: colors.success),
            const SizedBox(height: ImDesignTokens.spacing12),
            Text(
              '没有未读消息',
              style: TextStyle(
                fontSize: ImDesignTokens.fontSizeTitle,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: ImDesignTokens.spacing8),
            Text(
              '数据库中没有找到未读消息',
              style: TextStyle(
                fontSize: ImDesignTokens.fontSizeCaption,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(ImDesignTokens.pagePadding),
      itemCount: _unreadMessages!.length,
      separatorBuilder: (_, __) =>
          const SizedBox(height: ImDesignTokens.spacing8),
      itemBuilder: (context, index) {
        final message = _unreadMessages![index];
        return _MessageDebugCard(message: message, colors: colors);
      },
    );
  }
}

/// 单条消息调试卡片
class _MessageDebugCard extends StatelessWidget {
  const _MessageDebugCard({
    required this.message,
    required this.colors,
  });

  // 辅助方法：将毫秒时间戳转换为 ISO8601 字符串
  String _formatTimestamp(int timestamp) {
    return DateTime.fromMillisecondsSinceEpoch(timestamp).toIso8601String();
  }

  final Message message;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(ImDesignTokens.spacing12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: ImDesignTokens.borderRadiusMedium,
        border: Border.all(color: colors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 第一行：ID + 类型
          Row(
            children: [
              Expanded(
                child: Text(
                  'ID: ${message.id}',
                  style: TextStyle(
                    fontSize: ImDesignTokens.fontSizeCaption,
                    color: colors.textTertiary,
                    fontFamily: 'monospace',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: ImDesignTokens.spacing4,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: _getTypeColor(message.type),
                  borderRadius: ImDesignTokens.borderRadiusSmall,
                ),
                child: Text(
                  message.type,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: ImDesignTokens.spacing8),

          // 消息内容
          Text(
            message.body.isEmpty ? '[空消息体]' : message.body,
            style: TextStyle(
              fontSize: ImDesignTokens.fontSizeBody,
              color: colors.textPrimary,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),

          const SizedBox(height: ImDesignTokens.spacing8),
          Divider(height: 1, color: colors.divider),
          const SizedBox(height: ImDesignTokens.spacing8),

          // 详细信息
          _buildDetailRow('fromJid', message.fromJid),
          _buildDetailRow('toJid', message.toJid),
          _buildDetailRow('contentType', message.contentType),
          _buildDetailRow('isSentByMe', message.isSentByMe.toString()),
          _buildDetailRow('isRead', message.isRead.toString()),
          _buildDetailRow('status', message.status),
          _buildDetailRow(
            'timestamp',
            _formatTimestamp(message.timestamp),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: colors.textTertiary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11,
                color: colors.textSecondary,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getTypeColor(String type) {
    switch (type) {
      case 'chat':
        return Colors.blue;
      case 'groupchat':
        return Colors.green;
      case 'headline':
        return Colors.orange;
      case 'error':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}
