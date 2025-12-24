import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/user.dart';
import '../../domain/enums/enums.dart';

part 'user_dto.g.dart';

@JsonSerializable()
class UserDto {
  const UserDto({
    required this.id,
    this.bareJid,
    required this.email,
    required this.nickname,
    required this.avatar,
    required this.gender,
    required this.roles,
    required this.active,
  });

  final int id;
  final String? bareJid; // 用户的 XMPP bareJid
  final String email;
  final String nickname;
  final String avatar;
  final int gender;
  final List<String> roles;
  final bool active;

  factory UserDto.fromJson(Map<String, dynamic> json) =>
      _$UserDtoFromJson(json);

  Map<String, dynamic> toJson() => _$UserDtoToJson(this);

  User toEntity() {
    // TODO: 后端应下发 bareJid，待后端实现后移除此检查
    assert(() {
      if (bareJid == null || bareJid!.isEmpty) {
        // ignore: avoid_print
        print('[UserDto] ⚠️ bareJid is null/empty for user id=$id');
      }
      return true;
    }());
    return User(
      id: id,
      bareJid: bareJid,
      email: email,
      nickname: nickname,
      avatar: avatar,
      gender: Gender.fromInt(gender),
      roles: roles.map(UserRole.fromString).toList(),
      active: active,
    );
  }
}
