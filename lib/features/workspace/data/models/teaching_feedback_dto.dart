import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/feedback_item.dart';
import '../../domain/repositories/teaching_feedback_repository.dart';

part 'teaching_feedback_dto.g.dart';

/// 教学反馈 DTO
@JsonSerializable()
class TeachingFeedbackDto {
  const TeachingFeedbackDto({
    required this.id,
    required this.content,
    required this.typeId,
    required this.typeName,
    required this.submitterName,
    required this.submitterEmail,
    required this.createdAt,
  });

  final int id;
  final String content;
  final int typeId;
  final String typeName;
  final String submitterName;
  final String submitterEmail;
  final int createdAt; // Unix timestamp in seconds

  factory TeachingFeedbackDto.fromJson(Map<String, dynamic> json) =>
      _$TeachingFeedbackDtoFromJson(json);

  Map<String, dynamic> toJson() => _$TeachingFeedbackDtoToJson(this);

  /// Convert DTO to entity
  FeedbackItem toEntity() {
    return FeedbackItem(
      id: id,
      teachingType: TeachingFeedbackType.fromInt(typeId),
      description: content,
      submitterName: submitterName,
      submitterEmail: submitterEmail,
      submittedAt: createdAt,
      images: const [], // API v2 doesn't include images
      status: FeedbackStatus.pending, // Default status, API doesn't return it
    );
  }
}

/// 教学反馈列表分页响应 DTO
@JsonSerializable()
class TeachingFeedbackListDto {
  const TeachingFeedbackListDto({
    required this.list,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<TeachingFeedbackDto> list;
  final int total;
  final int page;
  final int pageSize;

  factory TeachingFeedbackListDto.fromJson(Map<String, dynamic> json) =>
      _$TeachingFeedbackListDtoFromJson(json);

  Map<String, dynamic> toJson() => _$TeachingFeedbackListDtoToJson(this);
}
