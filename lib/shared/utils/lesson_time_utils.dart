import '../../core/config/app_constants.dart';
import '../domain/entities/lesson.dart';
import '../domain/enums/lesson_type.dart';

/// 课节时间状态
enum LessonTimeStatus {
  /// 未开始（还未到提前进入时间）
  notStarted,

  /// 进行中（可以进入）
  ongoing,

  /// 已结束
  ended,
}

/// 课节时间工具类
///
/// 统一处理直播课和讨论课的时间判断逻辑：
/// - 提前 30 分钟可进入（由 [AppLimits.liveEarlyEntryMinutes] 配置）
/// - 超过结束时间不可进入
///
/// 适用场景：
/// - 首页 LessonCard 按钮状态
/// - 小节详情页底部按钮状态
/// - 课程列表按钮状态
class LessonTimeUtils {
  LessonTimeUtils._();

  /// 判断课节时间状态
  ///
  /// [startTime] 开始时间（秒级时间戳）
  /// [endTime] 结束时间（秒级时间戳）
  static LessonTimeStatus getTimeStatus({
    required int startTime,
    required int endTime,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final earlyEntrySeconds = AppLimits.liveEarlyEntryMinutes * 60;
    final earlyStartTime = startTime - earlyEntrySeconds;

    if (now < earlyStartTime) {
      return LessonTimeStatus.notStarted;
    } else if (now > endTime) {
      return LessonTimeStatus.ended;
    } else {
      return LessonTimeStatus.ongoing;
    }
  }

  /// 判断是否可以进入（提前 N 分钟可进入，直到结束）
  ///
  /// [startTime] 开始时间（秒级时间戳）
  /// [endTime] 结束时间（秒级时间戳）
  static bool canEnter({
    required int startTime,
    required int endTime,
  }) {
    return getTimeStatus(startTime: startTime, endTime: endTime) ==
        LessonTimeStatus.ongoing;
  }

  /// 判断是否已结束
  ///
  /// [endTime] 结束时间（秒级时间戳）
  static bool isEnded(int endTime) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return now > endTime;
  }

  /// 判断课节类型是否需要时间控制
  ///
  /// 只有直播课和讨论课需要时间控制按钮状态
  static bool needsTimeControl(LessonType lessonType) {
    return lessonType == LessonType.live ||
        lessonType == LessonType.discussion;
  }

  /// 从 Lesson 实体判断时间状态
  static LessonTimeStatus getStatusFromLesson(Lesson lesson) {
    return getTimeStatus(
      startTime: lesson.startTime,
      endTime: lesson.endTime,
    );
  }

  /// 从 Lesson 实体判断是否可进入
  static bool canEnterLesson(Lesson lesson) {
    // 只有需要时间控制的课节类型才判断
    if (!needsTimeControl(lesson.lessonType)) {
      return true;
    }
    return canEnter(
      startTime: lesson.startTime,
      endTime: lesson.endTime,
    );
  }
}
