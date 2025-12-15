/// Lesson type enumeration
///
/// UI 显示名称和主题颜色 key：
/// - video: 录播课 (courseRecorded)
/// - text: 图文课 (courseArticle)
/// - live: 直播课 (courseLive)
/// - discussion: 讨论课 (courseDiscussion)
/// - assignment: 作业 (courseAssignment)
enum LessonType {
  video(1, '录播课', 'recorded'),
  text(2, '图文课', 'article'),
  live(3, '直播课', 'live'),
  discussion(4, '讨论课', 'discussion'),
  assignment(5, '作业', 'assignment');

  const LessonType(this.value, this.displayName, this.themeColorKey);

  /// API 数值
  final int value;

  /// UI 显示名称
  final String displayName;

  /// 主题颜色 key (对应 AppThemeExtension.courseXxx)
  final String themeColorKey;

  static LessonType fromInt(int value) {
    return LessonType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => LessonType.video,
    );
  }
}
