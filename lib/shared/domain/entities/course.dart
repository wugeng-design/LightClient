import 'package:equatable/equatable.dart';

import '../enums/enums.dart';
import 'chapter.dart';

/// 统一的 Course 实体
///
/// 列表和详情共用同一个类，字段按需填充：
/// - 列表 API：返回基础字段（id, name, classId, className, classBareJid, status）
/// - 详情 API：返回全部字段（含 description, startDate, endDate, chapters）
/// - UI 层根据字段是否有值决定显示
class Course extends Equatable {
  const Course({
    required this.id,
    required this.name,
    required this.classId,
    this.className,
    this.classBareJid,
    this.description,
    this.startDate,
    this.endDate,
    required this.status,
    this.chapters,
  });

  final int id;
  final String name;
  final int classId;
  final String? className;
  final String? classBareJid; // 班级的 IM 群 XMPP bareJid
  final String? description;
  final int? startDate; // Unix timestamp in seconds
  final int? endDate; // Unix timestamp in seconds
  final CourseStatus status;
  final List<Chapter>? chapters;

  /// 获取班级名称（fallback 空字符串）
  String get displayClassName => className ?? '';

  /// 获取描述（fallback 空字符串）
  String get displayDescription => description ?? '';

  /// 是否有章节数据（详情数据）
  bool get hasChapters => chapters != null && chapters!.isNotEmpty;

  @override
  List<Object?> get props => [
    id,
    name,
    classId,
    className,
    classBareJid,
    description,
    startDate,
    endDate,
    status,
    chapters,
  ];
}
