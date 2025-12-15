import 'package:equatable/equatable.dart';

import 'lesson.dart';

/// Chapter entity
class Chapter extends Equatable {
  const Chapter({
    required this.id,
    required this.name,
    required this.order,
    required this.lessonCount,
    required this.lessons,
  });

  final int id;
  final String name;
  final int order;
  final int lessonCount;
  final List<Lesson> lessons;

  @override
  List<Object?> get props => [id, name, order, lessonCount, lessons];
}
