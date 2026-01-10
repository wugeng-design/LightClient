/// 联系人 API 数据模型
///
/// 用于联系人列表 API 响应的 JSON 序列化/反序列化
///
/// API 响应格式:
/// ```json
/// {
///   "uid": 123,
///   "nickname": "张三",
///   "avatar": "https://cdn.example.com/avatars/123.jpg",
///   "gender": 1,
///   "email": "zhangsan@example.com",
///   "role": "student",
///   "class_name": "2024级1班",
///   "updated_at": "2025-01-01T00:00:00Z"
/// }
/// ```

import 'package:arise_edx/core/utils/safe_json_parser.dart';
import '../../core/utils/jid_helper.dart';
import '../../domain/entities/contact_info.dart';

/// 联系人模型（API 层）
class ContactApiModel {
  const ContactApiModel({
    required this.uid,
    this.bareJid,
    required this.nickname,
    this.avatar,
    this.gender,
    this.email,
    this.role,
    this.className,
    this.updatedAt,
  });

  final int uid;
  final String? bareJid; // 用户的 XMPP bareJid（后端下发）
  final String nickname;
  final String? avatar;
  final int? gender;
  final String? email;
  final String? role;
  final String? className;
  final DateTime? updatedAt;

  /// 从 JSON 反序列化
  factory ContactApiModel.fromJson(Map<String, dynamic> json) {
    final updatedAtStr = SafeJsonParser.getString(json, 'updated_at');
    return ContactApiModel(
      uid: SafeJsonParser.getIntOrDefault(json, 'uid', 0),
      bareJid: SafeJsonParser.getString(json, 'bareJid'),
      nickname: SafeJsonParser.getStringOrDefault(json, 'nickname', ''),
      avatar: SafeJsonParser.getString(json, 'avatar'),
      gender: SafeJsonParser.getInt(json, 'gender'),
      email: SafeJsonParser.getString(json, 'email'),
      role: SafeJsonParser.getString(json, 'role'),
      className: SafeJsonParser.getString(json, 'class_name'),
      updatedAt: updatedAtStr != null ? DateTime.tryParse(updatedAtStr) : null,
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
      if (className != null) 'class_name': className,
      if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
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
        print('[ContactApiModel] ⚠️ bareJid is null/empty for uid=$uid, falling back to manual construction');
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
      className: className,
      updatedAt: updatedAt,
    );
  }

  /// 从 Domain Entity 创建 Model
  factory ContactApiModel.fromEntity(ContactInfo entity) {
    return ContactApiModel(
      uid: entity.uid,
      bareJid: entity.userBareJid,
      nickname: entity.nickname,
      avatar: entity.avatar,
      gender: entity.gender.value,
      email: entity.email,
      role: entity.role.value,
      className: entity.className,
      updatedAt: entity.updatedAt,
    );
  }
}

/// 联系人列表 API 响应
class ContactsListResponse {
  const ContactsListResponse({
    required this.code,
    required this.message,
    required this.data,
    this.total,
    this.hasMore,
  });

  final int code;
  final String message;
  final List<ContactApiModel> data;
  final int? total;
  final bool? hasMore;

  factory ContactsListResponse.fromJson(Map<String, dynamic> json) {
    return ContactsListResponse(
      code: SafeJsonParser.getIntOrDefault(json, 'code', -1),
      message: SafeJsonParser.getStringOrDefault(json, 'message', ''),
      data: SafeJsonParser.parseList(json['data'], ContactApiModel.fromJson),
      total: SafeJsonParser.getInt(json, 'total'),
      hasMore: SafeJsonParser.getBool(json, 'has_more'),
    );
  }

  bool get isSuccess => code == 0;
}

/// 联系人搜索请求
class ContactsSearchRequest {
  const ContactsSearchRequest({
    required this.keyword,
    this.page = 1,
    this.pageSize = 20,
  });

  final String keyword;
  final int page;
  final int pageSize;

  Map<String, dynamic> toQueryParams() {
    return {
      'keyword': keyword,
      'page': page.toString(),
      'page_size': pageSize.toString(),
    };
  }
}

/// 增量同步请求
class ContactsSyncRequest {
  const ContactsSyncRequest({
    this.updatedAfter,
    this.page = 1,
    this.pageSize = 100,
  });

  /// 上次同步时间（增量同步）
  final DateTime? updatedAfter;
  final int page;
  final int pageSize;

  Map<String, dynamic> toQueryParams() {
    return {
      if (updatedAfter != null)
        'updated_after': updatedAfter!.toIso8601String(),
      'page': page.toString(),
      'page_size': pageSize.toString(),
    };
  }
}

/// 班级成员请求
///
/// 用于获取指定班级的成员列表
class ClassContactsRequest {
  const ClassContactsRequest({
    required this.classId,
    this.page = 1,
    this.pageSize = 100,
    this.role,
  });

  /// 班级 ID
  final int classId;

  /// 分页
  final int page;
  final int pageSize;

  /// 可选：按角色筛选（student, teacher, admin）
  final String? role;

  Map<String, dynamic> toQueryParams() {
    return {
      'class_id': classId.toString(),
      'page': page.toString(),
      'page_size': pageSize.toString(),
      if (role != null) 'role': role,
    };
  }
}
