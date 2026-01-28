/// 群操作区域
///
/// 显示退出群聊或解散群聊等操作按钮
///
/// 群聊功能增强 Phase 2
import 'package:flutter/material.dart';

import '../../../theme/im_design_tokens.dart';

/// 群操作区域
class GroupActionSection extends StatelessWidget {
  const GroupActionSection({
    super.key,
    required this.colors,
    required this.leaveGroupText,
    required this.onLeaveGroup,
    this.isOwner = false,
    this.disbandGroupText,
    this.onDisbandGroup,
  });

  final ImColorScheme colors;

  /// 退出群聊文本（i18n）
  final String leaveGroupText;

  /// 退出群聊回调
  final VoidCallback onLeaveGroup;

  /// 是否为群主
  final bool isOwner;

  /// 解散群聊文本（i18n）
  final String? disbandGroupText;

  /// 解散群聊回调
  final VoidCallback? onDisbandGroup;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        children: [
          // 群主：显示解散群聊
          if (isOwner && disbandGroupText != null && onDisbandGroup != null)
            _buildActionButton(
              text: disbandGroupText!,
              color: colors.error,
              onTap: onDisbandGroup!,
            )
          // 非群主：显示退出群聊
          else
            _buildActionButton(
              text: leaveGroupText,
              color: colors.error,
              onTap: onLeaveGroup,
            ),
        ],
      ),
    );
  }

  /// 构建操作按钮（红色边框按钮）
  Widget _buildActionButton({
    required String text,
    required Color color,
    required VoidCallback onTap,
  }) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.4)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        padding: const EdgeInsets.symmetric(vertical: 12),
        minimumSize: const Size(double.infinity, 48),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
