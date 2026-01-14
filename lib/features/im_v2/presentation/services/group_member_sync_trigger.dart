/// 群成员同步触发器
///
/// 当消息中出现未知成员时，自动触发群成员列表同步。
///
/// 设计目标：
/// - 检测到未知成员时，触发该群的成员同步
/// - 带防抖机制：同一群的多个未知成员请求合并为一次同步
/// - 带节流机制：同一群不会频繁同步（30秒内最多一次）
/// - 带重试上限：同一群最多重试 3 次
/// - 已知缺失成员记录：同步成功但成员仍未找到时，记录为"已知缺失"，不再触发同步
///
/// 触发场景：
/// - 新邀请的成员发送消息（其他成员首次看到）
/// - 新邀请的成员被 @提及（还未在成员列表中）
///
/// 使用方式：
/// ```dart
/// // 在 resolveNicknameProvider 中检测到未知成员时调用
/// final trigger = ref.read(groupMemberSyncTriggerProvider);
/// trigger.queueMemberSync(roomBareJid, memberBareJid: memberJid);
/// ```
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/logging/im_logger.dart';
import '../../core/utils/jid_helper.dart';
import '../../data/features/conversations/datasources/data_source_mode.dart';
import '../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, conversationApiDatasourceProvider, apiGroupSyncServiceProvider;
import '../providers/infrastructure/api_data_providers.dart'
    show apiGroupsDaoRequiredProvider, apiGroupMembersDaoRequiredProvider;
import '../providers/conversation/conversation_provider.dart' show apiUsersDaoProvider;

/// 群成员同步触发器 Provider
///
/// 仅在 apiIncremental 模式下启用
final groupMemberSyncTriggerProvider = Provider<GroupMemberSyncTrigger>((ref) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  // 非 apiIncremental 模式不启用
  if (mode != DataSourceMode.apiIncremental) {
    return GroupMemberSyncTrigger.disabled();
  }

  final trigger = GroupMemberSyncTrigger(ref);

  ref.onDispose(() {
    trigger.dispose();
  });

  return trigger;
});

/// 群成员同步触发器
///
/// 提供队列式的群成员同步机制：
/// - 防抖：收到请求后延迟 2 秒执行，期间的新请求会重置计时器
/// - 节流：同一群 30 秒内只同步一次
/// - 重试上限：同一群最多重试 3 次，避免无限重试
/// - 已知缺失成员：同步成功但成员仍不存在，标记为"已知缺失"，不再触发同步
class GroupMemberSyncTrigger {
  GroupMemberSyncTrigger(this._ref) : _enabled = true;

  GroupMemberSyncTrigger.disabled()
      : _ref = null,
        _enabled = false;

  final Ref? _ref;
  final bool _enabled;

  /// 防抖延迟时间（毫秒）
  static const int _debounceDelayMs = 2000;

  /// 节流间隔时间（秒）
  static const int _throttleIntervalSeconds = 30;

  /// 单群最大重试次数
  static const int _maxRetryCount = 3;

  /// 已知缺失成员最大记录数（防止内存泄漏）
  static const int _maxKnownMissingSize = 500;

  /// 待同步的群 JID 队列
  final Set<String> _pendingGroups = {};

  /// 待验证的成员（群 JID → 成员 JID 集合）
  /// 同步完成后检查这些成员是否已存在
  final Map<String, Set<String>> _pendingMembers = {};

  /// 防抖计时器（按群）
  final Map<String, Timer> _debounceTimers = {};

  /// 上次同步时间（按群）
  final Map<String, DateTime> _lastSyncTime = {};

  /// 同步失败次数（按群）
  final Map<String, int> _failureCount = {};

  /// 正在同步中的群
  final Set<String> _syncingGroups = {};

  /// 已知缺失的成员（群 JID → 成员 JID 集合）
  ///
  /// 同步成功后成员仍不存在，表示：
  /// - 用户可能已被删除
  /// - 用户可能从未在该群
  /// - API 返回的数据不完整
  ///
  /// 这些成员不会再触发同步请求
  final Map<String, Set<String>> _knownMissingMembers = {};

  /// 将群加入成员同步队列
  ///
  /// 带防抖和节流机制：
  /// - 同一群的多次调用会合并为一次同步
  /// - 30 秒内不会重复同步同一群
  /// - 同一群最多重试 3 次
  /// - 已知缺失的成员不会触发同步
  ///
  /// [roomBareJid] 群 JID
  /// [memberBareJid] 触发同步的成员 JID（可选，用于追踪已知缺失成员）
  void queueMemberSync(String roomBareJid, {String? memberBareJid}) {
    if (!_enabled || _ref == null) return;

    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final normalizedMemberJid = memberBareJid != null
        ? JidHelper.normalizeBareJid(memberBareJid)
        : null;

    // 检查是否是已知缺失的成员
    if (normalizedMemberJid != null &&
        _isKnownMissingMember(normalizedRoomJid, normalizedMemberJid)) {
      imLog(
        '跳过已知缺失成员: $normalizedMemberJid (群: $normalizedRoomJid)',
        tag: 'GroupMemberSyncTrigger',
      );
      return;
    }

    // 检查节流：30 秒内不重复同步
    if (_isThrottled(normalizedRoomJid)) {
      imLog(
        '群成员同步被节流: $normalizedRoomJid (30秒内已同步)',
        tag: 'GroupMemberSyncTrigger',
      );
      // 即使被节流，也记录待验证成员（下次同步时检查）
      if (normalizedMemberJid != null) {
        _addPendingMember(normalizedRoomJid, normalizedMemberJid);
      }
      return;
    }

    // 检查重试上限
    final failures = _failureCount[normalizedRoomJid] ?? 0;
    if (failures >= _maxRetryCount) {
      imLogWarn(
        '群成员同步已达重试上限: $normalizedRoomJid (失败 $failures 次)',
        tag: 'GroupMemberSyncTrigger',
      );
      return;
    }

    // 检查是否正在同步中
    if (_syncingGroups.contains(normalizedRoomJid)) {
      imLog(
        '群成员同步进行中，记录待验证成员: $normalizedRoomJid',
        tag: 'GroupMemberSyncTrigger',
      );
      // 记录待验证成员（同步完成后检查）
      if (normalizedMemberJid != null) {
        _addPendingMember(normalizedRoomJid, normalizedMemberJid);
      }
      return;
    }

    // 记录待验证成员
    if (normalizedMemberJid != null) {
      _addPendingMember(normalizedRoomJid, normalizedMemberJid);
    }

    // 加入队列
    _pendingGroups.add(normalizedRoomJid);

    // 重置防抖计时器
    _debounceTimers[normalizedRoomJid]?.cancel();
    _debounceTimers[normalizedRoomJid] = Timer(
      const Duration(milliseconds: _debounceDelayMs),
      () => _executeMemberSync(normalizedRoomJid),
    );

    imLog(
      '群成员同步已入队: $normalizedRoomJid '
      '(${_debounceDelayMs}ms 后执行, 待验证成员: ${_pendingMembers[normalizedRoomJid]?.length ?? 0})',
      tag: 'GroupMemberSyncTrigger',
    );
  }

  /// 添加待验证成员
  void _addPendingMember(String roomBareJid, String memberBareJid) {
    _pendingMembers.putIfAbsent(roomBareJid, () => {});
    _pendingMembers[roomBareJid]!.add(memberBareJid);
  }

  /// 检查是否是已知缺失的成员
  bool _isKnownMissingMember(String roomBareJid, String memberBareJid) {
    final missingSet = _knownMissingMembers[roomBareJid];
    return missingSet != null && missingSet.contains(memberBareJid);
  }

  /// 检查是否在节流期内
  bool _isThrottled(String roomBareJid) {
    final lastSync = _lastSyncTime[roomBareJid];
    if (lastSync == null) return false;

    final elapsed = DateTime.now().difference(lastSync);
    return elapsed.inSeconds < _throttleIntervalSeconds;
  }

  /// 执行成员同步
  Future<void> _executeMemberSync(String roomBareJid) async {
    if (_ref == null) return;

    // 从队列移除
    _pendingGroups.remove(roomBareJid);
    _debounceTimers.remove(roomBareJid);

    // 取出待验证成员
    var membersToVerify = _pendingMembers.remove(roomBareJid) ?? {};

    // 过滤掉数据库中已标记为无效的用户
    final apiUsersDao = _ref.read(apiUsersDaoProvider);
    if (membersToVerify.isNotEmpty) {
      final validMembers = <String>{};
      for (final jid in membersToVerify) {
        final isInvalid = await apiUsersDao.isUserInvalid(jid);
        if (!isInvalid) {
          validMembers.add(jid);
        } else {
          imLog('跳过数据库中标记为无效的用户: $jid', tag: 'GroupMemberSyncTrigger');
        }
      }
      membersToVerify = validMembers;
    }

    // 如果所有待验证成员都是无效用户，跳过同步
    if (membersToVerify.isEmpty) {
      imLog(
        '所有待验证成员都是无效用户，跳过同步: $roomBareJid',
        tag: 'GroupMemberSyncTrigger',
      );
      return;
    }

    // 标记为正在同步
    _syncingGroups.add(roomBareJid);

    try {
      imLog(
        '开始同步群成员: $roomBareJid (待验证 ${membersToVerify.length} 个成员)',
        tag: 'GroupMemberSyncTrigger',
      );

      // 1. 获取群的 conversationId
      final apiGroupsDao = _ref.read(apiGroupsDaoRequiredProvider);
      final group = await apiGroupsDao.getGroup(roomBareJid);
      final conversationId = group?.conversationId;

      if (conversationId == null) {
        // 没有 conversationId，尝试通过 by-jid API 获取
        imLog(
          '群无 conversationId，尝试通过 by-jid API 获取: $roomBareJid',
          tag: 'GroupMemberSyncTrigger',
        );

        final apiDatasource = _ref.read(conversationApiDatasourceProvider);
        final conversation = await apiDatasource.getConversationByJid(roomBareJid);

        if (conversation == null) {
          imLogWarn(
            'v2 API 未找到会话: $roomBareJid (可能不是该群成员)',
            tag: 'GroupMemberSyncTrigger',
          );
          _recordFailure(roomBareJid, 'conversation_not_found');
          return;
        }

        // 同步会话信息
        final apiGroupSyncService = _ref.read(apiGroupSyncServiceProvider);
        await apiGroupSyncService.syncConversationsToLocal([conversation]);

        // 同步成员
        final result = await apiGroupSyncService.syncGroupMembers(
          conversationId: conversation.id,
          roomBareJid: roomBareJid,
        );

        _recordSuccess(roomBareJid);

        // 验证待验证成员
        await _verifyPendingMembers(roomBareJid, membersToVerify);

        imLogSuccess(
          '群成员同步完成 (by-jid): $roomBareJid, ${result.total} 个成员',
          tag: 'GroupMemberSyncTrigger',
        );
        return;
      }

      // 2. 有 conversationId，直接同步成员
      final apiGroupSyncService = _ref.read(apiGroupSyncServiceProvider);
      final result = await apiGroupSyncService.syncGroupMembers(
        conversationId: conversationId,
        roomBareJid: roomBareJid,
      );

      _recordSuccess(roomBareJid);

      // 验证待验证成员
      await _verifyPendingMembers(roomBareJid, membersToVerify);

      imLogSuccess(
        '群成员同步完成: $roomBareJid, ${result.total} 个成员',
        tag: 'GroupMemberSyncTrigger',
      );
    } catch (e) {
      imLogError(
        '群成员同步失败: $roomBareJid, error: $e',
        tag: 'GroupMemberSyncTrigger',
      );
      _recordFailure(roomBareJid, e.toString());
    } finally {
      _syncingGroups.remove(roomBareJid);
    }
  }

  /// 验证待验证成员（同步完成后检查是否已存在）
  ///
  /// 验证逻辑：
  /// 1. 检查成员是否在 api_group_members 中（活跃成员）
  /// 2. 如果不在，检查 api_users 是否有该用户的 uid
  /// 3. 如果没有 uid，标记用户为无效（持久化到数据库）
  Future<void> _verifyPendingMembers(
    String roomBareJid,
    Set<String> membersToVerify,
  ) async {
    if (membersToVerify.isEmpty || _ref == null) return;

    try {
      final apiGroupMembersDao = _ref.read(apiGroupMembersDaoRequiredProvider);
      final apiUsersDao = _ref.read(apiUsersDaoProvider);

      // 获取当前群的所有成员 JID
      final existingMembers = await apiGroupMembersDao.getActiveMembers(roomBareJid);
      final existingJids = existingMembers
          .map((m) => JidHelper.normalizeBareJid(m.memberJid))
          .toSet();

      // 找出仍然不存在的成员
      final stillMissing = membersToVerify
          .where((jid) => !existingJids.contains(jid))
          .toList();

      if (stillMissing.isNotEmpty) {
        // 标记为内存中的已知缺失（快速查找）
        _addKnownMissingMembers(roomBareJid, stillMissing);

        // 检查这些缺失成员是否有有效的 uid
        // 如果没有 uid，标记为无效用户（持久化到数据库）
        int invalidCount = 0;
        for (final jid in stillMissing) {
          final user = await apiUsersDao.getByBareJid(jid);
          // 用户不存在 或 用户存在但没有 uid → 标记为无效
          if (user == null || user.uid == null) {
            await apiUsersDao.markAsInvalid(jid);
            invalidCount++;
          }
        }

        imLogWarn(
          '同步完成但 ${stillMissing.length} 个成员仍未找到:\n'
          '群: $roomBareJid\n'
          '缺失成员: ${stillMissing.take(5).join(", ")}${stillMissing.length > 5 ? "..." : ""}\n'
          '标记为无效用户: $invalidCount 个\n'
          '可能原因: 用户已被删除 / 从未在该群 / API 数据不完整',
          tag: 'GroupMemberSyncTrigger',
        );
      }

      final foundCount = membersToVerify.length - stillMissing.length;
      if (foundCount > 0) {
        imLog(
          '验证通过: $foundCount 个成员已在群中',
          tag: 'GroupMemberSyncTrigger',
        );
      }
    } catch (e) {
      imLogWarn('验证待验证成员失败: $e', tag: 'GroupMemberSyncTrigger');
    }
  }

  /// 添加已知缺失成员
  void _addKnownMissingMembers(String roomBareJid, List<String> memberJids) {
    _knownMissingMembers.putIfAbsent(roomBareJid, () => {});

    for (final jid in memberJids) {
      _knownMissingMembers[roomBareJid]!.add(jid);
    }

    // 限制大小，防止内存泄漏
    _trimKnownMissingMembers();
  }

  /// 裁剪已知缺失成员（防止内存泄漏）
  void _trimKnownMissingMembers() {
    int totalSize = 0;
    for (final set in _knownMissingMembers.values) {
      totalSize += set.length;
    }

    if (totalSize > _maxKnownMissingSize) {
      // 清除最老的记录（按群清除）
      final sortedKeys = _knownMissingMembers.keys.toList();
      while (totalSize > _maxKnownMissingSize && sortedKeys.isNotEmpty) {
        final keyToRemove = sortedKeys.removeAt(0);
        totalSize -= _knownMissingMembers[keyToRemove]?.length ?? 0;
        _knownMissingMembers.remove(keyToRemove);
      }

      imLog(
        '已裁剪已知缺失成员记录，当前大小: $totalSize',
        tag: 'GroupMemberSyncTrigger',
      );
    }
  }

  /// 记录同步成功
  void _recordSuccess(String roomBareJid) {
    _lastSyncTime[roomBareJid] = DateTime.now();
    _failureCount.remove(roomBareJid); // 成功后重置失败计数
  }

  /// 记录同步失败
  void _recordFailure(String roomBareJid, String reason) {
    final current = _failureCount[roomBareJid] ?? 0;
    _failureCount[roomBareJid] = current + 1;

    imLogWarn(
      '记录同步失败: $roomBareJid (第 ${current + 1} 次, 原因: $reason)',
      tag: 'GroupMemberSyncTrigger',
    );
  }

  /// 重置指定群的同步状态
  ///
  /// 用于用户手动刷新或进入群详情页时
  void resetSyncState(String roomBareJid) {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    _lastSyncTime.remove(normalizedJid);
    _failureCount.remove(normalizedJid);
    _knownMissingMembers.remove(normalizedJid); // 也清除已知缺失成员
    imLog('已重置群同步状态: $normalizedJid', tag: 'GroupMemberSyncTrigger');
  }

  /// 清除指定群的已知缺失成员
  ///
  /// 用于用户手动刷新时重新尝试获取
  void clearKnownMissingMembers(String roomBareJid) {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    final removed = _knownMissingMembers.remove(normalizedJid);
    if (removed != null && removed.isNotEmpty) {
      imLog(
        '已清除 ${removed.length} 个已知缺失成员: $normalizedJid',
        tag: 'GroupMemberSyncTrigger',
      );
    }
  }

  /// 获取调试状态
  Map<String, dynamic> getDebugStatus() {
    int totalKnownMissing = 0;
    for (final set in _knownMissingMembers.values) {
      totalKnownMissing += set.length;
    }

    return {
      'enabled': _enabled,
      'pendingGroups': _pendingGroups.length,
      'syncingGroups': _syncingGroups.length,
      'throttledGroups': _lastSyncTime.length,
      'failedGroups': _failureCount.entries
          .where((e) => e.value >= _maxRetryCount)
          .length,
      'knownMissingMembers': totalKnownMissing,
      'knownMissingGroups': _knownMissingMembers.length,
    };
  }

  /// 获取指定群的已知缺失成员（调试用）
  Set<String>? getKnownMissingMembersForGroup(String roomBareJid) {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    return _knownMissingMembers[normalizedJid];
  }

  void dispose() {
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    _pendingGroups.clear();
    _pendingMembers.clear();
    _lastSyncTime.clear();
    _failureCount.clear();
    _syncingGroups.clear();
    _knownMissingMembers.clear();
  }
}
