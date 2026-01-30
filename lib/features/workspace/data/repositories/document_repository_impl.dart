import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/error/codes/server_error_codes.dart';
import '../../domain/entities/document.dart';
import '../../domain/repositories/document_repository.dart';

/// 资料中心 Repository 实现
///
/// 对应 API: GET /api/v2/documents
class DocumentRepositoryImpl implements DocumentRepository {
  DocumentRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<DocumentListResponse> getDocuments({
    int? parentId,
    int page = 1,
    int pageSize = 20,
  }) async {
    debugPrint('🔍 [DocumentRepo] getDocuments 请求: parentId=$parentId, page=$page, pageSize=$pageSize');

    final queryParams = <String, dynamic>{
      'page': page,
      'pageSize': pageSize,
      if (parentId != null) 'parentId': parentId,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v2/documents',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('获取资料列表失败：服务器无响应');
    }

    debugPrint('🔍 [DocumentRepo] getDocuments 响应: ${response.data}');

    final code = response.data!['code'] as int?;
    final msg = response.data!['msg'] as String? ?? '';

    if (code != 0) {
      throw Exception(ServerErrorMessages.getMessage(code ?? 0, msg, '获取资料列表失败'));
    }

    final data = response.data!['data'] as Map<String, dynamic>?;
    if (data == null) {
      return const DocumentListResponse(
        items: [],
        total: 0,
        page: 1,
        pageSize: 20,
      );
    }

    final list = data['list'] as List<dynamic>? ?? [];
    final total = data['total'] as int? ?? 0;

    return DocumentListResponse(
      items: list
          .map((e) => Document.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: total,
      page: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<Document> getDocumentDetail(int id) async {
    debugPrint('🔍 [DocumentRepo] getDocumentDetail 请求: id=$id');

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v2/documents/$id',
    );

    if (response.data == null) {
      throw Exception('获取资料详情失败：服务器无响应');
    }

    debugPrint('🔍 [DocumentRepo] getDocumentDetail 响应: ${response.data}');

    final code = response.data!['code'] as int?;
    final msg = response.data!['msg'] as String? ?? '';

    if (code != 0) {
      throw Exception(ServerErrorMessages.getMessage(code ?? 0, msg, '获取资料详情失败'));
    }

    final data = response.data!['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw Exception('获取资料详情失败：数据为空');
    }

    return Document.fromJson(data);
  }

  @override
  Future<String> getDownloadUrl(int id) async {
    debugPrint('🔍 [DocumentRepo] getDownloadUrl 请求: id=$id');

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v2/documents/$id/download-url',
    );

    if (response.data == null) {
      throw Exception('获取下载链接失败：服务器无响应');
    }

    debugPrint('🔍 [DocumentRepo] getDownloadUrl 响应: ${response.data}');

    final code = response.data!['code'] as int?;
    final msg = response.data!['msg'] as String? ?? '';

    if (code != 0) {
      throw Exception(ServerErrorMessages.getMessage(code ?? 0, msg, '获取下载链接失败'));
    }

    final data = response.data!['data'] as Map<String, dynamic>?;
    final url = data?['url'] as String?;

    if (url == null || url.isEmpty) {
      throw Exception('获取下载链接失败：链接为空');
    }

    return url;
  }

  @override
  Future<DocumentListResponse> searchDocuments({
    required String keyword,
    int page = 1,
    int pageSize = 20,
  }) async {
    debugPrint('🔍 [DocumentRepo] searchDocuments 请求: keyword=$keyword, page=$page, pageSize=$pageSize');

    final queryParams = <String, dynamic>{
      'keyword': keyword,
      'page': page,
      'pageSize': pageSize,
    };

    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v2/documents/search',
      queryParameters: queryParams,
    );

    if (response.data == null) {
      throw Exception('搜索资料失败：服务器无响应');
    }

    debugPrint('🔍 [DocumentRepo] searchDocuments 响应: ${response.data}');

    final code = response.data!['code'] as int?;
    final msg = response.data!['msg'] as String? ?? '';

    if (code != 0) {
      throw Exception(ServerErrorMessages.getMessage(code ?? 0, msg, '搜索资料失败'));
    }

    final data = response.data!['data'] as Map<String, dynamic>?;
    if (data == null) {
      return const DocumentListResponse(
        items: [],
        total: 0,
        page: 1,
        pageSize: 20,
      );
    }

    final list = data['list'] as List<dynamic>? ?? [];
    final total = data['total'] as int? ?? 0;

    return DocumentListResponse(
      items: list
          .map((e) => Document.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: total,
      page: page,
      pageSize: pageSize,
    );
  }
}
