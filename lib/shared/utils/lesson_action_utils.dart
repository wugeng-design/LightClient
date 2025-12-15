import '../../core/core.dart';

/// 课节操作按钮配置
///
/// 根据课程类型和用户角色返回按钮显示配置
class LessonActionConfig {
  const LessonActionConfig({
    required this.showButton,
    this.buttonText,
    this.isPrimaryButton = true,
    this.showIcon = false,
  });

  /// 是否显示按钮
  final bool showButton;

  /// 按钮文案（当 showButton 为 true 时使用）
  final String? buttonText;

  /// 是否使用主按钮样式（蓝底白字），false 则使用次按钮样式（蓝框蓝字）
  final bool isPrimaryButton;

  /// 是否显示图标（直播课显示播放图标）
  final bool showIcon;

  /// 无按钮配置
  static const noButton = LessonActionConfig(showButton: false);
}

/// 课节操作按钮工具类
///
/// ## 按钮文案规则
///
/// ### 讨论课（直播讨论和社群讨论）
/// - 所有角色（老师/大使/学员）：显示 "参与讨论"
///
/// ### 直播课
/// - 所有角色（老师/大使/学员）：显示 "进入直播"（带播放图标）
///
/// ### 作业课
/// - 学员：显示 "交作业"
/// - 老师/大使：不显示按钮
///
/// ### 录播课/图文课
/// - 学员：显示 "学习"
/// - 老师/大使：不显示按钮
class LessonActionUtils {
  LessonActionUtils._();

  /// 获取首页卡片的按钮配置
  ///
  /// [lessonType] 课程类型
  /// [user] 当前用户（用于判断角色）
  /// [l10n] 本地化
  static LessonActionConfig getHomeCardConfig({
    required LessonType lessonType,
    required User? user,
    required AppLocalizations l10n,
  }) {
    final isTeacherOrMonitor =
        (user?.isTeacher ?? false) || (user?.isClassMonitor ?? false);

    switch (lessonType) {
      // 讨论课：所有角色显示 "参与讨论"
      case LessonType.discussion:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionJoinDiscussion,
          isPrimaryButton: true,
        );

      // 直播课：所有角色显示 "进入直播"（带图标）
      case LessonType.live:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionEnterLive,
          isPrimaryButton: true,
          showIcon: true,
        );

      // 作业课：学员显示 "交作业"，老师/大使不显示
      case LessonType.assignment:
        if (isTeacherOrMonitor) {
          return LessonActionConfig.noButton;
        }
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.submitAssignment,
          isPrimaryButton: true,
        );

      // 录播课/图文课：学员显示 "学习"，老师/大使不显示
      case LessonType.video:
      case LessonType.text:
        if (isTeacherOrMonitor) {
          return LessonActionConfig.noButton;
        }
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionLearn,
          isPrimaryButton: true,
        );
    }
  }

  /// 获取课节详情页的按钮配置
  ///
  /// 详情页按钮规则：
  /// - 讨论课：显示 "参与讨论"
  /// - 直播课：显示 "进入直播"
  /// - 作业课（学员）：显示 "交作业"
  /// - 其他情况：不显示按钮
  static LessonActionConfig getDetailPageConfig({
    required LessonType lessonType,
    required User? user,
    required AppLocalizations l10n,
  }) {
    final isTeacherOrMonitor =
        (user?.isTeacher ?? false) || (user?.isClassMonitor ?? false);

    switch (lessonType) {
      // 讨论课：所有角色显示 "参与讨论"
      case LessonType.discussion:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionJoinDiscussion,
          isPrimaryButton: true,
        );

      // 直播课：所有角色显示 "进入直播"
      case LessonType.live:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionEnterLive,
          isPrimaryButton: true,
        );

      // 作业课：仅学员显示 "交作业"
      case LessonType.assignment:
        if (isTeacherOrMonitor) {
          return LessonActionConfig.noButton;
        }
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.submitAssignment,
          isPrimaryButton: true,
        );

      // 录播课/图文课：详情页不显示按钮
      case LessonType.video:
      case LessonType.text:
        return LessonActionConfig.noButton;
    }
  }

  /// 获取课程小节列表的按钮配置
  ///
  /// 小节列表按钮规则（与首页卡片类似，但显示样式可能不同）：
  /// - 讨论课：显示 "参与讨论"
  /// - 直播课：显示 "进入直播"（当前可进入时为按钮，否则为文字）
  /// - 作业课（学员）：显示 "交作业"
  /// - 录播课/图文课（学员）：显示 "去学习"
  /// - 老师/大使看录播课/图文课/作业课：显示灰色 "去学习" 文字或不显示
  static LessonActionConfig getLessonListConfig({
    required LessonType lessonType,
    required User? user,
    required AppLocalizations l10n,
    bool isCurrentlyAvailable = true,
  }) {
    final isTeacherOrMonitor =
        (user?.isTeacher ?? false) || (user?.isClassMonitor ?? false);

    switch (lessonType) {
      // 讨论课：所有角色显示 "参与讨论"
      case LessonType.discussion:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionJoinDiscussion,
          isPrimaryButton: isCurrentlyAvailable,
        );

      // 直播课：所有角色显示 "进入直播"
      case LessonType.live:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionEnterLive,
          isPrimaryButton: isCurrentlyAvailable,
        );

      // 作业课：学员显示 "交作业"，老师/大使显示 "去学习" 文字
      case LessonType.assignment:
        if (isTeacherOrMonitor) {
          return LessonActionConfig(
            showButton: true,
            buttonText: l10n.lessonActionStudy,
            isPrimaryButton: false,
          );
        }
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.submitAssignment,
          isPrimaryButton: isCurrentlyAvailable,
        );

      // 录播课/图文课：学员显示 "去学习"，老师/大使也显示 "去学习" 文字
      case LessonType.video:
      case LessonType.text:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionStudy,
          isPrimaryButton: isCurrentlyAvailable && !isTeacherOrMonitor,
        );
    }
  }
}
