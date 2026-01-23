import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/member_info.dart';

part 'member_info_dto.g.dart';

@JsonSerializable()
class MemberInfoDto {
  const MemberInfoDto({
    required this.id, // id 是必需字段（系统账号为 0）
    this.bareJid,
    this.nickname,
    this.avatar,
    this.gender,
    this.isSystemAccount,
  });

  final int id; // id 是必需字段（系统账号为 0）
  final String? bareJid; // 用户的 XMPP bareJid
  final String? nickname;
  final String? avatar;
  final int? gender; // 0: 未知, 1: 男, 2: 女
  final bool? isSystemAccount; // 是否是系统账号

  factory MemberInfoDto.fromJson(Map<String, dynamic> json) =>
      _$MemberInfoDtoFromJson(json);

  Map<String, dynamic> toJson() => _$MemberInfoDtoToJson(this);

  MemberInfo toEntity() {
    // NOTE: homepage API 不下发 bareJid，属于预期行为，不打印警告
    return MemberInfo(
      id: id,
      bareJid: bareJid,
      nickname: nickname ?? '',
      avatar: avatar ?? '',
      gender: gender,
      isSystemAccount: isSystemAccount ?? false,
    );
  }
}
