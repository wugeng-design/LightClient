/// 联系人 API 请求参数
///
/// 用于 /api/v1/contacts 端点

/// 联系人列表请求参数
///
/// API: GET /api/v1/contacts
/// 支持 cursor 分页，可选 classId 筛选和 keyword 搜索
class ContactsListParams {
  const ContactsListParams({
    this.classId,
    this.keyword,
    this.cursor,
    this.limit = 50,
  });

  /// 班级 ID 筛选（可选）
  final int? classId;

  /// 名称搜索词（可选）
  final String? keyword;

  /// 用户 ID 游标，用于分页（可选）
  /// 返回 ID 大于此值的联系人
  final int? cursor;

  /// 每页数量（默认 50）
  final int limit;
}

/// 联系人搜索请求参数
///
/// API: GET /api/v1/contacts?keyword=xxx
/// 复用 /api/v1/contacts 接口，通过 keyword 参数实现搜索
class ContactsSearchParams {
  const ContactsSearchParams({
    required this.keyword,
    this.cursor,
    this.limit = 30,
  });

  /// 搜索关键词
  final String keyword;

  /// 用户 ID 游标，用于分页
  final int? cursor;

  /// 每页数量
  final int limit;
}
