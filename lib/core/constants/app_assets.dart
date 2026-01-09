/// App asset constants
///
/// Contains paths to all image and icon assets used in the app.
/// Generated from Figma design (node 287:2520).
class AppAssets {
  AppAssets._();

  // ============================================================================
  // User Avatars (10 3D avatar images)
  // ============================================================================
  // TODO: 现在都是从url上获取，并没有使用本地的这几个图片，检查一下，是否可以清理掉了
  static const String avatarsPath = 'assets/images/avatars';

  static const String avatar01 = '$avatarsPath/avatar_01.png';
  static const String avatar02 = '$avatarsPath/avatar_02.png';
  static const String avatar03 = '$avatarsPath/avatar_03.png';
  static const String avatar04 = '$avatarsPath/avatar_04.png';
  static const String avatar05 = '$avatarsPath/avatar_05.png';
  static const String avatar06 = '$avatarsPath/avatar_06.png';
  static const String avatar07 = '$avatarsPath/avatar_07.png';
  static const String avatar08 = '$avatarsPath/avatar_08.png';
  static const String avatar09 = '$avatarsPath/avatar_09.png';
  static const String avatar10 = '$avatarsPath/avatar_10.png';

  /// List of all avatar paths for random selection
  static const List<String> avatars = [
    avatar01,
    avatar02,
    avatar03,
    avatar04,
    avatar05,
    avatar06,
    avatar07,
    avatar08,
    avatar09,
    avatar10,
  ];

  /// Get avatar by index (1-10), returns avatar_01 if out of range
  static String getAvatarByIndex(int index) {
    if (index < 1 || index > 10) return avatar01;
    return avatars[index - 1];
  }

  // ============================================================================
  // Workspace Icons (6 blue icons for workspace functions)
  // ============================================================================

  static const String workspacePath = 'assets/images/workspace';

  /// Create homework icon (clipboard with pen)
  static const String icCreateHomework = '$workspacePath/ic_create_homework.png';

  /// Schedule icon (calendar)
  static const String icSchedule = '$workspacePath/ic_schedule.png';

  /// Course list icon (server/database)
  static const String icCourseList = '$workspacePath/ic_course_list.png';

  /// Task list icon (checklist with checkmark)
  static const String icTaskList = '$workspacePath/ic_task_list.png';

  /// Course materials icon (book/notebook)
  static const String icCourseMaterials = '$workspacePath/ic_course_materials.png';

  /// Statistics icon (chart)
  static const String icStatistics = '$workspacePath/ic_statistics.png';

  // ============================================================================
  // Splash & App Icons
  // ============================================================================

  static const String splashPath = 'assets/images/splash';
  static const String iconsPath = 'assets/images/icons';

  static const String splashBackground = '$splashPath/splash_background.png';
  static const String appLogo = '$splashPath/app_logo.png';
  static const String appIconLight = '$iconsPath/app_icon_light.png';
  static const String appIconDark = '$iconsPath/app_icon_dark.png';
}
