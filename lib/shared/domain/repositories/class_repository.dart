import '../entities/class_info.dart';
import '../entities/class_members.dart';
import '../entities/course.dart';
import '../enums/enums.dart';

/// Class repository interface
abstract class ClassRepository {
  /// Get class list
  ///
  /// [status] 状态筛选
  ///
  /// **缓存策略**：
  /// - 15 天有效期（班级信息变化不频繁）
  /// - 两级缓存：内存（快）+ SharedPreferences（持久化）
  /// - 缓存过期时自动后台刷新，但不清理旧数据（保证本地有数可用）
  Future<List<ClassInfo>> getClasses({
    ClassStatus? status,
  });

  /// Force refresh class list (用于下拉刷新)
  ///
  /// 清空内存缓存，重新从 API 拉取并更新持久化缓存
  Future<List<ClassInfo>> forceRefresh({
    ClassStatus? status,
  });

  /// Check if class cache contains specific classId
  ///
  /// 用于发现新会话时检查是否需要触发全量刷新
  Future<bool> hasClassId(int classId);

  /// Get class members
  Future<ClassMembers> getClassMembers({
    required int classId,
  });

  /// Get class courses
  Future<List<Course>> getClassCourses({
    required int classId,
    CourseStatus? status,
  });

  /// Clear all cache (memory + persistent)
  ///
  /// 用于用户登出时清理缓存，防止用户数据泄漏
  Future<void> clearCache();
}
