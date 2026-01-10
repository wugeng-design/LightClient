import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../infrastructure/database/app_database.dart'
    show VCard, VCardsCompanion;
import '../../../infrastructure/database/daos/vcards_dao.dart';
import '../../conversations/datasources/data_source_mode.dart';
import 'user_info_data_source.dart';
import 'user_info_dto.dart';

/// XMPP 用户信息数据源
///
/// 纯 XMPP 模式：仅使用 VCards 表获取用户信息
///
/// 数据来源：
/// - VCards 表（XMPP vCard 数据）
///
/// 显示名称优先级：
/// - VCards.nickname > VCards.fullName
///
/// 适用场景：
/// - xmpp 数据源模式
/// - 业务 API 不可用时的降级方案
class XmppUserInfoSource implements UserInfoDataSource {
  XmppUserInfoSource({
    required VCardsDao vCardsDao,
  }) : _vCardsDao = vCardsDao;

  final VCardsDao _vCardsDao;

  static const String _tag = 'XmppUserInfoSource';

  @override
  DataSourceMode get mode => DataSourceMode.xmpp;

  // ===========================================================================
  // 单条查询
  // ===========================================================================

  @override
  Future<UserInfoDto?> getUserInfo(String bareJid) async {
    final vcard = await _vCardsDao.getByBareJid(bareJid);
    if (vcard == null) {
      return null;
    }
    return _fromVCard(vcard);
  }

  @override
  Stream<UserInfoDto?> watchUserInfo(String bareJid) {
    return _vCardsDao.watchByBareJid(bareJid).map((vcard) {
      if (vcard == null) return null;
      return _fromVCard(vcard);
    });
  }

  // ===========================================================================
  // 批量查询
  // ===========================================================================

  @override
  Future<Map<String, UserInfoDto>> getUserInfoBatch(List<String> bareJids) async {
    if (bareJids.isEmpty) return {};

    final vcards = await _vCardsDao.getByJids(bareJids);
    final result = <String, UserInfoDto>{};

    for (final entry in vcards.entries) {
      result[entry.key] = _fromVCard(entry.value);
    }

    return result;
  }

  // ===========================================================================
  // 数据更新
  // ===========================================================================

  @override
  Future<void> saveUserInfo(UserInfoDto userInfo) async {
    await _vCardsDao.upsert(VCardsCompanion(
      bareJid: Value(userInfo.bareJid),
      nickname: Value(userInfo.displayName),
      avatar: Value(userInfo.avatarUrl),
    ));
    imLog('保存 VCard: ${userInfo.bareJid}', tag: _tag);
  }

  @override
  Future<void> saveUserInfoBatch(List<UserInfoDto> users) async {
    if (users.isEmpty) return;

    final vcards = users.map((u) => VCardsCompanion(
      bareJid: Value(u.bareJid),
      nickname: Value(u.displayName),
      avatar: Value(u.avatarUrl),
    )).toList();

    await _vCardsDao.batchUpsert(vcards);
    imLog('批量保存 ${users.length} 个 VCard', tag: _tag);
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // VCardsDao 由 Provider 管理，无需手动释放
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 从 VCard 转换为 UserInfoDto
  UserInfoDto _fromVCard(VCard vcard) {
    return UserInfoDto(
      bareJid: vcard.bareJid,
      userId: null, // XMPP 模式无业务 ID
      displayName: vcard.nickname ?? vcard.fullName,
      avatarUrl: vcard.avatar,
      phone: null, // XMPP vCard 不包含手机号
      role: null, // XMPP 模式无业务角色
      gender: null, // XMPP vCard 不包含性别
    );
  }
}
