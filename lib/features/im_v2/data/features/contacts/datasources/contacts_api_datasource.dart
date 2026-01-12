/// 联系人 API 数据源
///
/// 提供联系人列表的 API 调用接口
///
/// API 端点: GET /api/v1/contacts
/// 参数:
/// - classId: 班级 ID 筛选（可选）
/// - keyword: 名称搜索词（可选）
/// - cursor: 用户 ID 游标，用于分页（可选）
/// - limit: 每页数量（可选）

import '../../../models/contacts_api_model.dart';

/// 联系人 API 数据源接口
abstract class ContactsApiDatasource {
  /// 获取联系人列表
  ///
  /// 参数:
  /// - request: 列表请求（支持 cursor 分页）
  ///
  /// 返回:
  /// - ContactsListResponse: API 响应
  Future<ContactsListResponse> getContacts(ContactsListRequest request);

  /// 搜索联系人
  ///
  /// 复用 /api/v1/contacts 接口，传入 keyword 参数
  ///
  /// 参数:
  /// - request: 搜索请求
  ///
  /// 返回:
  /// - ContactsListResponse: 搜索结果
  Future<ContactsListResponse> searchContacts(ContactsSearchRequest request);
}
