/// HTTP 会话列表 API 数据源
///
/// 通过 HTTP 请求获取会话数据
///
/// API 端点:
/// - GET /api/v2/im/conversations - 获取会话列表
/// - GET /api/v2/im/conversations/by-jid/:roomBareJid - 通过 JID 获取会话
/// - GET /api/v2/im/conversations/:id/members - 获取群成员

import 'package:dio/dio.dart';

import 'package:arise_edx/core/utils/safe_json_parser.dart';
import '../../../../core/logging/im_logger.dart';
import 'conversation_api_datasource.dart';
import 'conversation_dto.dart';
import 'member_dto.dart';

/// HTTP 实现
class ConversationApiDatasourceHttp implements ConversationApiDatasource {
  ConversationApiDatasourceHttp(this._dio);

  final Dio _dio;

  /// API 路径
  static const String _basePath = '/api/v2/im/conversations';
  static const String _byJidPath = '/api/v2/im/conversations/by-jid';

  @override
  Future<ConversationListResponse> getConversations({
    int page = 1,
    int pageSize = 50,
    int? communityId,
  }) async {
    imLog(
      '📡 API: getConversations(page=$page, pageSize=$pageSize, communityId=$communityId)',
      tag: 'ConversationApi',
    );

    try {
      final queryParams = <String, dynamic>{
        'page': page,
        'pageSize': pageSize,
      };
      if (communityId != null) {
        queryParams['communityId'] = communityId;
      }

      final response = await _dio.get(
        _basePath,
        queryParameters: queryParams,
      );

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        imLogWarn('📡 API: Invalid response format', tag: 'ConversationApi');
        return ConversationListResponse.error(
          code: -1,
          message: 'Invalid response format',
        );
      }

      final result = ConversationListResponse.fromJson(data);
      imLog(
        '📡 API: getConversations success, count=${result.data.length}, total=${result.total}',
        tag: 'ConversationApi',
      );
      return result;
    } on DioException catch (e) {
      imLogError(
        '📡 API: getConversations failed: ${e.message}',
        tag: 'ConversationApi',
      );
      return ConversationListResponse.error(
        code: e.response?.statusCode ?? -1,
        message: e.message ?? 'Network error',
      );
    }
  }

  @override
  Future<ConversationDto?> getConversationByJid(String roomBareJid) async {
    imLog('📡 API: getConversationByJid($roomBareJid)',
        tag: 'ConversationApi');

    try {
      final response = await _dio.get(
        '$_byJidPath/$roomBareJid',
      );

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        imLogWarn('📡 API: Invalid response format', tag: 'ConversationApi');
        return null;
      }

      final result = ConversationResponse.fromJson(data);
      if (result.isSuccess && result.data != null) {
        imLog(
          '📡 API: getConversationByJid success, name=${result.data!.name}',
          tag: 'ConversationApi',
        );
        return result.data;
      }

      // 会话不存在是正常情况（如新创建的群聊），降级为 debug
      imLog(
        '📡 API: getConversationByJid: $roomBareJid → 未找到',
        tag: 'ConversationApi',
      );
      return null;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        imLog('📡 API: Conversation not found for jid=$roomBareJid',
            tag: 'ConversationApi');
        return null;
      }
      imLogError(
        '📡 API: getConversationByJid failed: ${e.message}',
        tag: 'ConversationApi',
      );
      return null;
    }
  }

  @override
  Future<MemberSyncResult> getMembers({
    required int conversationId,
    int? version,
    int page = 1,
    int pageSize = 20,
  }) async {
    imLog(
      '📡 API: getMembers(id=$conversationId, version=$version, page=$page)',
      tag: 'ConversationApi',
    );

    try {
      final queryParams = <String, dynamic>{
        'page': page,
        'pageSize': pageSize,
      };
      if (version != null) {
        queryParams['version'] = version;
      }

      final response = await _dio.get(
        '$_basePath/$conversationId/members',
        queryParameters: queryParams,
      );

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        imLogWarn('📡 API: Invalid response format', tag: 'ConversationApi');
        return MemberSyncResult.empty;
      }

      final result = MemberListResponse.fromJson(data);
      if (result.isSuccess) {
        imLog(
          '📡 API: getMembers success, count=${result.data.members.length}, total=${result.data.total}, hasMore=${result.data.hasMore}, version=${result.data.version}',
          tag: 'ConversationApi',
        );
        // 打印成员列表（仅前5个）
        for (var i = 0; i < result.data.members.length && i < 5; i++) {
          final m = result.data.members[i];
          imLog('📡   成员[$i]: ${m.userName} (uid=${m.userId}, jid=${m.bareJid})', tag: 'ConversationApi');
        }
        if (result.data.members.length > 5) {
          imLog('📡   ... 还有 ${result.data.members.length - 5} 个成员', tag: 'ConversationApi');
        }
        return result.data;
      }

      imLogWarn(
        '📡 API: getMembers failed: ${result.message}',
        tag: 'ConversationApi',
      );
      return MemberSyncResult.empty;
    } on DioException catch (e) {
      imLogError(
        '📡 API: getMembers failed: ${e.message}',
        tag: 'ConversationApi',
      );
      return MemberSyncResult.empty;
    }
  }
}
