import 'package:dio/dio.dart';

import 'package:arise_edx/core/utils/safe_json_parser.dart';
import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../conversations/datasources/conversation_list_data_source.dart';
import '../../conversations/datasources/data_source_mode.dart';
import '../../../infrastructure/database/daos/api_group_members_dao.dart';
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../../infrastructure/database/daos/conversations_dao.dart';
import 'group_operation_service.dart';

/// API 群管理操作服务
///
/// 业务 API 模式：使用业务 API 执行群管理操作
///
/// 模式支持：
/// - apiIncremental: 支持完整群管理功能
/// - hybridClassId: 服务器不支持，所有操作返回 MODE_NOT_SUPPORTED 错误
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
    ApiGroupMembersDao? apiGroupMembersDao,
    ApiGroupsDao? apiGroupsDao,
    ConversationsDao? conversationsDao,
    ConversationListDataSource? conversationListDataSource,
  })  : _dio = dio,
        _dataSourceMode = dataSourceMode,
        _apiGroupMembersDao = apiGroupMembersDao,
        _apiGroupsDao = apiGroupsDao,
        _conversationsDao = conversationsDao,
        _conversationListDataSource = conversationListDataSource;

  final Dio _dio;
  final DataSourceMode _dataSourceMode;
  final ApiGroupMembersDao? _apiGroupMembersDao;
  final ApiGroupsDao? _apiGroupsDao;
  final ConversationsDao? _conversationsDao;
  final ConversationListDataSource? _conversationListDataSource;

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
    // hybridClassId 模式下服务器不支持创建群
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('createGroup: hybridClassId 模式不支持创建群', tag: _tag);
      return CreateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持创建群组',
      );
    }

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

      // API 成功后，清理本地数据
      await _cleanupLocalGroupData(roomBareJid);

      // 刷新会话列表（API 不再返回该群）
      await _conversationListDataSource?.forceRefresh();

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
    // hybridClassId 模式下服务器不支持解散群
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('disbandGroup: hybridClassId 模式不支持解散群', tag: _tag);
      return DisbandGroupResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持解散群组',
      );
    }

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

      // API 成功后，清理本地数据
      await _cleanupLocalGroupData(roomBareJid);

      // 刷新会话列表（API 不再返回该群）
      await _conversationListDataSource?.forceRefresh();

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
    // hybridClassId 模式下服务器不支持邀请成员
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('inviteMembers: hybridClassId 模式不支持邀请成员', tag: _tag);
      return InviteMembersResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持邀请成员',
      );
    }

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
        final rawMessage = SafeJsonParser.getString(data, 'message');
        return InviteMembersResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: _friendlyErrorMessage(rawMessage),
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
    int? memberUserId,
    String? reason,
  }) async {
    // hybridClassId 模式下服务器不支持移除成员
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('removeMember: hybridClassId 模式不支持移除成员', tag: _tag);
      return RemoveMemberResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持移除成员',
      );
    }

    try {
      imLog('移除成员: $roomBareJid, 成员: $memberJid, uid: $memberUserId', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // 优先使用传入的 memberUserId，否则从本地数据库查询
      final userId = memberUserId ?? await _getMemberUserId(roomBareJid, memberJid);

      if (userId == null) {
        imLogError('❌ 无法获取成员的数字 userId，memberJid: $memberJid', tag: _tag);
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.unknown,
          errorMessage: '无法获取成员信息，请刷新成员列表后重试',
        );
      }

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

      // API 成功后，删除本地成员记录
      if (_apiGroupMembersDao != null) {
        await _apiGroupMembersDao.deleteMember(roomBareJid, memberJid);
        imLog('✓ 已删除本地成员记录', tag: _tag);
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

  @override
  Future<RemoveMembersBatchResult> removeMembersBatch({
    required String roomBareJid,
    required List<int> memberUserIds,
  }) async {
    // hybridClassId 模式下服务器不支持移除成员
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('removeMembersBatch: hybridClassId 模式不支持批量移除成员', tag: _tag);
      return RemoveMembersBatchResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持批量移除成员',
      );
    }

    if (memberUserIds.isEmpty) {
      return RemoveMembersBatchResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: '请选择要移除的成员',
      );
    }

    if (memberUserIds.length > 100) {
      return RemoveMembersBatchResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: '一次最多移除 100 个成员',
      );
    }

    try {
      imLog('批量移除成员: $roomBareJid, 数量: ${memberUserIds.length}', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return RemoveMembersBatchResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // API: DELETE /api/v2/im/conversations/:id/members/batch
      // body: { userIds: [int] }
      final response = await _dio.delete(
        '$_basePath/$conversationId/members/batch',
        data: {
          'userIds': memberUserIds,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'message') ?? 'Unknown error';
        return RemoveMembersBatchResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLog('批量移除成员成功: ${memberUserIds.length} 人', tag: _tag);
      return RemoveMembersBatchResult.success();
    } on DioException catch (e) {
      imLogError('批量移除成员失败: ${e.message}', tag: _tag);
      return RemoveMembersBatchResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('批量移除成员失败: $e', tag: _tag);
      return RemoveMembersBatchResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  /// 设置成员角色
  ///
  /// **注意**:
  /// - hybridClassId 模式：服务器不支持
  /// - apiIncremental 模式：角色由业务系统管理，此 API 暂不使用
  @override
  Future<SetMemberRoleResult> setMemberRole({
    required String roomBareJid,
    required String memberJid,
    int? memberUserId,
    required GroupMemberRole role,
  }) async {
    // hybridClassId 模式下服务器不支持
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('setMemberRole: hybridClassId 模式不支持设置成员角色', tag: _tag);
      return SetMemberRoleResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持设置成员角色',
      );
    }

    // apiIncremental 模式下，角色由业务系统管理，此 API 暂不使用
    imLogWarn('setMemberRole: apiIncremental 模式下暂不使用，角色由业务系统管理', tag: _tag);

    try {
      imLog('设置成员角色: $roomBareJid, 成员: $memberJid, uid: $memberUserId, 角色: $role', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return SetMemberRoleResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // 优先使用传入的 memberUserId，否则从本地数据库查询
      final userId = memberUserId ?? await _getMemberUserId(roomBareJid, memberJid);
      if (userId == null) {
        return SetMemberRoleResult.failure(
          errorCode: GroupOperationErrorCodes.unknown,
          errorMessage: '无法获取成员信息，请刷新成员列表后重试',
        );
      }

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
    int? newOwnerUserId,
  }) async {
    // hybridClassId 模式下服务器不支持转让群主
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('transferOwner: hybridClassId 模式不支持转让群主', tag: _tag);
      return TransferOwnerResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持转让群主',
      );
    }

    try {
      imLog('转让群主: $roomBareJid -> $newOwnerJid, uid: $newOwnerUserId', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // 优先使用传入的 newOwnerUserId，否则从本地数据库查询
      final userId = newOwnerUserId ?? await _getMemberUserId(roomBareJid, newOwnerJid);
      if (userId == null) {
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.unknown,
          errorMessage: '无法获取成员信息，请刷新成员列表后重试',
        );
      }
      // API: PUT /api/v2/im/conversations/:id/transfer
      // body: { newOwnerUserId: int }
      final response = await _dio.put(
        '$_basePath/$conversationId/transfer',
        data: {
          'newOwnerUserId': userId,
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
    // hybridClassId 模式下服务器不支持修改群设置
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('updateGroupName: hybridClassId 模式不支持修改群名称', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持修改群名称',
      );
    }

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
    // hybridClassId 模式下服务器不支持修改群设置
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('setAnnouncement: hybridClassId 模式不支持设置群公告', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持设置群公告',
      );
    }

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
  Future<SendAnnouncementResult> sendAnnouncement({
    required String roomBareJid,
    required String title,
    required String content,
  }) async {
    // hybridClassId 模式下服务器不支持发送群公告
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('sendAnnouncement: hybridClassId 模式不支持发送群公告', tag: _tag);
      return SendAnnouncementResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持发送群公告',
      );
    }

    try {
      imLog('发送群公告: $roomBareJid, title: $title', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return SendAnnouncementResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // API: POST /api/v2/im/conversations/:id/announcement
      final response = await _dio.post(
        '$_basePath/$conversationId/announcement',
        data: {
          'title': title,
          'content': content,
        },
      );

      final data = SafeJsonParser.asMap(response.data);
      final code = SafeJsonParser.getInt(data, 'code');

      if (code != 0) {
        final message = SafeJsonParser.getString(data, 'msg') ?? 'Unknown error';
        return SendAnnouncementResult.failure(
          errorCode: GroupOperationErrorCodes.apiError,
          errorMessage: message,
        );
      }

      imLogSuccess('发送群公告成功', tag: _tag);
      return SendAnnouncementResult.success();
    } on DioException catch (e) {
      imLogError('发送群公告失败: ${e.message}', tag: _tag);
      return SendAnnouncementResult.failure(
        errorCode: _mapDioErrorCode(e),
        errorMessage: e.message ?? 'Network error',
      );
    } catch (e) {
      imLogError('发送群公告失败: $e', tag: _tag);
      return SendAnnouncementResult.failure(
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
    // hybridClassId 模式下服务器不支持修改群设置
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('setMuteAll: hybridClassId 模式不支持设置全员禁言', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持设置全员禁言',
      );
    }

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
    int? memberUserId,
    required bool muted,
    int? duration,
  }) async {
    // hybridClassId 模式下服务器不支持修改群设置
    if (_dataSourceMode == DataSourceMode.hybridClassId) {
      imLogWarn('muteMember: hybridClassId 模式不支持禁言成员', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.modeNotSupported,
        errorMessage: '当前环境不支持禁言成员',
      );
    }

    try {
      imLog('禁言成员: $roomBareJid, 成员: $memberJid, uid: $memberUserId, muted: $muted', tag: _tag);

      final conversationId = await _getConversationIdByJid(roomBareJid);
      if (conversationId == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // 优先使用传入的 memberUserId，否则从本地数据库查询
      final userId = memberUserId ?? await _getMemberUserId(roomBareJid, memberJid);
      if (userId == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.unknown,
          errorMessage: '无法获取成员信息，请刷新成员列表后重试',
        );
      }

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
  /// 优先从本地数据库查询，避免每次都请求 API
  Future<String?> _getConversationIdByJid(String roomBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);

    // 1. 优先从本地数据库查询
    if (_apiGroupsDao != null) {
      final group = await _apiGroupsDao.getGroup(normalizedJid);
      if (group?.conversationId != null) {
        imLog('从本地获取 conversationId: ${group!.conversationId}', tag: _tag);
        return group.conversationId.toString();
      }
    }

    // 2. 本地不存在，从 API 获取
    try {
      imLog('本地无 conversationId，从 API 获取: $normalizedJid', tag: _tag);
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

  /// 从本地数据库获取成员的数字 userId
  ///
  /// API 需要数字 userId，而不是 JID localpart
  /// 从 ApiGroupMembers 表查询成员的 uid 字段
  ///
  /// [roomBareJid] 群组 JID
  /// [memberJid] 成员 JID
  /// 返回数字 userId，失败返回 null
  Future<int?> _getMemberUserId(String roomBareJid, String memberJid) async {
    if (_apiGroupMembersDao == null) {
      imLogWarn('ApiGroupMembersDao 未初始化，无法获取成员 uid', tag: _tag);
      return null;
    }

    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final normalizedMemberJid = JidHelper.normalizeBareJid(memberJid);

    final member = await _apiGroupMembersDao.getMember(normalizedRoomJid, normalizedMemberJid);
    final uid = member?.uid;

    imLog('获取成员 uid: $uid (memberJid: $normalizedMemberJid)', tag: _tag);
    return uid;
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

  /// 转换 API 错误消息为用户友好的提示
  ///
  /// 服务器可能返回技术性错误信息（如 SQL 错误），需要转换为用户可理解的消息
  String _friendlyErrorMessage(String? rawMessage) {
    if (rawMessage == null || rawMessage.isEmpty) {
      return '操作失败，请稍后重试';
    }

    // Duplicate entry 错误 - 成员已存在
    if (rawMessage.contains('Duplicate entry') &&
        rawMessage.contains('conversation_member')) {
      return '该成员已在群内';
    }

    // 其他 SQL 错误
    if (rawMessage.contains('Error') && rawMessage.contains('(')) {
      // 尝试提取有意义的部分
      if (rawMessage.contains('Duplicate')) {
        return '数据已存在，操作已取消';
      }
      return '服务器处理失败，请稍后重试';
    }

    // 直接返回原始消息（如果是中文或已友好的消息）
    return rawMessage;
  }

  // ===========================================================================
  // 本地数据清理
  // ===========================================================================

  /// 清理本地群组数据（解散群/退出群后调用）
  ///
  /// 删除：
  /// - ApiGroups 表中的群组记录
  /// - ApiGroupMembers 表中的所有成员记录
  /// - Conversations 表中的会话记录
  Future<void> _cleanupLocalGroupData(String roomBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    imLog('清理本地群组数据: $normalizedJid', tag: _tag);

    try {
      // 1. 删除群成员记录
      if (_apiGroupMembersDao != null) {
        await _apiGroupMembersDao.deleteAllMembers(normalizedJid);
        imLog('✓ 已删除群成员记录', tag: _tag);
      }

      // 2. 删除群组记录
      if (_apiGroupsDao != null) {
        await _apiGroupsDao.deleteGroup(normalizedJid);
        imLog('✓ 已删除群组记录', tag: _tag);
      }

      // 3. 删除会话记录
      if (_conversationsDao != null) {
        await _conversationsDao.deleteConversation(normalizedJid);
        imLog('✓ 已删除会话记录', tag: _tag);
      }

      imLogSuccess('本地群组数据清理完成: $normalizedJid', tag: _tag);
    } catch (e) {
      // 本地清理失败不影响 API 操作结果，仅记录日志
      imLogError('本地群组数据清理失败: $e', tag: _tag);
    }
  }
}
