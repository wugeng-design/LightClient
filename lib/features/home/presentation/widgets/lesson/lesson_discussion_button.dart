import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/core.dart';
import '../../../../../shared/di/shared_dependency_injection.dart';
import '../../../../../shared/utils/lesson_time_utils.dart';
import '../../../../im_v2/presentation/services/im_navigation_service.dart';

/// 参与讨论按钮组件
///
/// 根据 startTime/endTime 判断课节状态：
/// - 未到上课时间: 按钮置灰
/// - 上课时间内: 按钮可点击
/// - 已过下课时间: 显示"讨论已结束"
class LessonDiscussionButton extends ConsumerWidget {
  const LessonDiscussionButton({
    super.key,
    required this.detail,
    required this.theme,
    required this.l10n,
  });

  final Lesson detail;
  final AppThemeExtension theme;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canEnter = LessonTimeUtils.canEnter(
      startTime: detail.startTime,
      endTime: detail.endTime,
    );
    final isEnded = LessonTimeUtils.isEnded(detail.endTime);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 提示文字
        Text(
          l10n.lessonHintDiscussionChat,
          style: AppTypography.bodySmall.copyWith(
            color: theme.textSecondary,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 12),
        // 按钮
        SizedBox(
          width: double.infinity,
          height: 50,
          child: Opacity(
            // 根据 Figma 设计：不可进入时透明度为 40%
            opacity: canEnter ? 1.0 : 0.4,
            child: ElevatedButton(
              onPressed: canEnter ? () => _joinDiscussion(context, ref) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: theme.primary,
                disabledForegroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                elevation: 0,
              ),
              child: Text(
                isEnded ? l10n.lessonActionDiscussionEnded : l10n.lessonActionJoinDiscussion,
                style: AppTypography.labelLarge.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 17,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 进入讨论群聊
  Future<void> _joinDiscussion(BuildContext context, WidgetRef ref) async {
    // 上报进入讨论课（不等待结果，避免阻塞用户操作）
    final progressService = ref.read(progressReportServiceProvider);
    unawaited(
      progressService.reportEnter(lessonId: detail.id).catchError((e) {
        debugPrint('讨论课进度上报失败: $e');
        return null;
      }),
    );

    await ImNavigationService.openGroupChat(
      context: context,
      ref: ref,
      groupBareJid: detail.classBareJid,
      groupName: detail.className,
    );
  }
}
