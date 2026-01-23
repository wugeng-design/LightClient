/// 房间加入状态追踪器
///
/// 追踪当前会话中已成功加入的 MUC 房间。
///
/// XMPP MUC 特性：
/// - 房间成员身份是会话级别的
/// - 断开连接 = 自动离开所有群
/// - 重新连接 = 需要重新发送 presence 加入
///
/// 使用场景：
/// - MAM 请求前检查群是否已加入（避免 forbidden 错误）
/// - 群加入成功后标记状态
/// - 连接断开时重置所有状态
library;

import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';

/// 房间加入状态追踪器
///
/// 仅追踪 **本次会话** 已确认加入的房间（收到 self-presence）
class RoomJoinStateTracker {
  /// 已加入的房间 JID 集合（本次会话内）
  final Set<String> _joinedRooms = {};

  /// 日志标签
  static const String _tag = 'RoomJoinState';

  /// 检查房间是否已加入
  ///
  /// [roomBareJid] 群 JID（会自动规范化）
  /// 返回 true 表示本次会话已收到该群的 self-presence
  bool isRoomJoined(String roomBareJid) {
    final normalized = JidHelper.normalizeBareJid(roomBareJid);
    final isJoined = _joinedRooms.contains(normalized);
    imLog(
      '🔍 isRoomJoined: $normalized → $isJoined (已加入 ${_joinedRooms.length} 个房间)',
      tag: _tag,
    );
    return isJoined;
  }

  /// 标记房间已加入
  ///
  /// 在收到 GroupEventReceived(memberJoined, isSelfPresence: true) 时调用
  void markRoomJoined(String roomBareJid) {
    final normalized = JidHelper.normalizeBareJid(roomBareJid);
    if (_joinedRooms.add(normalized)) {
      imLog('✅ 标记房间已加入: $normalized (当前 ${_joinedRooms.length} 个)',
          tag: _tag);
    }
  }

  /// 标记房间已离开
  ///
  /// 在收到 GroupEventReceived(memberLeft/memberKicked, isSelfPresence: true) 时调用
  void markRoomLeft(String roomBareJid) {
    final normalized = JidHelper.normalizeBareJid(roomBareJid);
    if (_joinedRooms.remove(normalized)) {
      imLog('🚪 标记房间已离开: $normalized (剩余 ${_joinedRooms.length} 个)',
          tag: _tag);
    }
  }

  /// 批量标记房间已加入
  ///
  /// 用于批量加入群聊后的状态更新
  void markRoomsJoined(Iterable<String> roomBareJids) {
    for (final jid in roomBareJids) {
      markRoomJoined(jid);
    }
  }

  /// 获取已加入房间数量
  int get joinedRoomCount => _joinedRooms.length;

  /// 获取已加入房间列表（只读）
  Set<String> get joinedRooms => Set.unmodifiable(_joinedRooms);

  /// 重置状态
  ///
  /// 在连接断开时调用，清除所有已加入状态
  void reset() {
    final count = _joinedRooms.length;
    _joinedRooms.clear();
    if (count > 0) {
      imLog('🔄 重置房间状态（清除 $count 个）', tag: _tag);
    }
  }
}
