/// 在线状态内存缓存
///
/// 在线状态是临时数据，不需要持久化到数据库。
/// 使用内存缓存可以：
/// - 避免数据库污染
/// - 应用重启自动清理
/// - 快速读写
///
/// 使用场景：
/// ```dart
/// final cache = PresenceCache();
///
/// // 更新在线状态
/// cache.update(ImPresence(from: 'alice@example.com', show: 'chat'));
///
/// // 获取在线状态
/// final presence = cache.get('alice@example.com');
///
/// // 监听变化
/// cache.changes.listen((jid) {
///   final presence = cache.get(jid);
///   // 更新 UI
/// });
/// ```
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';

/// 在线状态内存缓存
class PresenceCache {
  /// 缓存存储：bareJid → ImPresence
  final _presences = <String, ImPresence>{};

  /// 变化通知流
  final _controller = StreamController<String>.broadcast();

  /// 更新在线状态
  ///
  /// 会触发 [changes] 流通知
  void update(ImPresence presence) {
    final bareJid = JidHelper.normalizeBareJid(presence.from);
    _presences[bareJid] = presence;
    _controller.add(bareJid);
  }

  /// 获取在线状态
  ///
  /// 返回 null 表示未知状态（从未收到过该用户的在线状态）
  ImPresence? get(String userBareJid) {
    final bareJid = JidHelper.normalizeBareJid(userBareJid);
    return _presences[bareJid];
  }

  /// 删除在线状态（用户下线）
  ///
  /// 会触发 [changes] 流通知
  void remove(String userBareJid) {
    final bareJid = JidHelper.normalizeBareJid(userBareJid);
    if (_presences.containsKey(bareJid)) {
      _presences.remove(bareJid);
      _controller.add(bareJid);
    }
  }

  /// 获取所有在线状态
  Map<String, ImPresence> getAll() {
    return Map.unmodifiable(_presences);
  }

  /// 获取在线用户列表
  List<String> getOnlineUsers() {
    return _presences.entries
        .where((e) => e.value.isOnline)
        .map((e) => e.key)
        .toList();
  }

  /// 清空所有缓存（断线重连时使用）
  void clear() {
    final jids = _presences.keys.toList();
    _presences.clear();
    for (final jid in jids) {
      _controller.add(jid);
    }
  }

  /// 在线状态变化流
  ///
  /// 每次更新或删除都会发出对应的 bareJid
  Stream<String> get changes => _controller.stream;

  /// 监听特定用户的在线状态变化
  Stream<ImPresence?> watchPresence(String userBareJid) {
    final bareJid = JidHelper.normalizeBareJid(userBareJid);
    return _controller.stream
        .where((changedJid) => JidHelper.equalsBareJid(changedJid, bareJid))
        .map((_) => _presences[bareJid]);
  }

  /// 释放资源
  void dispose() {
    _controller.close();
  }
}
