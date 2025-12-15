import '../../domain/entities/class_info.dart';
import '../../domain/entities/class_members.dart';
import '../../domain/entities/course.dart';
import '../../domain/enums/enums.dart';
import '../../domain/repositories/class_repository.dart';
import '../datasources/class_remote_datasource.dart';

class ClassRepositoryImpl implements ClassRepository {
  ClassRepositoryImpl(this._remoteDatasource);

  final ClassRemoteDatasource _remoteDatasource;

  @override
  Future<List<ClassInfo>> getClasses({
    ClassStatus? status,
  }) async {
    final dtos = await _remoteDatasource.getClasses(
      status: status?.value,
    );
    return dtos.map((e) => e.toEntity()).toList();
  }

  @override
  Future<ClassMembers> getClassMembers({
    required int classId,
  }) async {
    final dto = await _remoteDatasource.getClassMembers(classId: classId);
    return dto.toEntity();
  }

  @override
  Future<List<Course>> getClassCourses({
    required int classId,
    CourseStatus? status,
  }) async {
    final dtos = await _remoteDatasource.getClassCourses(
      classId: classId,
      status: status?.value,
    );
    return dtos.map((e) => e.toEntity()).toList();
  }
}
