import 'package:equatable/equatable.dart';

import 'member_info.dart';

/// Class members grouped by role
class ClassMembers extends Equatable {
  const ClassMembers({
    required this.seniorTeachers,
    required this.teachers,
    required this.students,
    required this.classMonitors,
  });

  final List<MemberInfo> seniorTeachers;
  final List<MemberInfo> teachers;
  final List<MemberInfo> students;
  final List<MemberInfo> classMonitors;

  @override
  List<Object?> get props => [
        seniorTeachers,
        teachers,
        students,
        classMonitors,
      ];
}
