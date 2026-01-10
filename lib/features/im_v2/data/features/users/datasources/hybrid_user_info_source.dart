import 'dart:async';

import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../infrastructure/database/app_database.dart'
    show ApiUser, ApiUsersCompanion, VCard, VCardsCompanion;
import '../../../infrastructure/database/daos/api_users_dao.dart';
import '../../../infrastructure/database/daos/vcards_dao.dart';
import '../../conversations/datasources/data_source_mode.dart';
import 'user_info_data_source.dart';
import 'user_info_dto.dart';

/// 混合用户信息数据源
///
/// ClassId + XMPP 混合模式：ApiUsers 优先，VCards 兜底
///
/// 数据来源（优先级）：
/// 1. ApiUsers 表（业务 API 数据）
/// 2. VCards 表（XMPP vCard 数据）兜底
///
/// 显示名称优先级：
/// - ApiUsers.name > VCards.nickname > VCards.fullName
///
/// 适用场景：
/// - hybridClassId 数据源模式（当前默认）
/// - 需要业务数据但也保留 XMPP 兜底能力的场景
class HybridUserInfoSource implements UserInfoDataSource {
  HybridUserInfoSource({
    required ApiUsersDao apiUsersDao,
    required VCardsDao vCardsDao,
  })  : _apiUsersDao = apiUsersDao,
        _vCardsDao = vCardsDao;

  final ApiUsersDao _apiUsersDao;
  final VCardsDao _vCardsDao;

  static const String _tag = 'HybridUserInfoSource';

  @override
  DataSourceMode get mode => DataSourceMode.hybridClassId;

  // ===========================================================================
  // 单条查询
  // ===========================================================================

  @override
  Future<UserInfoDto?> getUserInfo(String bareJid) async {
    // 1. 先查 ApiUsers
    final apiUser = await _apiUsersDao.getByBareJid(bareJid);
    if (apiUser != null) {
      return _fromApiUser(apiUser);
    }

    // 2. ApiUsers 未命中，查 VCards 兜底
    final vcard = await _vCardsDao.getByBareJid(bareJid);
    if (vcard != null) {
      return _fromVCard(vcard);
    }

    return null;
  }

  @override
  Stream<UserInfoDto?> watchUserInfo(String bareJid) {
    // 合并两个数据流：ApiUsers 优先，VCards 兜底
    // 使用 StreamController 手动合并，避免依赖 rxdart
    late StreamController<UserInfoDto?> controller;
    StreamSubscription<ApiUser?>? apiSub;
    StreamSubscription<VCard?>? vcardSub;

    ApiUser? latestApiUser;
    VCard? latestVCard;

    void emitCombined() {
      UserInfoDto? result;
      // ApiUsers 优先
      if (latestApiUser != null) {
        result = _fromApiUser(latestApiUser!);
      } else if (latestVCard != null) {
        // VCards 兜底
        result = _fromVCard(latestVCard!);
      }
      controller.add(result);
    }

    controller = StreamController<UserInfoDto?>.broadcast(
      onListen: () {
        apiSub = _apiUsersDao.watchByBareJid(bareJid).listen((apiUser) {
          latestApiUser = apiUser;
          emitCombined();
        });
        vcardSub = _vCardsDao.watchByBareJid(bareJid).listen((vcard) {
          latestVCard = vcard;
          emitCombined();
        });
      },
      onCancel: () {
        apiSub?.cancel();
        vcardSub?.cancel();
      },
    );

    return controller.stream;
  }

  // ===========================================================================
  // 批量查询
  // ===========================================================================

  @override
  Future<Map<String, UserInfoDto>> getUserInfoBatch(List<String> bareJids) async {
    if (bareJids.isEmpty) return {};

    final result = <String, UserInfoDto>{};

    // 1. 先批量查 ApiUsers
    final apiUsers = await _apiUsersDao.getByJids(bareJids);
    for (final entry in apiUsers.entries) {
      result[entry.key] = _fromApiUser(entry.value);
    }

    // 2. 找出 ApiUsers 未命中的 JID，查 VCards 兜底
    final missingJids = bareJids.where((jid) => !result.containsKey(jid)).toList();
    if (missingJids.isNotEmpty) {
      final vcards = await _vCardsDao.getByJids(missingJids);
      for (final entry in vcards.entries) {
        result[entry.key] = _fromVCard(entry.value);
      }
    }

    return result;
  }

  // ===========================================================================
  // 数据更新
  // ===========================================================================

  @override
  Future<void> saveUserInfo(UserInfoDto userInfo) async {
    // Hybrid 模式：同时保存到两个表
    // ApiUsers 保存完整业务数据
    await _apiUsersDao.upsert(ApiUsersCompanion(
      bareJid: Value(userInfo.bareJid),
      uid: userInfo.userId != null ? Value(userInfo.userId) : const Value.absent(),
      name: Value(userInfo.displayName),
      avatar: Value(userInfo.avatarUrl),
      role: Value(userInfo.role),
      gender: Value(userInfo.gender),
    ));

    // VCards 保存基础信息（用于降级场景）
    await _vCardsDao.upsert(VCardsCompanion(
      bareJid: Value(userInfo.bareJid),
      nickname: Value(userInfo.displayName),
      avatar: Value(userInfo.avatarUrl),
    ));

    imLog('保存用户信息（ApiUsers + VCards）: ${userInfo.bareJid}', tag: _tag);
  }

  @override
  Future<void> saveUserInfoBatch(List<UserInfoDto> users) async {
    if (users.isEmpty) return;

    // 批量保存到 ApiUsers
    final apiUsers = users.map((u) => ApiUsersCompanion(
      bareJid: Value(u.bareJid),
      uid: u.userId != null ? Value(u.userId) : const Value.absent(),
      name: Value(u.displayName),
      avatar: Value(u.avatarUrl),
      role: Value(u.role),
      gender: Value(u.gender),
    )).toList();
    await _apiUsersDao.batchUpsert(apiUsers);

    // 批量保存到 VCards
    final vcards = users.map((u) => VCardsCompanion(
      bareJid: Value(u.bareJid),
      nickname: Value(u.displayName),
      avatar: Value(u.avatarUrl),
    )).toList();
    await _vCardsDao.batchUpsert(vcards);

    imLog('批量保存 ${users.length} 个用户信息（ApiUsers + VCards）', tag: _tag);
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // DAOs 由 Provider 管理，无需手动释放
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 从 ApiUser 转换为 UserInfoDto
  UserInfoDto _fromApiUser(ApiUser apiUser) {
    return UserInfoDto(
      bareJid: apiUser.bareJid,
      userId: apiUser.uid,
      displayName: apiUser.name,
      avatarUrl: apiUser.avatar,
      phone: null,
      role: apiUser.role,
      gender: apiUser.gender,
    );
  }

  /// 从 VCard 转换为 UserInfoDto
  UserInfoDto _fromVCard(VCard vcard) {
    return UserInfoDto(
      bareJid: vcard.bareJid,
      userId: null, // VCards 无业务 ID
      displayName: vcard.nickname ?? vcard.fullName,
      avatarUrl: vcard.avatar,
      phone: null,
      role: null, // VCards 无业务角色
      gender: null,
    );
  }
}
