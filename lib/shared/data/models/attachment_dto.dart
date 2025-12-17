import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/attachment.dart';

part 'attachment_dto.g.dart';

@JsonSerializable()
class AttachmentDto {
  const AttachmentDto({
    this.filename,
    this.fullpath,
    this.md5,  // 可选：详情 API 不返回
    this.size,
  });

  final String? filename;
  final String? fullpath;
  final String? md5;  // 可选：详情 API 不返回
  final int? size;

  factory AttachmentDto.fromJson(Map<String, dynamic> json) =>
      _$AttachmentDtoFromJson(json);

  Map<String, dynamic> toJson() => _$AttachmentDtoToJson(this);

  Attachment toEntity() => Attachment(
        filename: filename ?? '',
        fullpath: fullpath ?? '',
        md5: md5,
        size: size ?? 0,
      );
}
