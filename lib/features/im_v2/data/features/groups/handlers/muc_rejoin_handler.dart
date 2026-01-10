/// MUC 重入处理器
///
/// MAM 完整性同步系统 - 群聊重入场景处理
///
/// 职责：
/// - 监听自己加入群聊的事件
/// - 调用 MamManager.onRejoinedRoom 重置同步起点
///
/// 场景：
/// - 被踢后重新加入群聊
/// - 首次加入新群聊（安全处理，相当于设置同步起点）
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/data/features/sync/mam/mam_manager.dart';

/// MUC 重入处理器
///
/// 监听 GroupEventReceived(memberJoined) 事件
/// 检测是否为当前用户加入群聊，若是则调用 onRejoinedRoom
class MucRejoinHandler {
  final EventBus _eventBus;
  final MamManager _mamManager;

  StreamSubscription<IMEvent>? _subscription;

  MucRejoinHandler({
    required EventBus eventBus,
    required MamManager mamManager,
  })  : _eventBus = eventBus,
        _mamManager = mamManager;

  /// 启动处理器
  void start() {
    _subscription = _eventBus.on<GroupEventReceived>().listen(_handleGroupEvent);
    imLogSuccess('已启动', tag: 'MucRejoinHandler');
  }

  /// 处理群聊事件
  void _handleGroupEvent(GroupEventReceived event) {
    // 只处理 memberJoined 事件
    if (event.groupEventType != GroupEventType.memberJoined) {
      return;
    }

    // 检查是否是当前用户加入（通过 isSelfPresence 标记）
    final isSelfPresence = event.data['isSelfPresence'] as bool? ?? false;

    if (isSelfPresence) {
      imLog('检测到自己加入群聊 - ${event.roomBareJid}', tag: 'MucRejoinHandler');
      _handleSelfJoined(event.roomBareJid);
    }
  }

  /// 处理自己加入群聊
  Future<void> _handleSelfJoined(String roomJid) async {
    try {
      final roomBareJid = JidHelper.normalizeBareJid(roomJid);
      await _mamManager.onRejoinedRoom(roomBareJid);
      imLogSuccess('已重置群聊同步起点 - $roomBareJid', tag: 'MucRejoinHandler');
    } catch (e) {
      imLogError('重置同步起点失败', tag: 'MucRejoinHandler', error: e);
    }
  }

  /// 停止处理器
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
  }
}
