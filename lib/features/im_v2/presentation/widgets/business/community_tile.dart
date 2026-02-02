import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/conversation_list_item.dart';
import '../../providers/user/im_user_info_provider.dart' show resolveNicknameProvider;
import '../../theme/im_design_tokens.dart';
// import '../base/im_badge.dart'; // 暂时隐藏未读数，改用头像红点
import '../base/im_time_label.dart';

/// 社区聚合列表项组件
///
/// 微信风格的社区聚合项，显示社区信息和群数量。
///
/// 功能:
/// - 文本头像（社区名称前1-2个字符）
/// - 显示社区名称和群数量
/// - 聚合未读数
/// - 最后活动时间
/// - 支持点击事件（进入社区详情页）
///
/// 使用方式:
/// ```dart
/// CommunityTile(
///   item: communityAggregateItem,
///   onTap: () => Navigator.push(context, CommunityDetailPage(...)),
/// )
/// ```
class CommunityTile extends ConsumerWidget {
  const CommunityTile({
    super.key,
    required this.item,
    this.onTap,
  });

  /// 社区聚合数据
  final CommunityAggregateItem item;

  /// 点击回调
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Material(
      color: colors.surface, // 白色背景
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 78, // 固定高度（与普通会话保持一致）
          padding: const EdgeInsets.symmetric(
            horizontal: ImDesignTokens.pagePadding,
            vertical: ImDesignTokens.spacing12,
          ),
          child: Row(
            children: [
              // 左侧：文本头像
              _buildTextAvatar(colors),

              const SizedBox(width: ImDesignTokens.spacing12),

              // 右侧：两行内容
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // 第一行：Name + Time
                    _buildFirstRow(colors),

                    // 第二行：群数量 + Badge
                    _buildSecondRow(colors, ref),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建类型图标头像
  ///
  /// 社区类型图标，使用 ClipOval 裁剪为正圆
  /// 有未读消息时在右上角显示红点
  Widget _buildTextAvatar(ImColorScheme colors) {
    const size = ImDesignTokens.avatarSizeMedium;
    final imagePath = _getTypeAvatarImagePath();
    final hasUnread = item.unreadCount > 0;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none, // 允许红点超出边界
        children: [
          ClipOval(
            child: Image.asset(
              imagePath,
              width: size,
              height: size,
              fit: BoxFit.cover,
            ),
          ),
          // 未读红点（微信风格）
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

  /// 获取社区类型对应的头像图片路径
  String _getTypeAvatarImagePath() {
    switch (item.type) {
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

  /// 构建第一行：Name + Time
  Widget _buildFirstRow(ImColorScheme colors) {
    return Row(
      children: [
        // 社区名称
        Expanded(
          child: Text(
            item.name,
            style: TextStyle(
              fontSize: ImDesignTokens.fontSizeTitle,
              fontWeight: item.unreadCount > 0
                  ? ImDesignTokens.fontWeightBold
                  : ImDesignTokens.fontWeightRegular,
              color: colors.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),

        const SizedBox(width: ImDesignTokens.spacing8),

        // 最后活动时间（时间戳为0时不显示，避免显示 1969/12/31）
        if (item.lastActivityTime != null &&
            item.lastActivityTime!.millisecondsSinceEpoch > 0)
          ImTimeLabel(
            utcTime: item.lastActivityTime!,
            format: TimeLabelFormat.conversation,
          ),
      ],
    );
  }

  /// 构建第二行：最新消息/群数量 + Badge
  ///
  /// 显示优先级：
  /// 1. 有最新消息时显示 "[群名]: 消息内容"
  /// 2. 无消息时显示 "N 个群"
  Widget _buildSecondRow(ImColorScheme colors, WidgetRef ref) {
    // 构建显示文本
    String displayText;
    if (item.lastMessage != null && item.lastMessage!.isNotEmpty) {
      // 有最新消息：显示 "[群名]: 消息内容"
      final groupName = item.lastMessageGroupName ?? '';
      // 解析消息发送者昵称
      final resolvedMessage = _resolveGroupMessagePreview(item.lastMessage!, ref);
      displayText = '[$groupName] $resolvedMessage';
    } else {
      // 无消息：显示群数量
      displayText = '${item.groupCount} 个群';
    }

    return Row(
      children: [
        // 最新消息或群数量
        Expanded(
          child: Text(
            displayText,
            style: TextStyle(
              fontSize: ImDesignTokens.fontSizeBody,
              color: colors.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),

        // 未读数角标 - 暂时隐藏，改用头像红点显示
        // if (item.unreadCount > 0)
        //   Padding(
        //     padding: const EdgeInsets.only(left: ImDesignTokens.spacing8),
        //     child: ImBadge(count: item.unreadCount),
        //   ),
      ],
    );
  }

  /// 解析群消息预览中的发送者昵称
  ///
  /// 将 XMPP 昵称（如 `user52`）替换为业务昵称
  /// 格式: "{xmppNickname}: {content}" → "{businessNickname}: {content}"
  String _resolveGroupMessagePreview(String preview, WidgetRef ref) {
    // 解析格式: "{nickname}: {content}"
    final colonIndex = preview.indexOf(': ');
    if (colonIndex <= 0) {
      // 没有昵称前缀，直接返回
      return preview;
    }

    final xmppNickname = preview.substring(0, colonIndex);
    final content = preview.substring(colonIndex + 2);

    // 获取最后消息来源群的 roomBareJid
    final roomBareJid = item.lastMessageGroupRoomBareJid;
    if (roomBareJid == null) {
      return preview;
    }

    // 构造 occupantFullJid：{roomJid}/{xmppNickname}
    final occupantFullJid = '$roomBareJid/$xmppNickname';

    // 使用统一的昵称解析 Provider
    final resolvedNickname = ref.watch(resolveNicknameProvider((
      conversationBareJid: roomBareJid,
      authorId: occupantFullJid,
      isGroupChat: true,
    )));

    return '$resolvedNickname: $content';
  }
}
