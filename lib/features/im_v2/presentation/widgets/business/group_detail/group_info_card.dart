/// 群信息卡片
///
/// 显示群头像、名称和成员数量
import 'package:flutter/material.dart';

import '../../../theme/im_design_tokens.dart';
import '../../base/cached_group_avatar.dart';
import '../../base/im_avatar.dart';

/// 群信息卡片
class GroupInfoCard extends StatelessWidget {
  const GroupInfoCard({
    super.key,
    required this.groupBareJid,
    required this.groupName,
    this.groupAvatarUrl,
    @Deprecated('不再使用，群头像从缓存获取') this.members = const [],
    required this.colors,
    required this.memberCountText,
    this.onTap,
  });

  final String groupBareJid;
  final String groupName;

  /// 群专属头像 URL（优先显示，没有则用九宫格兜底）
  final String? groupAvatarUrl;

  /// @deprecated 不再使用，群头像从缓存获取
  final List<dynamic> members;
  final ImColorScheme colors;
  final String memberCountText;

  /// 点击回调（用于调试）
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        color: colors.surface,
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // 群头像：优先使用群专属头像，没有则用九宫格兜底
            _buildGroupAvatar(),
            const SizedBox(width: 16),
            // 群信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    groupName,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    memberCountText,
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建群头像
  ///
  /// 优先使用群专属头像，没有则用九宫格兜底
  Widget _buildGroupAvatar() {
    if (groupAvatarUrl != null && groupAvatarUrl!.isNotEmpty) {
      return ImAvatar.large(
        bareJid: groupBareJid,
        name: groupName,
        avatarUrl: groupAvatarUrl,
      );
    }
    return CachedGroupAvatar.large(roomBareJid: groupBareJid);
  }
}
