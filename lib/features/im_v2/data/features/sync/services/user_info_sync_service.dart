/// 用户信息同步服务
///
/// 职责：
/// - 批量获取单聊用户信息
/// - 管理用户信息缓存
///
/// 从 DataSyncCoordinator._batchEnsureChatUsersInfo() 提取
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/vcards_dao.dart';
import 'sync_service.dart';

/// 用户信息同步服务
class UserInfoSyncService implements SyncService {
  final ConversationsDao _conversationsDao;
  final VCardsDao _vCardsDao;

  /// 批量获取用户信息的回调
  final Future<void> Function(List<String> bareJids)? _batchEnsureUsersInfo;

  UserInfoSyncService({
    required ConversationsDao conversationsDao,
    required VCardsDao vCardsDao,
    Future<void> Function(List<String> bareJids)? batchEnsureUsersInfo,
  })  : _conversationsDao = conversationsDao,
        _vCardsDao = vCardsDao,
        _batchEnsureUsersInfo = batchEnsureUsersInfo;

  @override
  String get name => 'UserInfoSync';

  @override
  Future<bool> sync(CancellationToken token) async {
    try {
      await batchEnsureChatUsersInfo(token);
      return true;
    } catch (e) {
      imLogWarn('用户信息同步失败: $e', tag: 'UserInfoSync');
      return false;
    }
  }

  /// 批量获取单聊用户信息
  ///
  /// 场景：应用首次启动或新增单聊时，批量获取所有单聊对方的用户信息
  Future<void> batchEnsureChatUsersInfo(CancellationToken token) async {
    final batchFetcher = _batchEnsureUsersInfo;
    if (batchFetcher == null) {
      return;
    }

    try {
      token.throwIfCancelled();

      // 获取所有会话
      final conversations = await _conversationsDao.getAllConversations();
      if (conversations.isEmpty) {
        return;
      }

      // 过滤出单聊（非群聊）
      final chatJids = <String>[];
      for (final conv in conversations) {
        final bareJid = conv.bareJid;
        if (!JidHelper.isGroupJid(bareJid)) {
          chatJids.add(bareJid);
        }
      }

      if (chatJids.isEmpty) {
        imLog('✅ 无单聊会话，跳过用户信息同步', tag: 'UserInfoSync');
        return;
      }

      token.throwIfCancelled();

      // 检查缓存，收集缺失的 bareJid
      final missingJids = <String>[];
      for (final bareJid in chatJids) {
        final cached = await _vCardsDao.getByBareJid(bareJid);
        if (cached == null) {
          missingJids.add(bareJid);
        }
      }

      if (missingJids.isEmpty) {
        imLog('✅ 所有单聊用户已在缓存中 (${chatJids.length} 个)',
            tag: 'UserInfoSync');
        return;
      }

      imLog('🔄 批量获取 ${missingJids.length} 个单聊用户信息', tag: 'UserInfoSync');

      // 批量请求用户信息（后台执行）
      batchFetcher(missingJids).then((_) {
        imLogSuccess('✅ 单聊用户信息同步完成 (${missingJids.length} 个)',
            tag: 'UserInfoSync');
      }).catchError((e) {
        imLogWarn('⚠️ 单聊用户信息同步失败: $e', tag: 'UserInfoSync');
      });
    } on CancelledException {
      rethrow;
    } catch (e) {
      imLogWarn('⚠️ 批量获取单聊用户信息失败: $e', tag: 'UserInfoSync');
    }
  }

  @override
  void dispose() {
    // 无需清理
  }
}
