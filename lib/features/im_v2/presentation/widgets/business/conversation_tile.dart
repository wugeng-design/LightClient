import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../domain/entities/conversation.dart';
import '../../providers/group/group_members_provider.dart' show groupMemberMapProvider;
import '../../providers/infrastructure/coordinator_providers.dart' show triggerConversationMamProvider;
import '../../providers/user/im_user_info_provider.dart' show resolveNicknameProvider;
import '../../theme/im_design_tokens.dart';
import '../base/im_avatar.dart';
// import '../base/im_badge.dart'; // 暂时隐藏未读数，改用头像红点
import '../base/im_time_label.dart';
import '../input/mention_utils.dart';

/// 会话列表项组件
///
/// 微信风格的会话列表项，整合 Avatar + Badge + TimeLabel
///
/// 功能:
/// - 显示头像、名称、最后消息、时间、未读数
/// - 置顶背景色区分
/// - 免打扰图标
/// - 未读时名称加粗
/// - 支持点击事件
/// - 群聊使用群名头像 (显示群名前4个字符，群名不变则头像不闪烁)
/// - 单聊显示在线状态 (Phase 23)
class ConversationTile extends ConsumerWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    @Deprecated('不再使用，群头像从缓存获取') this.memberPreviews,
    this.onTap,
    this.onBadgeLongPress,
  });

  /// 会话数据
  final Conversation conversation;

  /// @deprecated 不再使用，群头像从缓存获取
  final List<dynamic>? memberPreviews;

  /// 点击回调
  final VoidCallback? onTap;

  /// 长按未读角标回调（用于调试）
  final VoidCallback? onBadgeLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 使用 Builder 确保在正确的 Theme context 中获取颜色
    return Builder(
      builder: (context) {
        final colors = ImDesignTokens.colorSchemeOf(context);

        // 🔧 优化：使用 VisibilityDetector 预加载群成员数据
        // 当群会话在列表中可见时，提前加载成员数据
        // 这样进入群聊时 isSentByMe 判断可以立即正确，避免消息位置闪动
        Widget tile = Material(
          color: conversation.isPinned
              ? colors.surfaceVariant // 置顶背景色
              : colors.surface, // 普通项白色背景
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 78, // 固定高度（微信风格）- 适配 54px 头像
              padding: const EdgeInsets.symmetric(
                horizontal: ImDesignTokens.pagePadding,
                vertical: ImDesignTokens.spacing12,
              ),
              child: Row(
                children: [
                  // 左侧：头像 (群聊使用组合头像，单聊显示在线状态)
                  _buildAvatar(ref, colors),

                  const SizedBox(width: ImDesignTokens.spacing12),

                  // 右侧：两行内容
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // 第一行：Name + Time
                        _buildFirstRow(context, colors),

                        // 第二行：Message + Badge
                        _buildSecondRow(context, colors, ref),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        // 群聊时添加可见性检测，预加载成员数据和拉取最新消息
        if (conversation.isGroup) {
          tile = VisibilityDetector(
            key: Key('group_preload_${conversation.id}'),
            onVisibilityChanged: (info) {
              if (info.visibleFraction > 0) {
                // 群会话可见时，触发成员数据预加载（不阻塞 UI）
                // 使用 ref.read 避免重复订阅
                ref.read(groupMemberMapProvider(conversation.id));

                // 🔧 修复：如果群没有消息记录，主动拉取最新消息
                // 场景：已加入的群在会话列表显示"暂无消息"，需要拉取 MAM 更新
                final hasNoMessage = conversation.lastMessage == null ||
                    conversation.lastMessage!.isEmpty;
                if (hasNoMessage) {
                  ref.read(triggerConversationMamProvider(conversation.id));
                }
              }
            },
            child: tile,
          );
        }

        return tile;
      },
    );
  }

  /// 构建第一行：Name + Time
  Widget _buildFirstRow(BuildContext context, ImColorScheme colors) {
    return Row(
      children: [
        // 名称区域（可扩展）
        Expanded(
          child: Row(
            children: [
              // 名称（有未读时加粗）
              Flexible(
                child: Text(
                  conversation.name,
                  style: TextStyle(
                    fontSize: ImDesignTokens.fontSizeTitle,
                    fontWeight: conversation.unreadCount > 0
                        ? ImDesignTokens.fontWeightBold
                        : ImDesignTokens.fontWeightRegular,
                    color: colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // 免打扰图标 - 本期不做，隐藏
              // if (conversation.isMuted)
              //   Padding(
              //     padding: const EdgeInsets.only(
              //       left: ImDesignTokens.spacing4,
              //     ),
              //     child: Icon(
              //       Icons.notifications_off,
              //       size: 14,
              //       color: colors.textTertiary,
              //     ),
              //   ),
            ],
          ),
        ),

        const SizedBox(width: ImDesignTokens.spacing8),

        // 时间（时间戳为0时不显示，避免显示 1970/01/01）
        if (conversation.lastMessageTime.millisecondsSinceEpoch > 0)
          ImTimeLabel(
            utcTime: conversation.lastMessageTime,
            format: TimeLabelFormat.conversation,
          ),
      ],
    );
  }

  /// 构建第二行：Message + Badge
  Widget _buildSecondRow(BuildContext context, ImColorScheme colors, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // 草稿优先显示（微信风格）
    final rawText = conversation.draft != null
        ? conversation.draft!
        : (conversation.lastMessage ?? l10n.noMessages);

    // 格式化 @提及：@[nickname](userId) → @nickname
    var displayText = formatMentionsSimple(rawText);

    // 群聊：动态解析发送者昵称
    // lastMessage 格式: "{nickname}: {content}" 或纯内容
    if (conversation.isGroup && conversation.draft == null) {
      displayText = _resolveGroupMessagePreview(displayText, ref);
    }

    return Row(
      children: [
        // 最后消息或草稿
        Expanded(
          child: conversation.draft != null
              ? _buildDraftText(context, displayText, colors)
              : Text(
                  displayText,
                  style: TextStyle(
                    fontSize: ImDesignTokens.fontSizeBody,
                    color: colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
        ),

        // 未读角标 - 暂时隐藏，改用头像红点显示
        // if (conversation.unreadCount > 0)
        //   GestureDetector(
        //     onLongPress: onBadgeLongPress,
        //     child: Padding(
        //       padding: const EdgeInsets.only(left: ImDesignTokens.spacing8),
        //       child: ImBadge.count(count: conversation.unreadCount),
        //     ),
        //   ),
      ],
    );
  }

  /// 解析群消息预览中的发送者昵称
  ///
  /// 将 XMPP 昵称（如 `user52`）替换为业务昵称
  /// 格式: "{xmppNickname}: {content}" → "{businessNickname}: {content}"
  ///
  /// 使用统一的 resolveNicknameProvider 进行昵称解析
  String _resolveGroupMessagePreview(String preview, WidgetRef ref) {
    // 解析格式: "{nickname}: {content}"
    final colonIndex = preview.indexOf(': ');
    if (colonIndex <= 0) {
      // 没有昵称前缀，直接返回
      return preview;
    }

    final xmppNickname = preview.substring(0, colonIndex);
    final content = preview.substring(colonIndex + 2);

    // 构造 occupantFullJid：{roomJid}/{xmppNickname}
    final occupantFullJid = '${conversation.id}/$xmppNickname';

    // 使用统一的昵称解析 Provider
    final resolvedNickname = ref.watch(resolveNicknameProvider((
      conversationBareJid: conversation.id,
      authorId: occupantFullJid,
      isGroupChat: true,
    )));

    return '$resolvedNickname: $content';
  }

  /// 构建草稿文本（红色"[草稿]"前缀 + 内容）
  Widget _buildDraftText(BuildContext context, String draftContent, ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        children: [
          // 红色 "[草稿]" 前缀
          TextSpan(
            text: '${l10n.draft} ',
            style: TextStyle(
              fontSize: ImDesignTokens.fontSizeBody,
              color: const Color(0xFFFF3B30), // 微信红
              fontWeight: ImDesignTokens.fontWeightMedium,
            ),
          ),
          // 草稿内容
          TextSpan(
            text: draftContent,
            style: TextStyle(
              fontSize: ImDesignTokens.fontSizeBody,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建头像 (单聊/群聊/系统通知/公告群)
  ///
  /// 系统通知：使用固定的通知图标
  /// 公告群：使用固定的公告图标
  /// 群聊：优先使用自定义头像，否则使用九宫格成员头像合成
  /// 单聊：不显示在线状态
  Widget _buildAvatar(WidgetRef ref, ImColorScheme colors) {
    const size = ImDesignTokens.avatarSizeMedium;

    // 是否有未读消息
    final hasUnread = conversation.unreadCount > 0;

    // 系统通知：使用固定的通知图标
    if (conversation.isSystemChat) {
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/community/ic_notication.png',
                width: size,
                height: size,
                fit: BoxFit.contain,
              ),
            ),
            // 未读红点
            if (hasUnread)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors.unreadDot,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // 公告群：始终使用固定的公告图标
    if (conversation.isAnnouncementGroup) {
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/community/ic_community_notified.png',
                width: size,
                height: size,
                fit: BoxFit.contain,
              ),
            ),
            // 未读红点
            if (hasUnread)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors.unreadDot,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // 普通群聊：优先使用自定义头像，否则使用九宫格成员头像合成
    // conversation.id 对于群聊是 roomBareJid（如 "room@conference.server.com"）
    if (conversation.isGroup) {
      // 群聊：优先使用自定义头像，否则使用九宫格成员头像合成
      final hasCustomAvatar = conversation.avatarUrl != null &&
          conversation.avatarUrl!.isNotEmpty;
      return ImAvatar.medium(
        bareJid: conversation.id,
        name: conversation.name,
        avatarUrl: conversation.avatarUrl,
        isGroupNameAvatar: true, // 占位符使用群名模式
        useGroupGridAvatar: !hasCustomAvatar, // 无自定义头像时使用九宫格
        showUnreadDot: hasUnread, // 未读红点
      );
    }

    // 单聊：不显示在线状态
    return ImAvatar.medium(
      bareJid: conversation.id,
      name: conversation.name,
      avatarUrl: conversation.avatarUrl,
      showUnreadDot: hasUnread, // 未读红点
    );
  }
}
