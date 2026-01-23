/// MUC 房间状态处理器
///
/// 监听群聊加入/离开事件，协调 MAM 同步。
///
/// 职责：
/// - 监听 GroupEventReceived(memberJoined) + isSelfPresence
/// - 调用 MamManager.onRoomJoined 触发待处理 MAM 并重置同步状态
/// - 监听 memberLeft/memberKicked 事件更新房间状态
///
/// 场景：
/// - 首次加入群聊 → 触发 MAM 历史拉取
/// - 被踢后重新加入 → 重置同步起点
/// - 离开/被踢 → 清理房间状态
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/data/features/sync/mam/mam_manager.dart';
import 'package:arise_edx/features/im_v2/data/features/groups/room_join_state_tracker.dart';

/// MUC 房间状态处理器
///
/// 监听 GroupEventReceived 事件，协调房间状态和 MAM 同步
class MucRejoinHandler {
  final EventBus _eventBus;
  final MamManager _mamManager;
  final RoomJoinStateTracker _roomStateTracker;

  StreamSubscription<IMEvent>? _subscription;

  static const String _tag = 'MucRejoinHandler';

  MucRejoinHandler({
    required EventBus eventBus,
    required MamManager mamManager,
    required RoomJoinStateTracker roomStateTracker,
  })  : _eventBus = eventBus,
        _mamManager = mamManager,
        _roomStateTracker = roomStateTracker;

  /// 启动处理器
  void start() {
    _subscription = _eventBus.on<GroupEventReceived>().listen(_handleGroupEvent);
    imLogSuccess('已启动', tag: _tag);
  }

  /// 处理群聊事件
  void _handleGroupEvent(GroupEventReceived event) {
    imLog(
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
      '📨 收到 GroupEventReceived\n'
      '   roomBareJid: ${event.roomBareJid}\n'
      '   eventType: ${event.groupEventType}\n'
      '   data: ${event.data}\n'
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━',
      tag: _tag,
    );

    // 检查是否是当前用户的 presence（通过 isSelfPresence 标记）
    final isSelfPresence = event.data['isSelfPresence'] as bool? ?? false;
    imLog('   isSelfPresence: $isSelfPresence', tag: _tag);

    if (!isSelfPresence) {
      imLog('   → 不是自己的 presence，跳过', tag: _tag);
      return;
    }

    final roomBareJid = JidHelper.normalizeBareJid(event.roomBareJid);

    switch (event.groupEventType) {
      case GroupEventType.memberJoined:
        // 自己加入群聊
        imLog('   → 检测到自己加入群聊，调用 _handleSelfJoined', tag: _tag);
        _handleSelfJoined(roomBareJid);
        break;

      case GroupEventType.memberLeft:
      case GroupEventType.memberKicked:
        // 自己离开/被踢
        imLog('   → 检测到自己离开/被踢，调用 _handleSelfLeft', tag: _tag);
        _handleSelfLeft(roomBareJid);
        break;

      default:
        // 其他事件不处理
        imLog('   → 其他事件类型，跳过', tag: _tag);
        break;
    }
  }

  /// 处理自己加入群聊
  Future<void> _handleSelfJoined(String roomBareJid) async {
    imLog(
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
      '✅ _handleSelfJoined 开始\n'
      '   roomBareJid: $roomBareJid\n'
      '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━',
      tag: _tag,
    );

    try {
      // 通知 MamManager（内部会标记状态 + 处理待处理队列 + 重置同步元数据）
      imLog('   → 调用 _mamManager.onRoomJoined...', tag: _tag);
      await _mamManager.onRoomJoined(roomBareJid);
      imLogSuccess('   → 已处理群聊加入 - $roomBareJid', tag: _tag);
    } catch (e, stack) {
      imLogError('处理群聊加入失败', tag: _tag, error: e, stackTrace: stack);
    }
  }

  /// 处理自己离开/被踢
  void _handleSelfLeft(String roomBareJid) {
    imLog('🚪 检测到自己离开群聊 - $roomBareJid', tag: _tag);

    // 更新房间状态
    _roomStateTracker.markRoomLeft(roomBareJid);

    // 移除待处理的 MAM 请求（如果有）
    _mamManager.removePendingMucMam(roomBareJid);
  }

  /// 停止处理器
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    imLog('已停止', tag: _tag);
  }
}
