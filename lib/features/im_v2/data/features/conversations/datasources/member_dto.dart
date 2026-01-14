import '../../../../core/utils/jid_helper.dart';
import 'conversation_dto.dart' show MemberRole;

/// 群成员数据传输对象
///
/// 用于数据源层与业务层之间的数据传输
/// 映射 API 返回的 Member 对象
///
/// API 响应字段：
/// - userId: 用户ID（用于管理操作）
/// - userName: 用户名称
/// - userAvatar: 用户头像
/// - bareJid: IM BareJID（混淆格式）
/// - role: 角色 (0-成员 1-管理员 2-群主)
/// - roleName: 角色名称
/// - nickname: 群内昵称
/// - muted: 是否被禁言
/// - joinedAt: 加入时间
class MemberDto {
  const MemberDto({
    required this.userId,
    required this.userName,
    this.userAvatar,
    required this.bareJid,
    this.role = 0,
    this.roleName,
    this.nickname,
    this.muted = false,
    this.joinedAt,
  });

  /// 用户ID（业务系统ID，用于管理操作）
  final int userId;

  /// 用户名称
  final String userName;

  /// 用户头像
  final String? userAvatar;

  /// IM BareJID（混淆格式，不可预测）
  final String bareJid;

  /// 角色
  /// - 0: 普通成员
  /// - 1: 管理员
  /// - 2: 群主
  final int role;

  /// 角色名称
  final String? roleName;

  /// 群内昵称
  final String? nickname;

  /// 是否被禁言
  final bool muted;

  /// 加入时间（毫秒时间戳）
  final int? joinedAt;

  // ===========================================================================
  // 便捷属性
  // ===========================================================================

  /// 是否为管理员或群主
  bool get isAdmin => role >= 1;

  /// 是否为群主
  bool get isOwner => role == 2;

  /// 显示名称（优先群昵称，其次用户名）
  String get displayName => (nickname?.isNotEmpty == true) ? nickname! : userName;

  /// 加入时间（DateTime）
  DateTime? get joinedAtDateTime =>
      joinedAt != null ? DateTime.fromMillisecondsSinceEpoch(joinedAt!) : null;

  /// 角色枚举
  MemberRole get roleEnum => MemberRole.fromValue(role);

  // ===========================================================================
  // 转换方法
  // ===========================================================================

  /// 从 API JSON 创建
  ///
  /// 注意：bareJid 会被规范化为小写，确保与本地数据库一致
  factory MemberDto.fromJson(Map<String, dynamic> json) {
    // 规范化 JID：转为小写以匹配本地数据库
    final rawJid = json['bareJid'] as String? ?? '';
    final normalizedJid = rawJid.isNotEmpty
        ? JidHelper.normalizeBareJid(rawJid)
        : '';

    return MemberDto(
      userId: json['userId'] as int,
      userName: json['userName'] as String? ?? '',
      userAvatar: json['userAvatar'] as String?,
      bareJid: normalizedJid,
      role: json['role'] as int? ?? 0,
      roleName: json['roleName'] as String?,
      nickname: json['nickname'] as String?,
      muted: json['muted'] as bool? ?? false,
      joinedAt: json['joinedAt'] as int?,
    );
  }

  /// 转换为 JSON（用于调试）
  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'userName': userName,
      'userAvatar': userAvatar,
      'bareJid': bareJid,
      'role': role,
      'roleName': roleName,
      'nickname': nickname,
      'muted': muted,
      'joinedAt': joinedAt,
    };
  }

  /// 复制并修改部分字段
  MemberDto copyWith({
    int? userId,
    String? userName,
    String? userAvatar,
    String? bareJid,
    int? role,
    String? roleName,
    String? nickname,
    bool? muted,
    int? joinedAt,
  }) {
    return MemberDto(
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userAvatar: userAvatar ?? this.userAvatar,
      bareJid: bareJid ?? this.bareJid,
      role: role ?? this.role,
      roleName: roleName ?? this.roleName,
      nickname: nickname ?? this.nickname,
      muted: muted ?? this.muted,
      joinedAt: joinedAt ?? this.joinedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MemberDto &&
          runtimeType == other.runtimeType &&
          bareJid == other.bareJid;

  @override
  int get hashCode => bareJid.hashCode;

  @override
  String toString() =>
      'MemberDto(userId: $userId, name: $displayName, jid: $bareJid)';
}

/// 成员列表同步结果
///
/// 用于增量同步群成员
class MemberSyncResult {
  const MemberSyncResult({
    required this.total,
    required this.version,
    required this.hasMore,
    required this.members,
  });

  /// 成员总数
  final int total;

  /// 当前版本号
  final int version;

  /// 是否还有更多
  final bool hasMore;

  /// 成员列表
  final List<MemberDto> members;

  /// 从 API JSON 创建
  factory MemberSyncResult.fromJson(Map<String, dynamic> json) {
    final list = json['list'] as List<dynamic>? ?? [];
    return MemberSyncResult(
      total: json['total'] as int? ?? 0,
      version: json['version'] as int? ?? 0,
      hasMore: json['hasMore'] as bool? ?? false,
      members: list.map((e) => MemberDto.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  /// 空结果
  static const empty = MemberSyncResult(
    total: 0,
    version: 0,
    hasMore: false,
    members: [],
  );
}
