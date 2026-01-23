import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/conversation_list_item.dart';
import '../../providers/user/im_user_info_provider.dart' show resolveNicknameProvider;
import '../../theme/im_design_tokens.dart';
import '../base/im_badge.dart';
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
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 72, // 固定高度（微信风格）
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

  /// 构建文本头像
  ///
  /// 圆角矩形，显示社区名称前1-2个字符
  Widget _buildTextAvatar(ImColorScheme colors) {
    const size = ImDesignTokens.avatarSizeMedium;
    final backgroundColor = _getAvatarColor();
    final text = item.avatarText;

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
  Color _getAvatarColor() {
    // 预定义颜色列表（柔和的颜色）
    const colors = [
      Color(0xFF5B8FF9), // 蓝色
      Color(0xFF5AD8A6), // 青色
      Color(0xFF5D7092), // 灰蓝
      Color(0xFFF6BD16), // 黄色
      Color(0xFFE86452), // 红色
      Color(0xFF6DC8EC), // 浅蓝
      Color(0xFF945FB9), // 紫色
      Color(0xFFFF9845), // 橙色
      Color(0xFF1E9493), // 深青
      Color(0xFF6F5EF9), // 深紫
    ];

    // 根据社区名称哈希选择颜色
    final hash = item.name.hashCode.abs();
    return colors[hash % colors.length];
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

        // 未读数角标
        if (item.unreadCount > 0)
          Padding(
            padding: const EdgeInsets.only(left: ImDesignTokens.spacing8),
            child: ImBadge(count: item.unreadCount),
          ),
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
