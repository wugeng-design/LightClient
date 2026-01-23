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
  ///
  /// 兼容多种字段名: uid, userId, id
  factory ContactApiModel.fromJson(Map<String, dynamic> json) {
    final updatedAtStr = SafeJsonParser.getString(json, 'updated_at');

    // 兼容多种 ID 字段名: uid > userId > id
    final uid = SafeJsonParser.getInt(json, 'uid') ??
        SafeJsonParser.getInt(json, 'userId') ??
        SafeJsonParser.getInt(json, 'id') ??
        0;

    // Debug: 如果 uid 为 0 且不是系统账号，打印 JSON 帮助排查
    // 系统账号 uid=0 是预期行为，不打印警告
    final isSystemAccount = SafeJsonParser.getBool(json, 'isSystemAccount');
    if (uid == 0 && isSystemAccount != true) {
      assert(() {
        // ignore: avoid_print
        print('[ContactApiModel] ⚠️ uid=0, json keys: ${json.keys.toList()}');
        return true;
      }());
    }

    return ContactApiModel(
      uid: uid,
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

/// 联系人列表请求
///
/// API: GET /api/v1/contacts
/// 支持 cursor 分页，可选 classId 筛选和 keyword 搜索
class ContactsListRequest {
  const ContactsListRequest({
    this.classId,
    this.keyword,
    this.cursor,
    this.limit = 100,
  });

  /// 班级 ID 筛选（可选）
  final int? classId;

  /// 名称搜索词（可选）
  final String? keyword;

  /// 用户 ID 游标，用于分页（可选）
  /// 返回 ID 大于此值的联系人
  final int? cursor;

  /// 每页数量（可选，默认 100）
  final int limit;

  Map<String, dynamic> toQueryParams() {
    return {
      if (classId != null) 'classId': classId.toString(),
      if (keyword != null && keyword!.isNotEmpty) 'keyword': keyword,
      if (cursor != null) 'cursor': cursor.toString(),
      'limit': limit.toString(),
    };
  }
}

/// 联系人搜索请求
///
/// API: GET /api/v1/contacts?keyword=xxx
/// 复用 /api/v1/contacts 接口，通过 keyword 参数实现搜索
class ContactsSearchRequest {
  const ContactsSearchRequest({
    required this.keyword,
    this.cursor,
    this.limit = 20,
  });

  /// 搜索关键词
  final String keyword;

  /// 用户 ID 游标，用于分页
  final int? cursor;

  /// 每页数量
  final int limit;

  Map<String, dynamic> toQueryParams() {
    return {
      'keyword': keyword,
      if (cursor != null) 'cursor': cursor.toString(),
      'limit': limit.toString(),
    };
  }
}
