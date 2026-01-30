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
/// ## 首页卡片按钮规则
///
/// ### 教师/管理员
/// - 所有课程类型：不显示按钮
///
/// ### 学员
/// - 讨论课：显示 "参与讨论"
/// - 直播课：显示 "进入直播"（带播放图标）
/// - 作业课：显示 "交作业"
/// - 录播课/图文课：显示 "学习"
class LessonActionUtils {
  LessonActionUtils._();

  /// 获取首页卡片的按钮配置
  ///
  /// [lessonType] 课程类型
  /// [user] 当前用户（用于判断角色）
  /// [l10n] 本地化
  ///
  /// 按钮显示规则：
  /// - 教师/管理员：不显示按钮
  /// - 学员：
  ///   - 讨论课：显示 "参与讨论"
  ///   - 直播课：显示 "进入直播"（带图标）
  ///   - 作业课：显示 "交作业"
  ///   - 录播课/图文课：显示 "学习"
  static LessonActionConfig getHomeCardConfig({
    required LessonType lessonType,
    required User? user,
    required AppLocalizations l10n,
  }) {
    // 教师、大使或管理员不显示按钮
    final isTeacherOrAdmin =
        (user?.isTeacher ?? false) || (user?.isAdmin ?? false) || (user?.isSeniorTeacher ?? false);
    if (isTeacherOrAdmin) {
      return LessonActionConfig.noButton;
    }

    switch (lessonType) {
      // 讨论课：显示 "参与讨论"
      case LessonType.discussion:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionJoinDiscussion,
          isPrimaryButton: true,
        );

      // 直播课：显示 "进入直播"（带图标）
      case LessonType.live:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionEnterLive,
          isPrimaryButton: true,
          showIcon: true,
        );

      // 作业课：显示 "交作业"
      case LessonType.assignment:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.submitAssignment,
          isPrimaryButton: true,
        );

      // 录播课/图文课：显示 "学习"
      case LessonType.video:
      case LessonType.text:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionLearn,
          isPrimaryButton: true,
        );
    }
  }

  /// 获取课节详情页的按钮配置
  ///
  /// 详情页按钮规则（仅学员显示）：
  /// - 教师/大使/管理员：不显示按钮
  /// - 讨论课：显示 "参与讨论"
  /// - 直播课：显示 "进入直播"
  /// - 作业课：显示 "交作业"
  /// - 录播课/图文课：不显示按钮
  static LessonActionConfig getDetailPageConfig({
    required LessonType lessonType,
    required User? user,
    required AppLocalizations l10n,
  }) {
    final isTeacherOrAdmin =
        (user?.isTeacher ?? false) || (user?.isAdmin ?? false) || (user?.isSeniorTeacher ?? false);

    // 教师、大使或管理员不显示按钮
    if (isTeacherOrAdmin) {
      return LessonActionConfig.noButton;
    }

    switch (lessonType) {
      // 讨论课：学员显示 "参与讨论"
      case LessonType.discussion:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionJoinDiscussion,
          isPrimaryButton: true,
        );

      // 直播课：学员显示 "进入直播"
      case LessonType.live:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionEnterLive,
          isPrimaryButton: true,
        );

      // 作业课：学员显示 "交作业"
      case LessonType.assignment:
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
  /// 小节列表按钮规则（仅学员显示）：
  /// - 教师/大使/管理员：不显示按钮
  /// - 讨论课：显示 "参与讨论"
  /// - 直播课：显示 "进入直播"
  /// - 作业课：显示 "交作业"
  /// - 录播课/图文课：显示 "去学习"
  static LessonActionConfig getLessonListConfig({
    required LessonType lessonType,
    required User? user,
    required AppLocalizations l10n,
    bool isCurrentlyAvailable = true,
  }) {
    final isTeacherOrAdmin =
        (user?.isTeacher ?? false) || (user?.isAdmin ?? false) || (user?.isSeniorTeacher ?? false);

    // 教师、大使或管理员不显示操作按钮
    if (isTeacherOrAdmin) {
      return LessonActionConfig.noButton;
    }

    switch (lessonType) {
      // 讨论课：学员显示 "参与讨论"
      case LessonType.discussion:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionJoinDiscussion,
          isPrimaryButton: isCurrentlyAvailable,
        );

      // 直播课：学员显示 "进入直播"
      case LessonType.live:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionEnterLive,
          isPrimaryButton: isCurrentlyAvailable,
        );

      // 作业课：学员显示 "交作业"
      case LessonType.assignment:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.submitAssignment,
          isPrimaryButton: isCurrentlyAvailable,
        );

      // 录播课/图文课：学员显示 "去学习"
      case LessonType.video:
      case LessonType.text:
        return LessonActionConfig(
          showButton: true,
          buttonText: l10n.lessonActionStudy,
          isPrimaryButton: isCurrentlyAvailable,
        );
    }
  }
}
