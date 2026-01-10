/// HTTP 联系人 API 数据源
///
/// 通过 HTTP 请求获取联系人数据
///
/// 功能:
/// - 获取联系人列表（分页）
/// - 搜索联系人
/// - 增量同步联系人
///
/// API 端点:
/// - GET /api/im/contacts - 获取联系人列表
/// - GET /api/im/contacts/search - 搜索联系人

import 'package:dio/dio.dart';

import 'package:arise_edx/core/utils/safe_json_parser.dart';
import '../../../models/contacts_api_model.dart';
import 'contacts_api_datasource.dart';

/// HTTP 实现
class ContactsApiDatasourceHttp implements ContactsApiDatasource {
  ContactsApiDatasourceHttp(this._dio);

  final Dio _dio;

  /// API 路径
  static const String _basePath = '/api/im/contacts';
  static const String _searchPath = '/api/im/contacts/search';
  static const String _classContactsPath = '/api/v1/contacts';

  @override
  Future<ContactsListResponse> getContacts(ContactsSyncRequest request) async {
    try {
      final response = await _dio.get(
        _basePath,
        queryParameters: request.toQueryParams(),
      );

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        return ContactsListResponse(
          code: -1,
          message: 'Invalid response format',
          data: [],
          total: 0,
          hasMore: false,
        );
      }
      return ContactsListResponse.fromJson(data);
    } on DioException catch (e) {
      // 网络错误返回空结果
      return ContactsListResponse(
        code: e.response?.statusCode ?? -1,
        message: e.message ?? 'Network error',
        data: [],
        total: 0,
        hasMore: false,
      );
    }
  }

  @override
  Future<ContactsListResponse> searchContacts(
    ContactsSearchRequest request,
  ) async {
    try {
      final response = await _dio.get(
        _searchPath,
        queryParameters: request.toQueryParams(),
      );

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        return ContactsListResponse(
          code: -1,
          message: 'Invalid response format',
          data: [],
          total: 0,
          hasMore: false,
        );
      }
      return ContactsListResponse.fromJson(data);
    } on DioException catch (e) {
      // 网络错误返回空结果
      return ContactsListResponse(
        code: e.response?.statusCode ?? -1,
        message: e.message ?? 'Network error',
        data: [],
        total: 0,
        hasMore: false,
      );
    }
  }

  @override
  Future<ContactsListResponse> getClassContacts(
    ClassContactsRequest request,
  ) async {
    try {
      final response = await _dio.get(
        _classContactsPath,
        queryParameters: request.toQueryParams(),
      );

      final data = SafeJsonParser.asMap(response.data);
      if (data == null) {
        return ContactsListResponse(
          code: -1,
          message: 'Invalid response format',
          data: [],
          total: 0,
          hasMore: false,
        );
      }
      return ContactsListResponse.fromJson(data);
    } on DioException catch (e) {
      // 网络错误返回空结果
      return ContactsListResponse(
        code: e.response?.statusCode ?? -1,
        message: e.message ?? 'Network error',
        data: [],
        total: 0,
        hasMore: false,
      );
    }
  }
}
