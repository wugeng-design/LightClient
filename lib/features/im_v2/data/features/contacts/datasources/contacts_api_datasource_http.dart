/// HTTP 联系人 API 数据源
///
/// 通过 HTTP 请求获取联系人数据
///
/// 功能:
/// - 获取联系人列表（分页）
/// - 搜索联系人
/// - 按班级筛选联系人
///
/// API 端点:
/// - GET /api/v1/contacts - 获取联系人列表（支持 keyword 搜索、classId 筛选、cursor 分页）

import 'package:dio/dio.dart';

import 'package:arise_edx/core/utils/safe_json_parser.dart';
import '../../../models/contacts_api_model.dart';
import 'contacts_api_datasource.dart';

/// HTTP 实现
class ContactsApiDatasourceHttp implements ContactsApiDatasource {
  ContactsApiDatasourceHttp(this._dio);

  final Dio _dio;

  /// API 路径
  /// 统一使用 /api/v1/contacts，通过参数区分：
  /// - keyword: 搜索关键词
  /// - classId: 班级筛选
  /// - cursor/limit: 分页
  static const String _contactsPath = '/api/v1/contacts';

  @override
  Future<ContactsListResponse> getContacts(ContactsListRequest request) async {
    try {
      final response = await _dio.get(
        _contactsPath,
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
    // 搜索联系人复用 /api/v1/contacts，传入 keyword 参数
    try {
      final response = await _dio.get(
        _contactsPath,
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
