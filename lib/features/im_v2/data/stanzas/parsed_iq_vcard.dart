/// vCard IQ (XEP-0054)
///
/// 用户资料相关的 IQ 类型
part of 'parsed_xmpp_stanza.dart';

// =============================================================================
// XEP-0054: vcard-temp
// =============================================================================

/// vCard 查询（用户资料）
///
/// 包含用户的详细信息（姓名、邮箱、电话、头像等）
class ParsedVCardIQ extends ParsedIQ {
  /// 全名
  final String? fullName;

  /// 姓
  final String? familyName;

  /// 名
  final String? givenName;

  /// 昵称
  final String? nickname;

  /// 邮箱地址
  final String? email;

  /// 电话号码
  final String? phone;

  /// 个人主页
  final String? url;

  /// 头像照片（Base64 编码）
  final String? photoData;

  /// 头像 MIME 类型
  final String? photoType;

  /// 组织/公司
  final String? organization;

  /// 职位
  final String? title;

  /// 角色
  final String? role;

  /// 生日
  final String? birthday;

  /// 地址
  final Map<String, String>? address;

  const ParsedVCardIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    this.fullName,
    this.familyName,
    this.givenName,
    this.nickname,
    this.email,
    this.phone,
    this.url,
    this.photoData,
    this.photoType,
    this.organization,
    this.title,
    this.role,
    this.birthday,
    this.address,
  });

  /// 是否有头像
  bool get hasPhoto => photoData != null && photoType != null;

  @override
  String toString() => 'ParsedVCardIQ(fullName: $fullName, nickname: $nickname)';
}
