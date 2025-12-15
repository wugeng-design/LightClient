/// 群公告卡片
///
/// 显示群公告内容，管理员可点击编辑
///
/// 群聊功能增强 Phase 3
import 'package:flutter/material.dart';

import '../../../theme/im_design_tokens.dart';

/// 群公告卡片
class GroupAnnouncementCard extends StatelessWidget {
  const GroupAnnouncementCard({
    super.key,
    required this.announcement,
    required this.colors,
    required this.title,
    required this.emptyText,
    this.canEdit = false,
    this.onEditTap,
  });

  /// 公告内容（可为空）
  final String? announcement;

  final ImColorScheme colors;

  /// 标题文本（i18n）
  final String title;

  /// 空公告文本（i18n）
  final String emptyText;

  /// 是否可编辑（管理员权限）
  final bool canEdit;

  /// 编辑回调
  final VoidCallback? onEditTap;

  @override
  Widget build(BuildContext context) {
    final hasAnnouncement = announcement != null && announcement!.isNotEmpty;

    return InkWell(
      onTap: canEdit ? onEditTap : null,
      child: Container(
        color: colors.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题行
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Icon(
                    Icons.campaign_outlined,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  // 编辑按钮（仅管理员可见）
                  if (canEdit)
                    Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: colors.textTertiary,
                    ),
                ],
              ),
            ),
            // 公告内容
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                hasAnnouncement ? announcement! : emptyText,
                style: TextStyle(
                  fontSize: 15,
                  color: hasAnnouncement ? colors.textPrimary : colors.textTertiary,
                  fontStyle: hasAnnouncement ? FontStyle.normal : FontStyle.italic,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
