import '../../core/utils/jid_helper.dart';
import '../../domain/entities/contact_info.dart';

/// 用户信息数据模型
///
/// 用于 API 响应的 JSON 序列化/反序列化
///
/// API 响应格式:
/// ```json
/// {
///   "uid": 123,
///   "bareJid": "123@xmpp.example.com",
///   "nickname": "张三",
///   "avatar": "https://cdn.example.com/avatars/123.jpg",
///   "gender": 1,
///   "email": "zhangsan@example.com",
///   "role": "member"
/// }
/// ```
class UserInfoModel {
  const UserInfoModel({
    required this.uid,
    this.bareJid,
    required this.nickname,
    this.avatar,
    this.gender,
    this.email,
    this.role,
  });

  final int uid;
  final String? bareJid; // 用户的 XMPP bareJid（后端下发）
  final String nickname;
  final String? avatar;
  final int? gender;
  final String? email;
  final String? role;

  /// 从 JSON 反序列化
  ///
  /// 防御性解析：处理缺失字段和类型不匹配
  factory UserInfoModel.fromJson(Map<String, dynamic> json) {
    // 安全获取 uid
    int uid = 0;
    final uidValue = json['uid'];
    if (uidValue is int) {
      uid = uidValue;
    } else if (uidValue is String) {
      uid = int.tryParse(uidValue) ?? 0;
    }

    // 安全获取 nickname
    String nickname = '';
    final nicknameValue = json['nickname'];
    if (nicknameValue is String) {
      nickname = nicknameValue;
    } else if (nicknameValue != null) {
      nickname = nicknameValue.toString();
    }

    return UserInfoModel(
      uid: uid,
      bareJid: json['bareJid'] as String?,
      nickname: nickname,
      avatar: json['avatar'] as String?,
      gender: json['gender'] as int?,
      email: json['email'] as String?,
      role: json['role'] as String?,
    );
  }

  /// 转换为 JSON
  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      if (bareJid != null) 'bareJid': bareJid,
      'nickname': nickname,
      if (avatar != null) 'avatar': avatar,
      if (gender != null) 'gender': gender,
      if (email != null) 'email': email,
      if (role != null) 'role': role,
    };
  }

  /// 转换为 Domain Entity
  ///
  /// [domain] 用于在后端未下发 bareJid 时构建 JID（临时兼容）
  ContactInfo toEntity(String domain) {
    final String userBareJid;
    if (bareJid != null && bareJid!.isNotEmpty) {
      userBareJid = JidHelper.normalizeBareJid(bareJid!);
    } else {
      // TODO: 后端应下发 bareJid，待后端实现后移除此回退逻辑
      assert(() {
        // ignore: avoid_print
        print('[UserInfoModel] ⚠️ bareJid is null/empty for uid=$uid, falling back to manual construction');
        return true;
      }());
      userBareJid = JidHelper.normalizeBareJid('$uid@$domain');
    }
    return ContactInfo(
      uid: uid,
      userBareJid: userBareJid,
      nickname: nickname,
      avatar: avatar,
      gender: Gender.fromInt(gender ?? 0),
      email: email,
      role: UserRole.fromString(role ?? 'student'),
    );
  }

  /// 从 Domain Entity 创建 Model
  factory UserInfoModel.fromEntity(ContactInfo entity) {
    return UserInfoModel(
      uid: entity.uid,
      bareJid: entity.userBareJid,
      nickname: entity.nickname,
      avatar: entity.avatar,
      gender: entity.gender.value,
      email: entity.email,
      role: entity.role.value,
    );
  }
}

/// API 批量查询请求
class BatchUserInfoRequest {
  const BatchUserInfoRequest({
    required this.requesterUid,
    required this.targetUids,
  });

  final int requesterUid;
  final List<int> targetUids;

  Map<String, dynamic> toJson() {
    return {
      'requester_uid': requesterUid,
      'target_uids': targetUids,
    };
  }
}

/// API 批量查询响应
class BatchUserInfoResponse {
  const BatchUserInfoResponse({
    required this.code,
    required this.message,
    required this.data,
  });

  final int code;
  final String message;
  final List<UserInfoModel> data;

  factory BatchUserInfoResponse.fromJson(Map<String, dynamic> json) {
    // 安全解析 data 列表
    final dataList = <UserInfoModel>[];
    final rawData = json['data'];
    if (rawData is List) {
      for (final item in rawData) {
        if (item is Map<String, dynamic>) {
          try {
            dataList.add(UserInfoModel.fromJson(item));
          } catch (_) {
            // 跳过解析失败的元素
          }
        }
      }
    }

    return BatchUserInfoResponse(
      code: json['code'] as int? ?? -1,
      message: json['message'] as String? ?? '',
      data: dataList,
    );
  }

  bool get isSuccess => code == 0;
}
