import 'package:equatable/equatable.dart';

import '../enums/enums.dart';

/// Class entity (named ClassInfo to avoid conflict with Dart keyword)
class ClassInfo extends Equatable {
  const ClassInfo({
    required this.id,
    this.classBareJid,
    required this.name,
    required this.startTime,
    required this.endTime,
    required this.status,
  });

  final int id;
  final String? classBareJid; // 班级的 IM 群 XMPP bareJid
  final String name;
  final int startTime; // Unix timestamp in seconds
  final int endTime; // Unix timestamp in seconds
  final ClassStatus status;

  @override
  List<Object?> get props => [id, classBareJid, name, startTime, endTime, status];
}
