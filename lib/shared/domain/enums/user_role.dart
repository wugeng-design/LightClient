/// User role enumeration
enum UserRole {
  student('student'),
  classMonitor('class_monitor'),
  teacher('teacher'),
  seniorTeacher('senior_teacher'),
  admin('admin'),
  superAdmin('super_admin');

  const UserRole(this.value);
  final String value;

  static UserRole fromString(String value) {
    return UserRole.values.firstWhere(
      (e) => e.value == value,
      orElse: () => UserRole.student,
    );
  }
}
