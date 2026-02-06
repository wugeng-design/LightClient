import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../../../core/i18n/app_localizations.dart';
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

  /// 头部区域背景色（白色）
  static const _headerBackgroundColor = Colors.white;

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
          backgroundColor: _headerBackgroundColor,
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
        title: Text(AppLocalizations.of(context).getCommunityTypeName(communityItem.type)),
        centerTitle: true,
        backgroundColor: _headerBackgroundColor,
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
                // 导航栏分割线
                Divider(
                  height: 1,
                  thickness: 1,
                  color: colors.divider,
                ),
                // 社区头部
                _buildCommunityHeader(context, communityItem, colors),

                // 列表区域（白色背景）
                Container(
                  color: Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 公告群（如果有）
                      if (communityItem.announcementGroup != null)
                        _buildGroupItem(
                          context,
                          ref,
                          communityItem.announcementGroup!,
                          colors,
                          displayName: AppLocalizations.of(context).announcement,
                        ),
                      // 群聊
                      if (communityItem.otherGroups.isNotEmpty) ...[
                        // 公告群和群聊之间的分隔线
                        if (communityItem.announcementGroup != null)
                          Divider(
                            height: 1,
                            thickness: 1,
                            indent: ImDesignTokens.pagePadding,
                            endIndent: ImDesignTokens.pagePadding,
                            color: colors.divider,
                          ),
                        _buildSectionHeader(AppLocalizations.of(context).groupChat, colors),
                        ...communityItem.otherGroups.map(
                          (group) => _buildGroupItem(context, ref, group, colors),
                        ),
                      ],
                      // 底部安全区域
                      SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
                    ],
                  ),
                ),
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
    BuildContext context,
    CommunityAggregateItem communityItem,
    ImColorScheme colors,
  ) {
    return Column(
      children: [
        Container(
          color: _headerBackgroundColor,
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
                        fontSize: ImDesignTokens.fontSizeTitle,
                        fontWeight: ImDesignTokens.fontWeightBold,
                        color: colors.textPrimary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: ImDesignTokens.spacing4),
                    Text(
                      AppLocalizations.of(context).getCommunityTypeName(communityItem.type),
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
        ),
        // 社区头部底部间隔区块（露出背景色）
        Container(
          height: 12,
          color: colors.background,
        ),
      ],
    );
  }

  /// 构建类型图标头像
  ///
  /// 社区类型图标，使用 ClipOval 裁剪为正圆
  Widget _buildTextAvatar(
    CommunityAggregateItem communityItem,
    ImColorScheme colors,
  ) {
    const size = ImDesignTokens.avatarSizeMedium;
    final imagePath = _getTypeAvatarImagePath(communityItem);

    return ClipOval(
      child: Image.asset(
        imagePath,
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }

  /// 获取社区类型对应的头像图片路径
  String _getTypeAvatarImagePath(CommunityAggregateItem communityItem) {
    switch (communityItem.type) {
      case 1: // 培训社区
        return 'assets/images/community/ic_community_training.png';
      case 2: // 合作社区
        return 'assets/images/community/ic_community_cooperation.png';
      case 3: // 员工社区
        return 'assets/images/community/ic_community_employee.png';
      default:
        return 'assets/images/community/ic_community_training.png';
    }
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
  /// [displayName] 可选的显示名称，用于覆盖原始名称（如公告群显示为"公告"）
  Widget _buildGroupItem(
    BuildContext context,
    WidgetRef ref,
    ConversationDto group,
    ImColorScheme colors, {
    String? displayName,
  }) {
    var conversation = group.toDomain();
    // 如果指定了 displayName，使用覆盖的名称
    if (displayName != null) {
      conversation = conversation.copyWith(name: displayName);
    }
    // ClipRect 防止 Slidable 滑动时内容越界（如越过侧边栏）
    // 背景色由外层 Container 控制，此处不重复设置
    return ClipRect(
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
