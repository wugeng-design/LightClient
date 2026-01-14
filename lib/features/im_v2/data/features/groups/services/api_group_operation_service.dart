import 'package:dio/dio.dart';

import 'package:arise_edx/core/utils/safe_json_parser.dart';
import '../../../../core/logging/im_logger.dart';
import '../../conversations/datasources/data_source_mode.dart';
import 'group_operation_service.dart';

/// API 群管理操作服务
///
/// 业务 API 模式：使用业务 API 执行群管理操作
///
/// 适用场景：
/// - hybridClassId 数据源模式
/// - apiIncremental 数据源模式
///
/// API 端点：
/// - POST /api/v2/im/conversations - 创建群
/// - POST /api/v2/im/conversations/:id/members - 邀请成员
/// - DELETE /api/v2/im/conversations/:id/members/:userId - 移除成员
/// - PATCH /api/v2/im/conversations/:id - 修改群信息
/// - PATCH /api/v2/im/conversations/:id/members/:userId - 设置成员角色
/// - DELETE /api/v2/im/conversations/:id - 解散群
/// - DELETE /api/v2/im/conversations/:id/members/me - 退出群
class ApiGroupOperationService implements GroupOperationService {
  ApiGroupOperationService({
    required Dio dio,
    required DataSourceMode dataSourceMode,
  })  : _dio = dio,
        _dataSourceMode = dataSourceMode;

  final Dio _dio;
  final DataSourceMode _dataSourceMode;

  static const String _tag = 'ApiGroupOperationService';

  /// API 路径
  static const String _basePath = '/api/v2/im/conversations';

  @override
  DataSourceMode get mode => _dataSourceMode;

  // ===========================================================================
  // 群组生命周期
  // ===========================================================================

  @override
  Future<CreateGroupResult> createGroup({
    required String name,
    List<String> memberJids = const [],
    List<int> memberUserIds = const [],
    String? description,
  }) async {
    try {
      imLog('创建群组: $name, 成员UserIds: ${memberUserIds.length}, 成员Jids: ${memberJids.length}', tag: _tag);

      // API 模式需要 memberUserIds（整数用户 ID）
      if (memberUserIds.isEmpty) {
        imLogWarn('⚠️ memberUserIds 为空，API 可能无法正确添加成员', tag: _tag);
      }

      final response = await _dio.post(
        _basePath,
        data: {
          'name': name,
          'memberUserIds': memberUserIds,
          if (description != null) 'description': description,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        return CreateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.invalidResponse,
          errorMessage: 'Invalid response format',
        );
      }

      final code = SafeJsonParser.getInt(data, 'code');
      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return CreateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      final resultData = SafeJsonParser.getMap(data, 'data');
      final roomBareJid = SafeJsonParser.getString(resultData, 'roomBareJid');
      final conversationId = SafeJsonParser.getString(resultData, 'id');

      if (roomBareJid == null) {
        return CreateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.invalidResponse,
          errorMessage: 'Missing roomBareJid in response',
        );
      }

      imLog('群组创建成功: $roomBareJid', tag: _tag);
      return CreateGroupResult.success(
        roomBareJid: roomBareJid,
        conversationId: conversationId,
      );
    } on DioException catch (e) {
      imLogError('创建群组失败: ${e.message}', tag: _tag);
      return CreateGroupResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('创建群组失败: $e', tag: _tag);
      return CreateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<JoinGroupResult> joinGroup({
    required String roomBareJid,
    required String nickname,
    String? password,
  }) async {
    // API 模式下，加入群组通过邀请机制，不直接支持主动加入
    imLogWarn('joinGroup: API 模式暂不支持主动加入群组', tag: _tag);
    return JoinGroupResult.failure(
      errorCode: GroupOperationErrorCodes.unknown,
      errorMessage: 'API 模式暂不支持主动加入群组',
    );
  }

  @override
  Future<LeaveGroupResult> leaveGroup(String roomBareJid) async {
    try {
      imLog('退出群组: $roomBareJid', tag: _tag);

      // 需要先获取 conversationId
      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return LeaveGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // API: POST /api/v2/im/conversations/:id/quit
      final response = await _dio.post(
        '$_basePath/$conversationId/quit',
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return LeaveGroupResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('退出群组成功', tag: _tag);
      return LeaveGroupResult.success();
    } on DioException catch (e) {
      imLogError('退出群组失败: ${e.message}', tag: _tag);
      return LeaveGroupResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('退出群组失败: $e', tag: _tag);
      return LeaveGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<DisbandGroupResult> disbandGroup(String roomBareJid, {String? reason}) async {
    try {
      imLog('解散群组: $roomBareJid', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return DisbandGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      final response = await _dio.delete(
        '$_basePath/$conversationId',
        data: {
          if (reason != null) 'reason': reason,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return DisbandGroupResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('解散群组成功', tag: _tag);
      return DisbandGroupResult.success();
    } on DioException catch (e) {
      imLogError('解散群组失败: ${e.message}', tag: _tag);
      return DisbandGroupResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('解散群组失败: $e', tag: _tag);
      return DisbandGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  // ===========================================================================
  // 成员管理
  // ===========================================================================

  @override
  Future<InviteMembersResult> inviteMembers({
    required String roomBareJid,
    List<String> memberJids = const [],
    List<int> memberUserIds = const [],
    String? reason,
  }) async {
    try {
      imLog('邀请成员: $roomBareJid, userIds: ${memberUserIds.length}, jids: ${memberJids.length}', tag: _tag);

      // API 模式需要 memberUserIds
      if (memberUserIds.isEmpty) {
        imLogWarn('⚠️ memberUserIds 为空，API 可能无法正确添加成员', tag: _tag);
        return InviteMembersResult.failure(
          errorCode: GroupOperationErrorCodes.unknown,
          errorMessage: '请选择要邀请的成员',
        );
      }

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return InviteMembersResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // API: POST /api/v2/im/conversations/:id/members, body: { userIds: [int] }
      final response = await _dio.post(
        '$_basePath/$conversationId/members',
        data: {
          'userIds': memberUserIds,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return InviteMembersResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      // API 返回可能不含详细结果，使用传入数量作为默认值
      imLog('邀请成员成功: ${memberUserIds.length}', tag: _tag);
      return InviteMembersResult.success(
        invitedCount: memberUserIds.length,
        failedJids: [],
      );
    } on DioException catch (e) {
      imLogError('邀请成员失败: ${e.message}', tag: _tag);
      return InviteMembersResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('邀请成员失败: $e', tag: _tag);
      return InviteMembersResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<RemoveMemberResult> removeMember({
    required String roomBareJid,
    required String memberJid,
    String? reason,
  }) async {
    try {
      imLog('移除成员: $roomBareJid, 成员: $memberJid', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // 需要将 memberJid 转换为 userId
      final userId = _extractUserIdFromJid(memberJid);

      final response = await _dio.delete(
        '$_basePath/$conversationId/members/$userId',
        data: {
          if (reason != null) 'reason': reason,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('移除成员成功', tag: _tag);
      return RemoveMemberResult.success();
    } on DioException catch (e) {
      imLogError('移除成员失败: ${e.message}', tag: _tag);
      return RemoveMemberResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('移除成员失败: $e', tag: _tag);
      return RemoveMemberResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  /// 设置成员角色
  ///
  /// **注意**: apiIncremental 模式下暂不使用此功能。
  /// 业务系统中成员角色由业务角色（班级身份等）决定，
  /// 而非 IM 层面的群角色，因此此 API 调用不会产生实际业务效果。
  ///
  /// 保留此实现以保持接口完整性，未来如需使用可直接启用。
  @override
  Future<SetMemberRoleResult> setMemberRole({
    required String roomBareJid,
    required String memberJid,
    required GroupMemberRole role,
  }) async {
    // apiIncremental 模式下，角色由业务系统管理，此 API 暂不使用
    imLogWarn('setMemberRole: apiIncremental 模式下暂不使用，角色由业务系统管理', tag: _tag);

    try {
      imLog('设置成员角色: $roomBareJid, 成员: $memberJid, 角色: $role', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return SetMemberRoleResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      final userId = _extractUserIdFromJid(memberJid);

      // API: PUT /api/v2/im/conversations/:id/members/:userId/role
      // body: { role: int } (0=普通成员, 1=管理员)
      final response = await _dio.put(
        '$_basePath/$conversationId/members/$userId/role',
        data: {
          'role': _memberRoleToApiRoleInt(role),
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return SetMemberRoleResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('设置成员角色成功', tag: _tag);
      return SetMemberRoleResult.success();
    } on DioException catch (e) {
      imLogError('设置成员角色失败: ${e.message}', tag: _tag);
      return SetMemberRoleResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('设置成员角色失败: $e', tag: _tag);
      return SetMemberRoleResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<TransferOwnerResult> transferOwner({
    required String roomBareJid,
    required String newOwnerJid,
  }) async {
    try {
      imLog('转让群主: $roomBareJid -> $newOwnerJid', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      final userIdStr = _extractUserIdFromJid(newOwnerJid);
      final newOwnerUserId = int.tryParse(userIdStr);
      if (newOwnerUserId == null) {
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.unknown,
          errorMessage: '无效的用户ID',
        );
      }

      // API: PUT /api/v2/im/conversations/:id/transfer
      // body: { newOwnerUserId: int }
      final response = await _dio.put(
        '$_basePath/$conversationId/transfer',
        data: {
          'newOwnerUserId': newOwnerUserId,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('转让群主成功', tag: _tag);
      return TransferOwnerResult.success();
    } on DioException catch (e) {
      imLogError('转让群主失败: ${e.message}', tag: _tag);
      return TransferOwnerResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('转让群主失败: $e', tag: _tag);
      return TransferOwnerResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  // ===========================================================================
  // 群信息修改
  // ===========================================================================

  @override
  Future<UpdateGroupResult> updateGroupName({
    required String roomBareJid,
    required String newName,
  }) async {
    try {
      imLog('修改群名称: $roomBareJid -> $newName', tag: _tag);

      if (newName.trim().isEmpty) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.invalidGroupName,
          errorMessage: '群名称不能为空',
        );
      }

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // API: PUT /api/v2/im/conversations/:id
      final response = await _dio.put(
        '$_basePath/$conversationId',
        data: {
          'name': newName,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('修改群名称成功', tag: _tag);
      return UpdateGroupResult.success();
    } on DioException catch (e) {
      imLogError('修改群名称失败: ${e.message}', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('修改群名称失败: $e', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<UpdateGroupResult> setAnnouncement({
    required String roomBareJid,
    required String announcement,
  }) async {
    try {
      imLog('设置群公告: $roomBareJid', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // API: PUT /api/v2/im/conversations/:id
      final response = await _dio.put(
        '$_basePath/$conversationId',
        data: {
          'announcement': announcement,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('设置群公告成功', tag: _tag);
      return UpdateGroupResult.success();
    } on DioException catch (e) {
      imLogError('设置群公告失败: ${e.message}', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('设置群公告失败: $e', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<UpdateGroupResult> setMuteAll({
    required String roomBareJid,
    required bool muteAll,
  }) async {
    try {
      imLog('设置全员禁言: $roomBareJid, muteAll: $muteAll', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // API: PUT /api/v2/im/conversations/:id/mute-all
      final response = await _dio.put(
        '$_basePath/$conversationId/mute-all',
        data: {
          'muteAll': muteAll,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('设置全员禁言成功', tag: _tag);
      return UpdateGroupResult.success();
    } on DioException catch (e) {
      imLogError('设置全员禁言失败: ${e.message}', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('设置全员禁言失败: $e', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<UpdateGroupResult> muteMember({
    required String roomBareJid,
    required String memberJid,
    required bool muted,
    int? duration,
  }) async {
    try {
      imLog('禁言成员: $roomBareJid, 成员: $memberJid, muted: $muted', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      final userId = _extractUserIdFromJid(memberJid);

      // API: PUT /api/v2/im/conversations/:id/members/:userId/mute
      final response = await _dio.put(
        '$_basePath/$conversationId/members/$userId/mute',
        data: {
          'muted': muted,
          if (duration != null) 'duration': duration,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('禁言成员成功', tag: _tag);
      return UpdateGroupResult.success();
    } on DioException catch (e) {
      imLogError('禁言成员失败: ${e.message}', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('禁言成员失败: $e', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<UpdateGroupResult> updateMyNickname({
    required String roomBareJid,
    required String nickname,
  }) async {
    try {
      imLog('修改群内昵称: $roomBareJid', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // API: PUT /api/v2/im/conversations/:id/my-nickname
      final response = await _dio.put(
        '$_basePath/$conversationId/my-nickname',
        data: {
          'nickname': nickname,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('修改群内昵称成功', tag: _tag);
      return UpdateGroupResult.success();
    } on DioException catch (e) {
      imLogError('修改群内昵称失败: ${e.message}', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('修改群内昵称失败: $e', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // Dio 由 Provider 管理，无需手动释放
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 通过 roomBareJid 获取 conversationId
  ///
  /// TODO: 优化为本地缓存查询，避免每次都请求 API
  Future<String?> _getConversationIdByJid(String roomBareJid) async {
    try {
      final response = await _dio.get(
        '/api/v2/im/conversations/by-jid/$roomBareJid',
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');
      if (code != 0) {
        return null;
      }

      final resultData = SafeJsonParser.getMap(data, 'data');
      return SafeJsonParser.getString(resultData, 'id');
    } catch (e) {
      imLogError('获取 conversationId 失败: $e', tag: _tag);
      return null;
    }
  }

  /// 从 JID 中提取 userId
  ///
  /// 例如：123@example.com → 123
  String _extractUserIdFromJid(String memberJid) {
    final atIndex = memberJid.indexOf('@');
    if (atIndex > 0) {
      return memberJid.substring(0, atIndex);
    }
    return memberJid;
  }

  /// GroupMemberRole -> API 角色字符串 (已废弃，保留用于 XMPP 模式)
  String _memberRoleToApiRole(GroupMemberRole role) {
    switch (role) {
      case GroupMemberRole.owner:
        return 'owner';
      case GroupMemberRole.admin:
        return 'admin';
      case GroupMemberRole.member:
        return 'member';
      case GroupMemberRole.visitor:
        return 'visitor';
    }
  }

  /// GroupMemberRole -> API 角色整数
  ///
  /// API 使用 int 类型：0=普通成员, 1=管理员, 2=群主
  int _memberRoleToApiRoleInt(GroupMemberRole role) {
    switch (role) {
      case GroupMemberRole.owner:
        return 2;
      case GroupMemberRole.admin:
        return 1;
      case GroupMemberRole.member:
      case GroupMemberRole.visitor:
        return 0;
    }
  }

  /// 映射 DioException 到错误码
  String _mapDioErrorCode(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return GroupOperationErrorCodes.timeout;
      case DioExceptionType.connectionError:
        return GroupOperationErrorCodes.networkError;
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        if (statusCode == 403) {
          return GroupOperationErrorCodes.forbidden;
        } else if (statusCode == 404) {
          return GroupOperationErrorCodes.groupNotFound;
        }
        return GroupOperationErrorCodes.apiError;
      default:
        return GroupOperationErrorCodes.unknown;
    }
  }
}
