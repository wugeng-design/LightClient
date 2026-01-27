/// 群信息卡片
///
/// 显示群头像、名称和成员数量
import 'package:flutter/material.dart';

import '../../../theme/im_design_tokens.dart';
import '../../base/im_avatar.dart';

/// 群信息卡片
class GroupInfoCard extends StatelessWidget {
  const GroupInfoCard({
    super.key,
    required this.groupBareJid,
    required this.groupName,
    this.groupAvatarUrl,
    required this.colors,
    this.memberCountText,
    this.onTap,
  });

  final String groupBareJid;
  final String groupName;

  /// 群专属头像 URL（优先显示，没有则用群名头像）
  final String? groupAvatarUrl;
  final ImColorScheme colors;

  /// 成员数量文本（null 或空则不显示）
  final String? memberCountText;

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
            // 群头像：优先使用自定义头像，其次九宫格，最后群名占位符
            ImAvatar.large(
              bareJid: groupBareJid,
              name: groupName,
              avatarUrl: groupAvatarUrl,
              isGroupNameAvatar: true,
              useGroupGridAvatar: groupAvatarUrl == null || groupAvatarUrl!.isEmpty,
            ),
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
                  // 成员数（可选，学员不显示）
                  if (memberCountText != null && memberCountText!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      memberCountText!,
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
