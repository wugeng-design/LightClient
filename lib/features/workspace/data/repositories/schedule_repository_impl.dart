import '../../domain/entities/teaching_schedule.dart';
import '../../domain/repositories/schedule_repository.dart';

/// 课程表 Repository 实现
///
/// 当前使用 Mock 数据，待后端 API 开发完成后替换
class ScheduleRepositoryImpl implements ScheduleRepository {
  @override
  Future<List<TeachingClass>> getMyTeachingSchedule() async {
    // TODO: 替换为真实 API 调用
    // GET /api/v2/lessons/my-teaching
    await Future.delayed(const Duration(milliseconds: 500));
    return _MockScheduleData.getMyTeachingClasses();
  }

  @override
  Future<TeachingStaffList> getTeachingStaffList() async {
    // TODO: 替换为真实 API 调用
    // GET /api/v2/users/teaching-staff
    await Future.delayed(const Duration(milliseconds: 500));
    return _MockScheduleData.getTeachingStaffList();
  }

  @override
  Future<List<TeachingClass>> getUserTeachingSchedule(int userId) async {
    // TODO: 替换为真实 API 调用
    // GET /api/v2/users/{userId}/teaching-lessons
    await Future.delayed(const Duration(milliseconds: 500));
    return _MockScheduleData.getUserTeachingClasses(userId);
  }
}

/// Mock 数据
class _MockScheduleData {
  static List<TeachingClass> getMyTeachingClasses() {
    final now = DateTime.now();
    return [
      TeachingClass(
        classId: 1,
        className: '2024届高三一班',
        lessons: [
          TeachingLesson(
            id: 101,
            name: '第一课：Flutter 基础入门',
            startTime: now.subtract(const Duration(days: 2)).millisecondsSinceEpoch ~/ 1000,
            endTime: now.subtract(const Duration(days: 2)).add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
            lessonType: 1,
            status: 3,
          ),
          TeachingLesson(
            id: 102,
            name: '第二课：Dart 语言精讲',
            startTime: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000,
            endTime: now.subtract(const Duration(days: 1)).add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
            lessonType: 1,
            status: 3,
          ),
          TeachingLesson(
            id: 103,
            name: '第三课：Widget 组件系统',
            startTime: now.add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000,
            endTime: now.add(const Duration(days: 1)).add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
            lessonType: 3,
            status: 1,
          ),
        ],
      ),
      TeachingClass(
        classId: 2,
        className: '2024届高三二班',
        lessons: [
          TeachingLesson(
            id: 201,
            name: '状态管理专题',
            startTime: now.add(const Duration(days: 3)).millisecondsSinceEpoch ~/ 1000,
            endTime: now.add(const Duration(days: 3)).add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
            lessonType: 3,
            status: 1,
          ),
          TeachingLesson(
            id: 202,
            name: '网络请求与数据处理',
            startTime: now.add(const Duration(days: 5)).millisecondsSinceEpoch ~/ 1000,
            endTime: now.add(const Duration(days: 5)).add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
            lessonType: 1,
            status: 1,
          ),
        ],
      ),
    ];
  }

  static TeachingStaffList getTeachingStaffList() {
    return const TeachingStaffList(
      admins: [
        TeachingStaff(id: 1, nickname: '张校长', role: 'admin'),
      ],
      seniorTeachers: [
        TeachingStaff(id: 10, nickname: '李大使', role: 'senior_teacher'),
        TeachingStaff(id: 11, nickname: '王大使', role: 'senior_teacher'),
        TeachingStaff(id: 12, nickname: '陈大使', role: 'senior_teacher'),
      ],
      teachers: [
        TeachingStaff(id: 20, nickname: '赵老师', role: 'teacher'),
        TeachingStaff(id: 21, nickname: '钱老师', role: 'teacher'),
        TeachingStaff(id: 22, nickname: '孙老师', role: 'teacher'),
        TeachingStaff(id: 23, nickname: '周老师', role: 'teacher'),
        TeachingStaff(id: 24, nickname: '吴老师', role: 'teacher'),
      ],
    );
  }

  static List<TeachingClass> getUserTeachingClasses(int userId) {
    final now = DateTime.now();
    // 模拟不同用户的数据
    switch (userId) {
      case 1: // 张校长 - 2个班级
        return [
          TeachingClass(
            classId: 1,
            className: '2024届高三一班',
            lessons: [
              TeachingLesson(
                id: 1001,
                name: '开学典礼致辞',
                startTime: now.subtract(const Duration(days: 30)).millisecondsSinceEpoch ~/ 1000,
                endTime: now.subtract(const Duration(days: 30)).add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
                lessonType: 3,
                status: 3,
              ),
            ],
          ),
          TeachingClass(
            classId: 2,
            className: '2024届高三二班',
            lessons: [
              TeachingLesson(
                id: 1002,
                name: '期中总结会议',
                startTime: now.subtract(const Duration(days: 15)).millisecondsSinceEpoch ~/ 1000,
                endTime: now.subtract(const Duration(days: 15)).add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
                lessonType: 3,
                status: 3,
              ),
            ],
          ),
        ];
      case 10: // 李大使 - 1个班级多课节
        return [
          TeachingClass(
            classId: 1,
            className: '2024届高三一班',
            lessons: [
              TeachingLesson(
                id: 1010,
                name: '职业规划指导',
                startTime: now.subtract(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000,
                endTime: now.subtract(const Duration(days: 7)).add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
                lessonType: 3,
                status: 3,
              ),
              TeachingLesson(
                id: 1011,
                name: '学习方法分享',
                startTime: now.add(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000,
                endTime: now.add(const Duration(days: 7)).add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
                lessonType: 3,
                status: 1,
              ),
            ],
          ),
        ];
      case 20: // 赵老师 - 无授课
        return [];
      default:
        // 默认返回1个班级1个课节
        return [
          TeachingClass(
            classId: 1,
            className: '2024届高三一班',
            lessons: [
              TeachingLesson(
                id: 9000 + userId,
                name: '示例课程',
                startTime: now.millisecondsSinceEpoch ~/ 1000,
                endTime: now.add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
                lessonType: 1,
                status: 2,
              ),
            ],
          ),
        ];
    }
  }
}
