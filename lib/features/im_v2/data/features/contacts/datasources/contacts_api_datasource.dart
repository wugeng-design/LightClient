/// 联系人 API 数据源
///
/// 提供联系人列表的 API 调用接口
///
/// 功能:
/// - 获取联系人列表（分页）
/// - 搜索联系人
/// - 增量同步联系人

import '../../../models/contacts_api_model.dart';

/// 联系人 API 数据源接口
abstract class ContactsApiDatasource {
  /// 获取联系人列表
  ///
  /// 参数:
  /// - request: 同步请求（包含 updatedAfter 用于增量同步）
  ///
  /// 返回:
  /// - ContactsListResponse: API 响应
  Future<ContactsListResponse> getContacts(ContactsSyncRequest request);

  /// 搜索联系人
  ///
  /// 参数:
  /// - request: 搜索请求
  ///
  /// 返回:
  /// - ContactsListResponse: 搜索结果
  Future<ContactsListResponse> searchContacts(ContactsSearchRequest request);

  /// 获取班级成员列表
  ///
  /// 用于群聊页面查看班级成员
  ///
  /// 参数:
  /// - request: 班级成员请求（包含 classId）
  ///
  /// 返回:
  /// - ContactsListResponse: 班级成员列表
  Future<ContactsListResponse> getClassContacts(ClassContactsRequest request);
}
