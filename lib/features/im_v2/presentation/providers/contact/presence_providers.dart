/// Presence Providers - 在线状态订阅相关逻辑 (Phase 23)
///
/// v7 更新：使用 RosterDao 替代 ContactsDao 获取订阅状态
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../data/module/send_coordinator.dart';
import '../../../data/infrastructure/database/daos/roster_dao.dart';
import '../../../domain/entities/im_message.dart';
import '../../../domain/usecases/message/send_message_usecase.dart';
import '../conversation/conversation_provider.dart' show rosterDaoProvider;
import '../infrastructure/coordinator_providers.dart';
import '../user/im_permission_provider.dart';
import '../message/message_usecase_providers.dart';

/// EnsurePresenceSubscribed Provider - 确保已订阅对方在线状态
///
/// v7 更新：使用 RosterDao 替代 ContactsDao
final ensurePresenceSubscribedProvider = Provider<EnsurePresenceSubscribed>((ref) {
  final rosterDao = ref.watch(rosterDaoProvider);
  final sendCoordinator = ref.watch(sendCoordinatorProvider);
  final permissionChecker = ref.watch(checkCanSubscribeToPresenceUseCaseProvider);

  return EnsurePresenceSubscribed(
    rosterDao: rosterDao,
    sendCoordinator: sendCoordinator,
    permissionChecker: permissionChecker,
  );
});

/// 确保已订阅对方在线状态
///
/// v7 更新：使用 RosterDao 获取订阅状态
class EnsurePresenceSubscribed {
  final RosterDao _rosterDao;
  final SendCoordinator _sendCoordinator;
  final CheckCanSubscribeToPresenceUseCase _permissionChecker;

  EnsurePresenceSubscribed({
    required RosterDao rosterDao,
    required SendCoordinator sendCoordinator,
    required CheckCanSubscribeToPresenceUseCase permissionChecker,
  })  : _rosterDao = rosterDao,
        _sendCoordinator = sendCoordinator,
        _permissionChecker = permissionChecker;

  /// 确保已订阅目标用户的在线状态
  Future<bool> execute(String targetBareJid) async {
    // 确保 JID 规范化（参数虽名为 bareJid，仍需防御性规范化）
    final normalizedTargetBareJid = JidHelper.normalizeBareJid(targetBareJid);

    // v7: 从 Roster 获取订阅状态
    final roster = await _rosterDao.getByBareJid(normalizedTargetBareJid);
    final subscription = roster?.subscription ?? 'none';

    if (subscription == 'both' || subscription == 'to') {
      imLog('已订阅 $normalizedTargetBareJid ($subscription)', tag: 'PresenceSubscribe');
      return true;
    }

    // 检查权限
    final canSubscribe = await _permissionChecker.canSubscribeTo(normalizedTargetBareJid);
    if (!canSubscribe) {
      imLog('无权限订阅 $normalizedTargetBareJid', tag: 'PresenceSubscribe');
      return false;
    }

    // 发送订阅请求
    imLog('发送订阅请求 → $normalizedTargetBareJid', tag: 'PresenceSubscribe');
    _sendCoordinator.sendRosterSubscribe(normalizedTargetBareJid);
    return true;
  }
}

/// MessageActionsWithSubscribe Provider - 发送消息并自动订阅
final messageActionsWithSubscribeProvider = Provider<MessageActionsWithSubscribe>((ref) {
  final sendMessageUseCase = ref.watch(sendMessageUseCaseProvider);
  final ensureSubscribed = ref.watch(ensurePresenceSubscribedProvider);

  return MessageActionsWithSubscribe(
    sendMessageUseCase: sendMessageUseCase,
    ensureSubscribed: ensureSubscribed,
  );
});

/// 消息操作（含自动订阅）
class MessageActionsWithSubscribe {
  final SendMessageUseCase _sendMessageUseCase;
  final EnsurePresenceSubscribed _ensureSubscribed;

  MessageActionsWithSubscribe({
    required SendMessageUseCase sendMessageUseCase,
    required EnsurePresenceSubscribed ensureSubscribed,
  })  : _sendMessageUseCase = sendMessageUseCase,
        _ensureSubscribed = ensureSubscribed;

  /// 发送消息（自动订阅对方在线状态）
  Future<SendMessageResult> sendMessage(SendMessageRequest request) async {
    if (!request.isGroupChat) {
      _ensureSubscribed.execute(request.toBareJid);
    }
    return _sendMessageUseCase.execute(request);
  }

  /// 重发消息
  Future<SendMessageResult> resendMessage(ImMessage message) async {
    if (message.type != 'groupchat') {
      _ensureSubscribed.execute(message.toJid);
    }
    return _sendMessageUseCase.resendWithMessage(message);
  }
}
