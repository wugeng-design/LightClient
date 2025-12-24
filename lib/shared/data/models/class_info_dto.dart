import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/class_info.dart';
import '../../domain/entities/class_members.dart';
import '../../domain/enums/enums.dart';
import 'member_info_dto.dart';

part 'class_info_dto.g.dart';

@JsonSerializable()
class ClassInfoDto {
  const ClassInfoDto({
    required this.id, // id 是必需字段
    this.classBareJid,
    this.name,
    this.startTime,
    this.endTime,
    this.status,
  });

  final int id; // id 是必需字段
  final String? classBareJid; // 班级的 IM 群 XMPP bareJid
  final String? name;
  final int? startTime;
  final int? endTime;
  final int? status;

  factory ClassInfoDto.fromJson(Map<String, dynamic> json) =>
      _$ClassInfoDtoFromJson(json);

  factory ClassInfoDto.fromEntity(ClassInfo entity) {
    return ClassInfoDto(
      id: entity.id,
      classBareJid: entity.classBareJid,
      name: entity.name,
      startTime: entity.startTime,
      endTime: entity.endTime,
      status: entity.status.value,
    );
  }

  Map<String, dynamic> toJson() => _$ClassInfoDtoToJson(this);

  ClassInfo toEntity() {
    // TODO: 后端应下发 classBareJid，待后端实现后移除此检查
    assert(() {
      if (classBareJid == null || classBareJid!.isEmpty) {
        // ignore: avoid_print
        print('[ClassInfoDto] ⚠️ classBareJid is null/empty for class id=$id');
      }
      return true;
    }());
    return ClassInfo(
      id: id,
      classBareJid: classBareJid,
      name: name ?? '',
      startTime: startTime ?? 0,
      endTime: endTime ?? 0,
      status: ClassStatus.fromInt(status ?? 0),
    );
  }
}

@JsonSerializable()
class ClassMembersDto {
  const ClassMembersDto({
    this.seniorTeacher,
    this.teacher,
    this.student,
    this.classMonitor,
  });

  final List<MemberInfoDto>? seniorTeacher;
  final List<MemberInfoDto>? teacher;
  final List<MemberInfoDto>? student;
  final List<MemberInfoDto>? classMonitor;

  factory ClassMembersDto.fromJson(Map<String, dynamic> json) =>
      _$ClassMembersDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ClassMembersDtoToJson(this);

  ClassMembers toEntity() => ClassMembers(
        seniorTeachers: seniorTeacher?.map((e) => e.toEntity()).toList() ?? [],
        teachers: teacher?.map((e) => e.toEntity()).toList() ?? [],
        students: student?.map((e) => e.toEntity()).toList() ?? [],
        classMonitors: classMonitor?.map((e) => e.toEntity()).toList() ?? [],
      );
}
