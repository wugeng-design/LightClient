import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../core/async/cancellation_token.dart';
import '../../../data/features/conversations/datasources/api_conversation_list_source.dart';
import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show communityAggregateItemProvider, conversationListDataSourceProvider;
import '../../../domain/entities/conversation_list_item.dart';
import '../../providers/conversation/conversation_provider.dart' show conversationOperationsProvider;
import '../../providers/infrastructure/coordinator_providers.dart' show mamManagerProvider;
import '../../theme/im_design_tokens.dart';
import '../../widgets/business/conversation_tile.dart';
import '../chat/chat_detail_page.dart';

/// 当前打开的 Slidable Controller（用于手动关闭）
final _openSlidableControllerProvider = StateProvider<SlidableController?>((ref) => null);

/// 社区详情页
///
/// 显示社区信息和社区内的群聊列表。
///
/// 功能:
/// - 显示社区头部信息（文本头像、名称、类型）
/// - 公告群置顶显示（如果有）
/// - 其他群聊列表
/// - 点击群聊进入聊天详情页
/// - **实时更新**：自动响应群聊数据变化（新消息、未读数等）
///
/// 使用方式:
/// ```dart
/// Navigator.push(
///   context,
///   MaterialPageRoute(
///     builder: (_) => CommunityDetailPage(communityId: community.id),
///   ),
/// );
/// ```
class CommunityDetailPage extends ConsumerWidget {
  const CommunityDetailPage({
    super.key,
    required this.communityId,
  });

  /// 社区 ID
  ///
  /// 页面内部会 watch Provider 获取实时数据，确保数据变化时自动更新
  final int communityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 使用 family provider 获取特定社区的实时数据
    // 优势：只有当前社区的数据变化才会触发重建，其他社区的消息不会影响此页面
    final communityItem = ref.watch(communityAggregateItemProvider(communityId));

    if (communityItem == null) {
      // 社区不存在或已被删除
      return Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          title: const Text('社区详情'),
          backgroundColor: colors.surface,
          foregroundColor: colors.textPrimary,
          elevation: 0,
        ),
        body: Center(
          child: Text(
            '社区不存在',
            style: TextStyle(color: colors.textSecondary),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(communityItem.name),
        backgroundColor: colors.surface,
        foregroundColor: colors.textPrimary,
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: () => _onRefresh(ref),
        // VisibilityDetector: 页面不可见时关闭所有 Slidable（类似 iOS viewDidDisappear）
        child: VisibilityDetector(
          key: Key('community_detail_$communityId'),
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
                  ref.read(_openSlidableControllerProvider)?.close();
                  ref.read(_openSlidableControllerProvider.notifier).state = null;
                }
                return false;
              },
              child: ListView(
              children: [
                // 社区头部
                _buildCommunityHeader(communityItem, colors),

                const SizedBox(height: ImDesignTokens.spacing8),

                // 公告群（如果有）
                if (communityItem.announcementGroup != null) ...[
                  _buildSectionHeader('公告群', colors),
                  _buildGroupItem(
                      context, ref, communityItem.announcementGroup!, colors),
                ],

                // 其他群聊
                if (communityItem.otherGroups.isNotEmpty) ...[
                  _buildSectionHeader(
                    '群聊 (${communityItem.otherGroups.length})',
                    colors,
                  ),
                  ...communityItem.otherGroups.map(
                    (group) => _buildGroupItem(context, ref, group, colors),
                  ),
                ],

                // 底部安全区域
                SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
              ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 构建社区头部
  Widget _buildCommunityHeader(
    CommunityAggregateItem communityItem,
    ImColorScheme colors,
  ) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.all(ImDesignTokens.pagePadding),
      child: Row(
        children: [
          // 文本头像
          _buildTextAvatar(communityItem, colors),

          const SizedBox(width: ImDesignTokens.spacing16),

          // 社区信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  communityItem.name,
                  style: TextStyle(
                    fontSize: ImDesignTokens.fontSizeHeadline,
                    fontWeight: ImDesignTokens.fontWeightBold,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: ImDesignTokens.spacing4),
                Text(
                  communityItem.typeName,
                  style: TextStyle(
                    fontSize: ImDesignTokens.fontSizeSubtitle,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建文本头像
  Widget _buildTextAvatar(
    CommunityAggregateItem communityItem,
    ImColorScheme colors,
  ) {
    const size = ImDesignTokens.avatarSizeLarge;
    final backgroundColor = _getAvatarColor(communityItem);
    final text = communityItem.avatarText;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(size / 6), // 圆角矩形
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.36,
          fontWeight: ImDesignTokens.fontWeightBold,
        ),
      ),
    );
  }

  /// 根据社区名称生成固定的头像背景色
  Color _getAvatarColor(CommunityAggregateItem communityItem) {
    const colors = [
      Color(0xFF5B8FF9),
      Color(0xFF5AD8A6),
      Color(0xFF5D7092),
      Color(0xFFF6BD16),
      Color(0xFFE86452),
      Color(0xFF6DC8EC),
      Color(0xFF945FB9),
      Color(0xFFFF9845),
      Color(0xFF1E9493),
      Color(0xFF6F5EF9),
    ];

    final hash = communityItem.name.hashCode.abs();
    return colors[hash % colors.length];
  }

  /// 构建分组标题
  Widget _buildSectionHeader(String title, ImColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ImDesignTokens.pagePadding,
        vertical: ImDesignTokens.spacing8,
      ),
      child: Text(
        title,
        style: TextStyle(
          fontSize: ImDesignTokens.fontSizeCaption,
          fontWeight: ImDesignTokens.fontWeightMedium,
          color: colors.textTertiary,
        ),
      ),
    );
  }

  /// 构建群聊项
  ///
  /// 支持左滑操作：置顶/取消置顶、删除
  Widget _buildGroupItem(
    BuildContext context,
    WidgetRef ref,
    ConversationDto group,
    ImColorScheme colors,
  ) {
    final conversation = group.toDomain();
    // ClipRect 防止 Slidable 滑动时内容越界（如越过侧边栏）
    return ClipRect(
      child: Container(
        color: colors.surface,
        child: Slidable(
          key: ValueKey(conversation.id),
          // groupTag 确保同一组只有一个 Slidable 打开，滑动另一个时自动关闭前一个
          groupTag: 'community_conversations',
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
                icon: conversation.isPinned
                    ? Icons.push_pin_outlined
                    : Icons.push_pin,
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
              WidgetsBinding.instance.addPostFrameCallback((_) {
                try {
                  if (controller != null && controller.animation.value > 0) {
                    final current = ref.read(_openSlidableControllerProvider);
                    if (current != controller) {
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
                  _openChat(context, group);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  /// 打开聊天详情页
  void _openChat(BuildContext context, ConversationDto conversation) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(conversation: conversation.toDomain()),
      ),
    );
  }

  /// 下拉刷新
  ///
  /// 触发的操作：
  /// 1. API 获取该社区的会话列表（带 communityId 参数）
  /// 2. 后台成员同步（对比 memberVersion 增量拉取）
  /// 3. MAM 消息同步（获取最新消息）
  Future<void> _onRefresh(WidgetRef ref) async {
    final dataSource = ref.read(conversationListDataSourceProvider);

    // 仅 ApiConversationListSource 支持社区级别刷新
    if (dataSource is ApiConversationListSource) {
      // 1. 刷新会话列表 + 后台成员同步
      final conversations = await dataSource.refreshCommunity(communityId);

      // 2. 触发 MAM 刷新最新消息
      if (conversations.isNotEmpty) {
        final conversationJids = conversations.map((c) => c.roomBareJid).toList();
        try {
          final mamManager = ref.read(mamManagerProvider);
          final token = CancellationToken();
          // 不等待完成，后台执行
          mamManager.fetchForConversations(conversationJids, token, priority: true);
        } catch (e) {
          // MAM 刷新失败静默处理
        }
      }
    }
  }
}
