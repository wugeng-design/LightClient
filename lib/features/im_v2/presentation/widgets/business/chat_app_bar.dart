import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../providers/group/unified_group_info_provider.dart';
import '../../../domain/entities/conversation.dart';
import '../../providers/group/group_members_provider.dart' show groupMembersProvider, cachedApiUserProvider;
import '../../theme/im_design_tokens.dart';
import '../base/im_avatar.dart';

/// 聊天页 AppBar
///
/// 提取自 ChatDetailPage，支持单聊和群聊
///
/// 功能:
/// - 显示头像和名称
/// - 返回按钮
/// - 更多按钮（进入会话设置）
/// - 群聊可扩展显示成员数等（自动获取成员数据）
/// - Phase 12.1.3.4: 显示对方输入状态
/// - Phase 21: 多选模式操作按钮
/// - 单聊优化：从 ImUserCache 获取对方最新昵称/头像
class ChatAppBar extends ConsumerWidget implements PreferredSizeWidget {
  const ChatAppBar({
    super.key,
    required this.conversation,
    this.memberCount,
    this.onBackPressed,
    this.onMorePressed,
    this.isTyping = false,
    // Phase 21: 多选模式
    this.isSelectionMode = false,
    this.selectedCount = 0,
    this.onMultiSelectToggle,
  });

  /// 会话信息
  final Conversation conversation;

  /// Phase 13: 群成员总数
  final int? memberCount;

  /// 返回按钮回调（默认 Navigator.pop）
  final VoidCallback? onBackPressed;

  /// 更多按钮回调
  final VoidCallback? onMorePressed;

  /// Phase 12.1.3.4: 对方是否正在输入
  final bool isTyping;

  // ===========================================================================
  // Phase 21: 多选模式
  // ===========================================================================

  /// 是否处于多选模式
  final bool isSelectionMode;

  /// 已选中的消息数量
  final int selectedCount;

  /// 多选模式切换回调
  final VoidCallback? onMultiSelectToggle;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // Phase 21: 多选模式下显示不同的 AppBar
    if (isSelectionMode) {
      return _buildSelectionModeAppBar(context, colors);
    }

    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
        onPressed: onBackPressed ?? () => Navigator.of(context).pop(),
      ),
      title: _buildTitle(ref, colors),
      centerTitle: true,
      actions: [
        IconButton(
          icon: Icon(Icons.more_horiz, color: colors.textPrimary),
          onPressed: onMorePressed,
        ),
      ],
    );
  }

  /// Phase 21: 构建多选模式 AppBar
  ///
  /// 简化版：只显示关闭按钮和选中数量，操作按钮在底部栏
  Widget _buildSelectionModeAppBar(BuildContext context, ImColorScheme colors) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.close, color: colors.textPrimary),
        onPressed: onMultiSelectToggle, // 退出多选模式
      ),
      title: Text(
        selectedCount > 0
            ? AppLocalizations.of(context).selectedCount(selectedCount)
            : AppLocalizations.of(context).selectMessages,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
    );
  }

  /// 构建标题区域（头像 + 名称 + 输入状态）
  Widget _buildTitle(WidgetRef ref, ImColorScheme colors) {
    // 获取群成员数（用于显示"群聊 (N)"）
    final effectiveMemberCount = _getEffectiveMemberCount(ref);

    // 单聊：从 ImUserCache 获取对方最新昵称
    // conversation.id 对于单聊是对方的 bareJid
    final displayName = _getDisplayName(ref);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 头像 (群聊使用组合头像)
        _buildAvatar(ref),
        const SizedBox(width: 8),
        // 名称 + 输入状态
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                displayName,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              // Phase 12.1.3.4: 显示输入状态
              if (isTyping)
                Builder(
                  builder: (context) => Text(
                    AppLocalizations.of(context).typing,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              // Phase 13: 群聊显示成员数
              if (conversation.isGroup && !isTyping && effectiveMemberCount != null)
                Builder(
                  builder: (context) => Text(
                    AppLocalizations.of(context).groupMembersCount(effectiveMemberCount),
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// 获取显示名称
  ///
  /// 单聊：优先从 ApiUsers 获取业务昵称，fallback 到 conversation.name
  /// 群聊：优先从统一群信息 Provider 获取最新群名，fallback 到 conversation.name
  String _getDisplayName(WidgetRef ref) {
    if (conversation.isGroup) {
      // 群聊：响应式获取最新群名（使用统一 Provider）
      final groupName = ref.watch(groupNameProvider(conversation.id));
      if (groupName != null && groupName.isNotEmpty) {
        return groupName;
      }
      return conversation.name;
    }

    // 单聊：从 ApiUsers 获取业务用户昵称（优先级：业务数据 > conversation.name）
    final apiUser = ref.watch(cachedApiUserProvider(conversation.id));
    final cachedName = apiUser?.name;
    if (cachedName != null && cachedName.isNotEmpty) {
      return cachedName;
    }

    return conversation.name;
  }

  /// 获取有效的成员数
  int? _getEffectiveMemberCount(WidgetRef ref) {
    // 优先使用外部传入的
    if (memberCount != null) return memberCount;

    // 群聊时从 Provider 获取
    if (conversation.isGroup) {
      final membersAsync = ref.watch(groupMembersProvider(conversation.id));
      return membersAsync.valueOrNull?.length;
    }

    return null;
  }

  /// Phase 13: 构建头像 (单聊/群聊/系统通知/公告群)
  ///
  /// 系统通知：使用固定的通知图标
  /// 公告群：使用固定的公告图标
  /// 群聊：启用群名头像模式（isGroupNameAvatar），响应式获取最新群名
  /// 单聊：优先从 ApiUsers 获取业务用户头像
  Widget _buildAvatar(WidgetRef ref) {
    const size = ImDesignTokens.avatarSizeSmall;

    // 系统通知：使用固定的通知图标
    if (conversation.isSystemChat) {
      return ClipOval(
        child: Image.asset(
          'assets/images/community/ic_notication.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }

    // 公告群：始终使用固定的公告图标
    if (conversation.isAnnouncementGroup) {
      return ClipOval(
        child: Image.asset(
          'assets/images/community/ic_community_notified.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }

    // 普通群聊：优先使用自定义头像，否则使用九宫格成员头像合成
    // 使用 medium 尺寸以复用会话列表已生成的九宫格头像缓存
    if (conversation.isGroup) {
      // 群聊：响应式获取最新群名用于群名头像（使用统一 Provider）
      final groupName = ref.watch(groupNameProvider(conversation.id));
      final displayName = (groupName != null && groupName.isNotEmpty)
          ? groupName
          : conversation.name;

      // 群聊：优先使用自定义头像，否则使用九宫格成员头像合成
      final hasCustomAvatar = conversation.avatarUrl != null &&
          conversation.avatarUrl!.isNotEmpty;

      return ImAvatar.medium(
        bareJid: conversation.id,
        name: displayName,
        avatarUrl: conversation.avatarUrl,
        isGroupNameAvatar: true, // 占位符使用群名模式
        useGroupGridAvatar: !hasCustomAvatar, // 无自定义头像时使用九宫格
      );
    }

    // 单聊：从 ApiUsers 获取业务用户头像（优先级：业务数据 > conversation 数据）
    final apiUser = ref.watch(cachedApiUserProvider(conversation.id));
    final displayAvatar = apiUser?.avatar ?? conversation.avatarUrl;
    final displayName = (apiUser?.name?.isNotEmpty ?? false)
        ? apiUser!.name!
        : conversation.name;

    return ImAvatar.small(
      bareJid: conversation.id,
      name: displayName,
      avatarUrl: displayAvatar,
    );
  }
}
