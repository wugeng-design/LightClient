/// API 群信息模型
///
/// 表示业务 API 返回的群组信息
/// 用于群列表同步和本地缓存
library;

import '../../../models/business_role.dart';

/// API 群信息
///
/// 数据来源：GET /api/groups（或类似接口）
class ApiGroupInfo {
  /// 群组的 bareJid（主键）
  final String bareJid;

  /// 群标题（业务 API 返回）
  final String title;

  /// 社群 ID（用于分组显示）
  ///
  /// API 返回 int 类型，0 或 null 表示非社区群
  final int? communityId;

  /// 社群名称
  final String? communityName;

  /// 成员版本号（用于增量同步）
  ///
  /// 与本地版本对比：
  /// - 不同 → 需要重新获取成员列表
  /// - 相同 → 跳过成员同步
  final int memberVersion;

  /// 我在群中的业务角色
  final BusinessRole myRole;

  /// 额外数据（预留扩展）
  final Map<String, dynamic>? extra;

  const ApiGroupInfo({
    required this.bareJid,
    required this.title,
    this.communityId,
    this.communityName,
    this.memberVersion = 0,
    this.myRole = BusinessRole.member,
    this.extra,
  });

  /// 从 JSON 创建
  factory ApiGroupInfo.fromJson(Map<String, dynamic> json) {
    return ApiGroupInfo(
      bareJid: json['bare_jid'] as String? ?? json['jid'] as String,
      title: json['title'] as String? ?? json['name'] as String? ?? '',
      communityId: json['community_id'] as int?,
      communityName: json['community_name'] as String?,
      memberVersion: json['member_version'] as int? ?? 0,
      myRole: BusinessRole.fromString(json['my_role'] as String?),
      extra: json['extra'] as Map<String, dynamic>?,
    );
  }

  /// 转换为 JSON
  Map<String, dynamic> toJson() {
    return {
      'bare_jid': bareJid,
      'title': title,
      if (communityId != null) 'community_id': communityId,
      if (communityName != null) 'community_name': communityName,
      'member_version': memberVersion,
      'my_role': myRole.value,
      if (extra != null) 'extra': extra,
    };
  }

  /// 复制并修改
  ApiGroupInfo copyWith({
    String? bareJid,
    String? title,
    int? communityId,
    String? communityName,
    int? memberVersion,
    BusinessRole? myRole,
    Map<String, dynamic>? extra,
  }) {
    return ApiGroupInfo(
      bareJid: bareJid ?? this.bareJid,
      title: title ?? this.title,
      communityId: communityId ?? this.communityId,
      communityName: communityName ?? this.communityName,
      memberVersion: memberVersion ?? this.memberVersion,
      myRole: myRole ?? this.myRole,
      extra: extra ?? this.extra,
    );
  }

  @override
  String toString() {
    return 'ApiGroupInfo(bareJid: $bareJid, title: $title, '
        'community: $communityId, version: $memberVersion, role: ${myRole.value})';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ApiGroupInfo && other.bareJid == bareJid;
  }

  @override
  int get hashCode => bareJid.hashCode;
}

/// API 群成员信息
///
/// 数据来源：
/// - GET /api/groups/{bareJid}/members（普通群）
/// - GET /api/classes/{classId}/members（班级群）
class ApiGroupMemberInfo {
  /// 成员的 bareJid
  final String memberJid;

  /// 业务系统用户 ID
  final int? uid;

  /// 业务角色
  final BusinessRole businessRole;

  /// 昵称（显示用）
  final String? nickname;

  /// 头像 URL
  final String? avatarUrl;

  /// 加入时间
  final DateTime? joinedAt;

  const ApiGroupMemberInfo({
    required this.memberJid,
    this.uid,
    this.businessRole = BusinessRole.member,
    this.nickname,
    this.avatarUrl,
    this.joinedAt,
  });

  /// 从 JSON 创建
  factory ApiGroupMemberInfo.fromJson(Map<String, dynamic> json) {
    return ApiGroupMemberInfo(
      memberJid: json['member_jid'] as String? ?? json['jid'] as String,
      uid: json['uid'] as int?,
      businessRole: BusinessRole.fromString(json['business_role'] as String?),
      nickname: json['nickname'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      joinedAt: json['joined_at'] != null
          ? DateTime.tryParse(json['joined_at'] as String)
          : null,
    );
  }

  /// 转换为 JSON
  Map<String, dynamic> toJson() {
    return {
      'member_jid': memberJid,
      if (uid != null) 'uid': uid,
      'business_role': businessRole.value,
      if (nickname != null) 'nickname': nickname,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
      if (joinedAt != null) 'joined_at': joinedAt!.toIso8601String(),
    };
  }

  @override
  String toString() {
    return 'ApiGroupMemberInfo(jid: $memberJid, uid: $uid, role: ${businessRole.value})';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ApiGroupMemberInfo && other.memberJid == memberJid;
  }

  @override
  int get hashCode => memberJid.hashCode;
}
