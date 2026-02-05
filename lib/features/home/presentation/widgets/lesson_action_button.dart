import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/utils/lesson_action_utils.dart';
import '../../../../shared/utils/lesson_time_utils.dart';
import '../../../im_v2/presentation/services/im_navigation_service.dart';

/// 课节操作按钮
///
/// 根据课节类型和用户角色显示不同样式的按钮：
///
/// ## 首页卡片按钮规则
/// - 讨论课（所有角色）: 蓝底白字 "参与讨论"
/// - 直播课（所有角色）: 蓝底白字 "进入直播"（带图标）
/// - 作业课（学员）: 蓝底白字 "交作业"
/// - 作业课（老师/大使）: 不显示按钮
/// - 录播课/图文课（学员）: 蓝底白字 "学习"
/// - 录播课/图文课（老师/大使）: 不显示按钮
///
/// ## 使用方式
/// ```dart
/// // 首页卡片
/// LessonActionButton.forHomeCard(
///   lessonType: lesson.lessonType,
///   onPressed: () => navigateToLesson(lesson),
/// )
///
/// // 课节详情页
/// LessonActionButton.forDetailPage(
///   lessonType: lesson.lessonType,
///   onPressed: () => enterLesson(lesson),
/// )
/// ```
class LessonActionButton extends ConsumerWidget {
  const LessonActionButton._({
    super.key,
    required this.lessonType,
    required this.configGetter,
    this.onPressed,
    this.classBareJid,
    this.className,
    this.onSubmitAssignment,
    this.startTime,
    this.endTime,
  });

  /// 首页卡片使用的按钮
  factory LessonActionButton.forHomeCard({
    Key? key,
    required LessonType lessonType,
    VoidCallback? onPressed,
    String? classBareJid,
    String? className,
    VoidCallback? onSubmitAssignment,
    int? startTime,
    int? endTime,
  }) {
    return LessonActionButton._(
      key: key,
      lessonType: lessonType,
      configGetter: LessonButtonContext.homeCard,
      onPressed: onPressed,
      classBareJid: classBareJid,
      className: className,
      onSubmitAssignment: onSubmitAssignment,
      startTime: startTime,
      endTime: endTime,
    );
  }

  /// 课节详情页使用的按钮
  factory LessonActionButton.forDetailPage({
    Key? key,
    required LessonType lessonType,
    VoidCallback? onPressed,
    String? classBareJid,
    String? className,
    VoidCallback? onSubmitAssignment,
    int? startTime,
    int? endTime,
  }) {
    return LessonActionButton._(
      key: key,
      lessonType: lessonType,
      configGetter: LessonButtonContext.detailPage,
      onPressed: onPressed,
      classBareJid: classBareJid,
      className: className,
      onSubmitAssignment: onSubmitAssignment,
      startTime: startTime,
      endTime: endTime,
    );
  }

  /// 向后兼容的默认构造函数（等同于 forHomeCard）
  const factory LessonActionButton({
    Key? key,
    required LessonType lessonType,
    VoidCallback? onPressed,
    String? classBareJid,
    String? className,
    VoidCallback? onSubmitAssignment,
    int? startTime,
    int? endTime,
  }) = _LessonActionButtonCompat;

  final LessonType lessonType;
  final LessonButtonContext configGetter;
  final VoidCallback? onPressed;

  /// 班级的 IM 群 XMPP bareJid（交作业时跳转群聊使用）
  final String? classBareJid;

  /// 班级名称
  final String? className;

  /// 交作业回调（可选，如果不提供且有 classBareJid 则自动跳转群聊）
  final VoidCallback? onSubmitAssignment;

  /// 开始时间（秒级时间戳，用于直播课/讨论课时间控制）
  final int? startTime;

  /// 结束时间（秒级时间戳，用于直播课/讨论课时间控制）
  final int? endTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(currentUserProvider);

    // 获取按钮配置
    final config = _getConfig(lessonType, user, l10n);

    // 不显示按钮
    if (!config.showButton || config.buttonText == null) {
      return const SizedBox.shrink();
    }

    // 判断时间状态（直播课和讨论课需要时间控制）
    final needsTimeControl = LessonTimeUtils.needsTimeControl(lessonType);
    final timeStatus = (needsTimeControl && startTime != null && endTime != null)
        ? LessonTimeUtils.getTimeStatus(startTime: startTime!, endTime: endTime!)
        : LessonTimeStatus.ongoing; // 没有时间信息则默认可进入
    final canEnter = timeStatus == LessonTimeStatus.ongoing;
    final isEnded = timeStatus == LessonTimeStatus.ended;

    // 处理点击事件
    VoidCallback? effectiveOnPressed;
    if (canEnter) {
      if (lessonType == LessonType.assignment) {
        effectiveOnPressed = () => _handleSubmitAssignment(context, ref);
      } else if (lessonType == LessonType.discussion) {
        effectiveOnPressed = () => _handleJoinDiscussion(context, ref);
      } else {
        effectiveOnPressed = onPressed;
      }
    }

    // 获取按钮文案（已结束时显示特殊文案）
    final buttonText = _getButtonText(config, isEnded, l10n);

    return SizedBox(
      height: 32,
      child: Opacity(
        // 不可进入时透明度为 40%
        opacity: canEnter ? 1.0 : 0.4,
        child: config.isPrimaryButton
            ? _buildPrimaryButton(theme, config, effectiveOnPressed, buttonText)
            : _buildSecondaryButton(theme, config, effectiveOnPressed, buttonText),
      ),
    );
  }

  /// 获取按钮文案
  String _getButtonText(LessonActionConfig config, bool isEnded, AppLocalizations l10n) {
    if (isEnded) {
      if (lessonType == LessonType.live) {
        return l10n.lessonActionLiveEnded;
      } else if (lessonType == LessonType.discussion) {
        return l10n.lessonActionDiscussionEnded;
      }
    }
    return config.buttonText!;
  }

  /// 处理参与讨论操作
  Future<void> _handleJoinDiscussion(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final l10n = AppLocalizations.of(context);
    await ImNavigationService.openGroupChat(
      context: context,
      ref: ref,
      groupBareJid: classBareJid,
      groupName: className ?? l10n.discussionGroup,
    );
  }

  LessonActionConfig _getConfig(
    LessonType lessonType,
    User? user,
    AppLocalizations l10n,
  ) {
    switch (configGetter) {
      case LessonButtonContext.homeCard:
        return LessonActionUtils.getHomeCardConfig(
          lessonType: lessonType,
          user: user,
          l10n: l10n,
        );
      case LessonButtonContext.detailPage:
        return LessonActionUtils.getDetailPageConfig(
          lessonType: lessonType,
          user: user,
          l10n: l10n,
        );
    }
  }

  Widget _buildPrimaryButton(
    AppThemeExtension theme,
    LessonActionConfig config,
    VoidCallback? onPressed,
    String buttonText,
  ) {
    if (config.showIcon) {
      return ElevatedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.play_circle_outline, size: 16),
        label: Text(buttonText),
        style: ElevatedButton.styleFrom(
          backgroundColor: theme.primary,
          foregroundColor: theme.textOnPrimary,
          disabledBackgroundColor: theme.primary,
          disabledForegroundColor: theme.textOnPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
        ),
      );
    }

    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: theme.primary,
        foregroundColor: theme.textOnPrimary,
        disabledBackgroundColor: theme.primary,
        disabledForegroundColor: theme.textOnPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 0,
      ),
      child: Text(buttonText),
    );
  }

  Widget _buildSecondaryButton(
    AppThemeExtension theme,
    LessonActionConfig config,
    VoidCallback? onPressed,
    String buttonText,
  ) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: theme.primary,
        disabledForegroundColor: theme.primary,
        side: BorderSide(color: theme.primary),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      child: Text(buttonText),
    );
  }

  /// 处理交作业操作
  Future<void> _handleSubmitAssignment(
    BuildContext context,
    WidgetRef ref,
  ) async {
    // 优先使用自定义回调
    if (onSubmitAssignment != null) {
      onSubmitAssignment!();
      return;
    }

    // 否则跳转到班级群聊
    final l10n = AppLocalizations.of(context);
    await ImNavigationService.openGroupChat(
      context: context,
      ref: ref,
      groupBareJid: classBareJid,
      groupName: className ?? l10n.classGroupChat,
    );
  }
}

/// 配置获取方式（内部使用）
enum LessonButtonContext {
  homeCard,
  detailPage,
}

/// 向后兼容的构造函数实现
class _LessonActionButtonCompat extends LessonActionButton {
  const _LessonActionButtonCompat({
    super.key,
    required super.lessonType,
    super.onPressed,
    super.classBareJid,
    super.className,
    super.onSubmitAssignment,
    super.startTime,
    super.endTime,
  }) : super._(configGetter: LessonButtonContext.homeCard);
}
