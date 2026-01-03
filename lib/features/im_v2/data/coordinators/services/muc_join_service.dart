/// MUC 加入服务
///
/// 职责：
/// - 加入群聊房间
/// - 等待服务器确认（self-presence）
/// - 并发控制和错误处理
///
/// 从 DataSyncCoordinator._joinBookmarkedRooms()/_joinSingleRoom() 提取
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/database/app_database.dart'
    show Group;
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import '../send_coordinator.dart';
import 'sync_service.dart';

/// MUC 加入服务
class MucJoinService implements SyncService {
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;

  /// 默认并发数
  static const _defaultConcurrent = 5;

  /// 加入超时时间
  static const _joinTimeout = Duration(seconds: 5);

  /// 批次间延迟
  static const _batchDelay = Duration(milliseconds: 50);

  MucJoinService({
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
  })  : _sendCoordinator = sendCoordinator,
        _eventBus = eventBus;

  @override
  String get name => 'MucJoin';

  @override
  Future<bool> sync(CancellationToken token) async {
    // MucJoinService 通常不单独作为 sync 服务使用
    // 而是被 DataSyncCoordinator 调用 joinGroups
    return true;
  }

  /// 加入多个群聊
  ///
  /// [groups] 要加入的群组列表
  /// [nickname] 加入时使用的昵称
  /// [concurrent] 并发数
  /// [token] 取消令牌
  ///
  /// 返回加入结果统计
  Future<MucJoinResult> joinGroups(
    List<Group> groups,
    String nickname,
    CancellationToken token, {
    int concurrent = _defaultConcurrent,
  }) async {
    if (groups.isEmpty) {
      imLog('🚪 没有需要加入的群聊', tag: 'MucJoin');
      return const MucJoinResult(successCount: 0, failCount: 0);
    }

    imLogInfo('🚪 准备加入 ${groups.length} 个群聊, nickname=$nickname',
        tag: 'MucJoin');

    var successCount = 0;
    var failCount = 0;

    for (var i = 0; i < groups.length; i += concurrent) {
      // 每批次前检查是否已取消
      if (token.isCancelled) {
        imLog('同步已取消，中断加入群聊流程', tag: 'MucJoin');
        break;
      }

      final batch = groups.skip(i).take(concurrent).toList();
      final results = await Future.wait(
        batch.map((group) => joinSingleRoom(
              group.roomBareJid,
              group.xmppName,
              nickname,
              token,
            )),
      );

      // 统计结果
      for (final success in results) {
        if (success) {
          successCount++;
        } else {
          failCount++;
        }
      }

      // 批次间短暂延迟，避免服务器限流
      if (i + concurrent < groups.length && !token.isCancelled) {
        await Future.delayed(_batchDelay);
      }
    }

    imLog('🚪 群聊加入统计: 成功=$successCount, 超时/失败=$failCount',
        tag: 'MucJoin');

    return MucJoinResult(successCount: successCount, failCount: failCount);
  }

  /// 加入单个群聊房间并等待服务器确认
  ///
  /// 使用事件驱动等待 self-presence 确认加入成功
  Future<bool> joinSingleRoom(
    String roomBareJid,
    String name,
    String nickname,
    CancellationToken token,
  ) async {
    if (token.isCancelled) {
      return false;
    }

    imLog('🚪 正在加入群聊: $name ($roomBareJid) as $nickname', tag: 'MucJoin');

    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final completer = Completer<bool>();
    StreamSubscription<GroupEventReceived>? subscription;

    try {
      // 订阅 GroupEventReceived 事件，等待 self-presence
      subscription = _eventBus.on<GroupEventReceived>().listen((event) {
        if (event.groupEventType == GroupEventType.memberJoined &&
            JidHelper.equalsBareJid(event.roomBareJid, normalizedRoomJid) &&
            event.data['isSelfPresence'] == true) {
          if (!completer.isCompleted) {
            completer.complete(true);
          }
        }
      });

      // 发送加入请求
      await _sendCoordinator.joinRoom(
        roomBareJid,
        nickname,
        maxHistoryStanzas: 0, // 不请求历史，MAM 同步会单独处理
      );

      // 等待确认或超时
      final success = await completer.future.timeout(
        _joinTimeout,
        onTimeout: () {
          imLogWarn('⏱️ 加入群聊超时 ($roomBareJid)，继续执行', tag: 'MucJoin');
          return false;
        },
      );

      if (success) {
        imLogSuccess('✅ 已确认加入群聊: $name ($roomBareJid)', tag: 'MucJoin');
      }
      return success;
    } catch (e) {
      imLogWarn('❌ 加入群聊失败 ($roomBareJid): $e', tag: 'MucJoin');
      if (!completer.isCompleted) {
        completer.complete(false);
      }
      return false;
    } finally {
      await subscription?.cancel();
    }
  }

  @override
  void dispose() {
    // 无需清理
  }
}

/// MUC 加入结果
class MucJoinResult {
  final int successCount;
  final int failCount;

  const MucJoinResult({
    required this.successCount,
    required this.failCount,
  });

  int get total => successCount + failCount;
  bool get allSucceeded => failCount == 0;
}
