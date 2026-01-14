/// IM API 测试页面模型
///
/// 包含请求历史、API 操作类型、测试结果等模型定义。
library;

import 'dart:convert';

/// API 操作类型
enum ApiOperation {
  // 会话级操作
  getConversations('获取会话列表', 'GET', '/conversations'),
  getConversationById('获取会话详情', 'GET', '/conversations/:id'),
  getConversationByJid('通过JID获取会话', 'GET', '/conversations/by-jid/:jid'),
  getMembers('获取群成员', 'GET', '/conversations/:id/members'),
  createConversation('创建群组', 'POST', '/conversations'),
  updateConversation('更新群信息', 'PUT', '/conversations/:id'),
  muteAll('全员禁言', 'PUT', '/conversations/:id/mute-all'),
  addMembers('添加成员', 'POST', '/conversations/:id/members'),
  quitGroup('退出群', 'POST', '/conversations/:id/quit'),
  disbandGroup('解散群', 'DELETE', '/conversations/:id'),
  updateMyNickname('修改群内昵称', 'PUT', '/conversations/:id/my-nickname'),
  transferOwner('转让群主', 'PUT', '/conversations/:id/transfer'),

  // 成员级操作
  removeMember('移除成员', 'DELETE', '/conversations/:id/members/:userId'),
  setMemberRole('设置成员角色', 'PUT', '/conversations/:id/members/:userId/role'),
  muteMember('禁言成员', 'PUT', '/conversations/:id/members/:userId/mute'),

  // 社区操作
  getCommunity('获取社区详情', 'GET', '/communities/:id'),

  // 班级操作（业务 API，路径前缀为 /api/v1）
  getClasses('获取班级列表', 'GET', '/classes');

  const ApiOperation(this.displayName, this.method, this.endpoint);

  /// 是否是业务 API（路径前缀为 /api/v1 而非 /api/v2/im）
  bool get isBusinessApi => this == getClasses;

  final String displayName;
  final String method;
  final String endpoint;

  /// 是否需要选择会话
  bool get requiresConversation => endpoint.contains(':id');

  /// 是否需要选择成员
  bool get requiresMember => endpoint.contains(':userId');

  /// 是否是危险操作
  bool get isDangerous =>
      this == disbandGroup || this == removeMember || this == quitGroup;
}

/// API 请求历史记录
class ApiRequestHistory {
  const ApiRequestHistory({
    required this.id,
    required this.timestamp,
    required this.operation,
    required this.endpoint,
    this.params,
    this.statusCode,
    this.response,
    this.duration,
    required this.success,
    this.errorMessage,
  });

  final String id;
  final DateTime timestamp;
  final ApiOperation operation;
  final String endpoint;
  final Map<String, dynamic>? params;
  final int? statusCode;
  final String? response;
  final Duration? duration;
  final bool success;
  final String? errorMessage;

  /// 生成唯一 ID
  static String generateId() =>
      DateTime.now().millisecondsSinceEpoch.toString();

  /// 格式化响应为 JSON
  String get formattedResponse {
    if (response == null) return '';
    try {
      final json = jsonDecode(response!);
      const encoder = JsonEncoder.withIndent('  ');
      return encoder.convert(json);
    } catch (_) {
      return response!;
    }
  }

  /// 简短描述
  String get shortDescription {
    final method = operation.method;
    final path = endpoint.length > 30
        ? '...${endpoint.substring(endpoint.length - 27)}'
        : endpoint;
    return '$method $path';
  }
}

/// API 请求信息
class ApiRequestInfo {
  const ApiRequestInfo({
    required this.method,
    required this.url,
    this.queryParams,
    this.body,
  });

  final String method;
  final String url;
  final Map<String, dynamic>? queryParams;
  final Map<String, dynamic>? body;

  /// 格式化为可读字符串
  String toFormattedString() {
    final buffer = StringBuffer();
    buffer.writeln('$method $url');

    if (queryParams != null && queryParams!.isNotEmpty) {
      buffer.writeln('\n📎 Query Params:');
      const encoder = JsonEncoder.withIndent('  ');
      buffer.writeln(encoder.convert(queryParams));
    }

    if (body != null && body!.isNotEmpty) {
      buffer.writeln('\n📦 Request Body:');
      const encoder = JsonEncoder.withIndent('  ');
      buffer.writeln(encoder.convert(body));
    }

    return buffer.toString();
  }
}

/// API 测试结果
class ApiTestResult {
  const ApiTestResult({
    required this.success,
    this.statusCode,
    this.response,
    this.duration,
    this.errorMessage,
    this.requestInfo,
  });

  final bool success;
  final int? statusCode;
  final String? response;
  final Duration? duration;
  final String? errorMessage;
  final ApiRequestInfo? requestInfo;

  factory ApiTestResult.success({
    required int statusCode,
    required String response,
    required Duration duration,
    ApiRequestInfo? requestInfo,
  }) {
    return ApiTestResult(
      success: true,
      statusCode: statusCode,
      response: response,
      duration: duration,
      requestInfo: requestInfo,
    );
  }

  factory ApiTestResult.failure({
    int? statusCode,
    String? response,
    required String errorMessage,
    Duration? duration,
    ApiRequestInfo? requestInfo,
  }) {
    return ApiTestResult(
      success: false,
      statusCode: statusCode,
      response: response,
      duration: duration,
      errorMessage: errorMessage,
      requestInfo: requestInfo,
    );
  }
}

/// API 会话 DTO（从 API 响应解析）
class ApiConversationDto {
  const ApiConversationDto({
    required this.id,
    this.communityId,
    required this.name,
    required this.type,
    this.sourceId,
    this.avatar,
    required this.memberCount,
    required this.memberVersion,
    required this.muteAll,
    required this.myRole,
    required this.myMuted,
    required this.roomBareJid,
  });

  final int id;
  final int? communityId;
  final String name;
  final int type;
  final int? sourceId;
  final String? avatar;
  final int memberCount;
  final int memberVersion;
  final bool muteAll;
  final int myRole;
  final bool myMuted;
  final String roomBareJid;

  factory ApiConversationDto.fromJson(Map<String, dynamic> json) {
    return ApiConversationDto(
      id: json['id'] as int,
      communityId: json['communityId'] as int?,
      name: json['name'] as String? ?? '',
      type: json['type'] as int? ?? 1,
      sourceId: json['sourceId'] as int?,
      avatar: json['avatar'] as String?,
      memberCount: json['memberCount'] as int? ?? 0,
      memberVersion: json['memberVersion'] as int? ?? 0,
      muteAll: json['muteAll'] as bool? ?? false,
      myRole: json['myRole'] as int? ?? 0,
      myMuted: json['myMuted'] as bool? ?? false,
      roomBareJid: json['roomBareJid'] as String? ?? '',
    );
  }

  /// 类型显示名
  String get typeName {
    switch (type) {
      case 0:
        return '单聊';
      case 1:
        return '普通群';
      case 2:
        return '公告群';
      case 3:
        return '班级群';
      case 4:
        return '系统单聊';
      default:
        return '未知';
    }
  }

  /// 角色显示名
  String get roleName {
    switch (myRole) {
      case 0:
        return '成员';
      case 1:
        return '管理员';
      case 2:
        return '群主';
      default:
        return '未知';
    }
  }

  /// 是否是管理员或群主
  bool get isAdmin => myRole >= 1;
}

/// API 成员 DTO
class ApiMemberDto {
  const ApiMemberDto({
    required this.userId,
    required this.userName,
    this.userAvatar,
    required this.bareJid,
    required this.role,
    this.roleName,
    this.nickname,
    required this.muted,
    this.joinedAt,
  });

  final int userId;
  final String userName;
  final String? userAvatar;
  final String bareJid;
  final int role;
  final String? roleName;
  final String? nickname;
  final bool muted;
  final int? joinedAt;

  factory ApiMemberDto.fromJson(Map<String, dynamic> json) {
    return ApiMemberDto(
      userId: json['userId'] as int,
      userName: json['userName'] as String? ?? '',
      userAvatar: json['userAvatar'] as String?,
      bareJid: json['bareJid'] as String? ?? '',
      role: json['role'] as int? ?? 0,
      roleName: json['roleName'] as String?,
      nickname: json['nickname'] as String?,
      muted: json['muted'] as bool? ?? false,
      joinedAt: json['joinedAt'] as int?,
    );
  }

  /// 显示名称（优先群内昵称）
  String get displayName =>
      (nickname?.isNotEmpty == true) ? nickname! : userName;

  /// 角色显示名
  String get displayRoleName {
    if (roleName?.isNotEmpty == true) return roleName!;
    switch (role) {
      case 0:
        return '成员';
      case 1:
        return '管理员';
      case 2:
        return '群主';
      default:
        return '未知';
    }
  }

  /// 是否是管理员或群主
  bool get isAdmin => role >= 1;
}

/// 操作参数定义
class OperationParam {
  const OperationParam({
    required this.name,
    required this.label,
    required this.type,
    this.required = false,
    this.defaultValue,
    this.options,
    this.hint,
  });

  final String name;
  final String label;
  final ParamType type;
  final bool required;
  final dynamic defaultValue;
  final List<ParamOption>? options;
  final String? hint;
}

enum ParamType {
  text,
  number,
  bool,
  select,
  multiSelect,
}

class ParamOption {
  const ParamOption(this.value, this.label);

  final dynamic value;
  final String label;
}

/// 获取操作的参数定义
List<OperationParam> getOperationParams(ApiOperation operation) {
  switch (operation) {
    case ApiOperation.getConversations:
      return [
        const OperationParam(
          name: 'type',
          label: '会话类型',
          type: ParamType.select,
          options: [
            ParamOption(null, '全部'),
            ParamOption(0, '单聊'),
            ParamOption(1, '普通群'),
            ParamOption(2, '公告群'),
            ParamOption(3, '班级群'),
            ParamOption(4, '系统单聊'),
          ],
        ),
        const OperationParam(
          name: 'communityId',
          label: '社区ID',
          type: ParamType.number,
          hint: '可选，筛选指定社区',
        ),
      ];

    case ApiOperation.getConversationByJid:
      return [
        const OperationParam(
          name: 'jid',
          label: 'Room Bare JID',
          type: ParamType.text,
          required: true,
          hint: '群组的 Bare JID',
        ),
      ];

    case ApiOperation.getMembers:
      return [
        const OperationParam(
          name: 'version',
          label: '版本号',
          type: ParamType.number,
          hint: '增量同步版本号，不传返回全量',
        ),
        const OperationParam(
          name: 'page',
          label: '页码',
          type: ParamType.number,
          defaultValue: 1,
        ),
        const OperationParam(
          name: 'pageSize',
          label: '每页数量',
          type: ParamType.number,
          defaultValue: 100,
        ),
      ];

    case ApiOperation.createConversation:
      return [
        const OperationParam(
          name: 'name',
          label: '群名称',
          type: ParamType.text,
          required: true,
        ),
        const OperationParam(
          name: 'type',
          label: '群类型',
          type: ParamType.select,
          defaultValue: 1,
          options: [
            ParamOption(1, '普通群'),
            ParamOption(2, '公告群'),
          ],
        ),
        const OperationParam(
          name: 'communityId',
          label: '社区ID',
          type: ParamType.number,
          hint: '可选，为空创建临时群',
        ),
        const OperationParam(
          name: 'memberUserIds',
          label: '成员用户ID',
          type: ParamType.text,
          hint: '逗号分隔的用户ID列表',
        ),
      ];

    case ApiOperation.updateConversation:
      return [
        const OperationParam(
          name: 'name',
          label: '群名称',
          type: ParamType.text,
        ),
        const OperationParam(
          name: 'avatar',
          label: '群头像',
          type: ParamType.text,
        ),
        const OperationParam(
          name: 'announcement',
          label: '群公告',
          type: ParamType.text,
        ),
      ];

    case ApiOperation.muteAll:
      return [
        const OperationParam(
          name: 'muteAll',
          label: '全员禁言',
          type: ParamType.bool,
          required: true,
          defaultValue: true,
        ),
      ];

    case ApiOperation.addMembers:
      return [
        const OperationParam(
          name: 'userIds',
          label: '用户ID列表',
          type: ParamType.text,
          required: true,
          hint: '逗号分隔的用户ID',
        ),
      ];

    case ApiOperation.updateMyNickname:
      return [
        const OperationParam(
          name: 'nickname',
          label: '群内昵称',
          type: ParamType.text,
          required: true,
        ),
      ];

    case ApiOperation.transferOwner:
      return [
        const OperationParam(
          name: 'newOwnerUserId',
          label: '新群主用户ID',
          type: ParamType.number,
          required: true,
        ),
      ];

    case ApiOperation.setMemberRole:
      return [
        const OperationParam(
          name: 'role',
          label: '角色',
          type: ParamType.select,
          required: true,
          options: [
            ParamOption(0, '普通成员'),
            ParamOption(1, '管理员'),
          ],
        ),
      ];

    case ApiOperation.muteMember:
      return [
        const OperationParam(
          name: 'muted',
          label: '禁言',
          type: ParamType.bool,
          required: true,
          defaultValue: true,
        ),
        const OperationParam(
          name: 'duration',
          label: '时长(秒)',
          type: ParamType.number,
          hint: '0表示永久禁言',
          defaultValue: 0,
        ),
      ];

    case ApiOperation.getCommunity:
      return [
        const OperationParam(
          name: 'id',
          label: '社区ID',
          type: ParamType.number,
          required: true,
        ),
      ];

    case ApiOperation.getClasses:
      return [
        const OperationParam(
          name: 'status',
          label: '状态',
          type: ParamType.select,
          options: [
            ParamOption(null, '全部'),
            ParamOption(1, '进行中'),
            ParamOption(2, '已结束'),
          ],
        ),
      ];

    // 无需额外参数的操作
    case ApiOperation.getConversationById:
    case ApiOperation.quitGroup:
    case ApiOperation.disbandGroup:
    case ApiOperation.removeMember:
      return [];
  }
}
