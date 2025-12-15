import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../im_v2/presentation/services/im_navigation_service.dart';

/// 课节操作按钮
///
/// 根据课节类型显示不同样式的按钮：
/// - 直播课: 蓝底白字 "进入直播"
/// - 作业: 蓝底白字 "交作业"
/// - 其他类型: 蓝框蓝字 "去学习"
class LessonActionButton extends ConsumerWidget {
  const LessonActionButton({
    super.key,
    required this.lessonType,
    this.onPressed,
    this.classBareJid,
    this.className,
    this.onSubmitAssignment,
  });

  final LessonType lessonType;
  final VoidCallback? onPressed;
  /// 班级的 IM 群 XMPP bareJid（交作业时跳转群聊使用）
  final String? classBareJid;
  /// 班级名称
  final String? className;

  /// 交作业回调（可选，如果不提供且有 classBareJid 则自动跳转群聊）
  final VoidCallback? onSubmitAssignment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final isLive = lessonType == LessonType.live;
    final isAssignment = lessonType == LessonType.assignment;

    // 作业类型显示"交作业"按钮
    if (isAssignment) {
      return SizedBox(
        height: 32,
        child: ElevatedButton(
          onPressed: () => _handleSubmitAssignment(context, ref),
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.primary,
            foregroundColor: theme.textOnPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 0,
          ),
          child: Text(l10n.submitAssignment),
        ),
      );
    }

    return SizedBox(
      height: 32,
      child: isLive
          ? ElevatedButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.play_circle_outline, size: 16),
              label: Text(l10n.lessonActionEnterLive),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: theme.textOnPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.primary,
                side: BorderSide(color: theme.primary),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(l10n.lessonActionStudy),
            ),
    );
  }

  /// 处理交作业操作
  Future<void> _handleSubmitAssignment(BuildContext context, WidgetRef ref) async {
    // 优先使用自定义回调
    if (onSubmitAssignment != null) {
      onSubmitAssignment!();
      return;
    }

    // 否则跳转到班级群聊
    await ImNavigationService.openGroupChat(
      context: context,
      ref: ref,
      groupBareJid: classBareJid,
      groupName: className ?? '班级群聊',
    );
  }
}
