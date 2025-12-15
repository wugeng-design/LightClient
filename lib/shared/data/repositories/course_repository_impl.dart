import '../../domain/entities/course.dart';
import '../../domain/repositories/course_repository.dart';
import '../datasources/course_remote_datasource.dart';

class CourseRepositoryImpl implements CourseRepository {
  CourseRepositoryImpl(this._remoteDatasource);

  final CourseRemoteDatasource _remoteDatasource;

  @override
  Future<List<Course>> getCourses({
    int? status,
  }) async {
    final dtos = await _remoteDatasource.getCourses(
      status: status,
    );
    return dtos.map((e) => e.toEntity()).toList();
  }

  @override
  Future<Course> getCourseDetail({
    required int courseId,
  }) async {
    final dto = await _remoteDatasource.getCourseDetail(courseId: courseId);
    return dto.toEntity();
  }
}
