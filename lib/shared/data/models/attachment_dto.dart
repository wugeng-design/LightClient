import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/attachment.dart';

part 'attachment_dto.g.dart';

@JsonSerializable()
class AttachmentDto {
  const AttachmentDto({
    required this.filename,
    required this.fullpath,
    required this.md5,
    required this.size,
  });

  final String filename;
  final String fullpath;
  final String md5;
  final int size;

  factory AttachmentDto.fromJson(Map<String, dynamic> json) =>
      _$AttachmentDtoFromJson(json);

  Map<String, dynamic> toJson() => _$AttachmentDtoToJson(this);

  Attachment toEntity() => Attachment(
        filename: filename,
        fullpath: fullpath,
        md5: md5,
        size: size,
      );
}
