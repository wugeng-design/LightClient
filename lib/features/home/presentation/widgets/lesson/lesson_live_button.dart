import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../core/config/app_constants.dart';
import '../../../../../core/core.dart';
import '../../../../../shared/di/shared_dependency_injection.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';

/// 进入直播按钮组件
///
/// 根据 startTime/endTime 判断课节状态：
/// - 未到上课时间: 按钮置灰
/// - 上课时间内: 按钮可点击
/// - 已过下课时间: 显示"直播已结束"
class LessonLiveButton extends ConsumerWidget {
  const LessonLiveButton({
    super.key,
    required this.detail,
    required this.theme,
    required this.l10n,
  });

  final Lesson detail;
  final AppThemeExtension theme;
  final AppLocalizations l10n;

  /// 判断是否可以进入直播（提前 N 分钟可进入，直到下课）
  ///
  /// 提前进入时间由 [AppLimits.liveEarlyEntryMinutes] 配置
  static bool canEnterLive(Lesson detail) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final earlyEntrySeconds = AppLimits.liveEarlyEntryMinutes * 60;
    final earlyStartTime = detail.startTime - earlyEntrySeconds;
    final endTime = detail.endTime;
    return now >= earlyStartTime && now <= endTime;
  }

  /// 判断是否已过下课时间
  static bool isLiveEnded(Lesson detail) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return now > detail.endTime;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canEnter = canEnterLive(detail);
    final isEnded = isLiveEnded(detail);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 提示文字
        Text(
          l10n.lessonHintLiveZoom,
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
              onPressed: canEnter ? () => _enterLiveRoom(context, ref) : null,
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
                isEnded ? l10n.lessonActionLiveEnded : l10n.lessonActionEnterLive,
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

  /// 进入直播间
  Future<void> _enterLiveRoom(BuildContext context, WidgetRef ref) async {
    if (detail.liveLink == null || detail.liveLink!.isEmpty) {
      AppToast.error(context, l10n.liveLinkUnavailable);
      return;
    }

    // 上报进入直播课（不等待结果，避免阻塞用户操作）
    final progressService = ref.read(progressReportServiceProvider);
    unawaited(
      progressService.reportEnter(lessonId: detail.id).catchError((e) {
        debugPrint('直播课进度上报失败: $e');
        return null;
      }),
    );

    try {
      final uri = Uri.parse(detail.liveLink!);

      if (await canLaunchUrl(uri)) {
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
      } else {
        if (context.mounted) {
          AppToast.error(context, l10n.cannotOpenLiveLink);
        }
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.error(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }
}
