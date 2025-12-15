import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/member_info.dart';

part 'member_info_dto.g.dart';

@JsonSerializable()
class MemberInfoDto {
  const MemberInfoDto({
    required this.id,
    this.bareJid,
    required this.nickname,
    required this.avatar,
    this.gender,
  });

  final int id;
  final String? bareJid; // 用户的 XMPP bareJid
  final String nickname;
  final String avatar;
  final int? gender; // 0: 未知, 1: 男, 2: 女

  factory MemberInfoDto.fromJson(Map<String, dynamic> json) =>
      _$MemberInfoDtoFromJson(json);

  Map<String, dynamic> toJson() => _$MemberInfoDtoToJson(this);

  MemberInfo toEntity() {
    // TODO: 后端应下发 bareJid，待后端实现后移除此检查
    assert(() {
      if (bareJid == null || bareJid!.isEmpty) {
        print('[MemberInfoDto] ⚠️ bareJid is null/empty for member id=$id');
      }
      return true;
    }());
    return MemberInfo(
      id: id,
      bareJid: bareJid,
      nickname: nickname,
      avatar: avatar,
      gender: gender,
    );
  }
}
