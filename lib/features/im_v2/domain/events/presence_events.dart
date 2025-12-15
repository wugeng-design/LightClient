part of 'im_event.dart';

// =============================================================================
// 在线状态与个人资料事件
// =============================================================================
//
// 使用场景:
// - PresenceChanged: 联系人在线状态变化，更新头像旁边的状态指示
// - VCardUpdated: 用户资料更新（昵称、邮箱等）
// - AvatarUpdated: 头像更新，刷新缓存
// - LastActivityReceived: 最后活跃时间查询结果
// - UserTuneUpdated: 用户心情/正在听的音乐（社交功能）
//
// Presence Show状态:
// - null/empty: 在线（默认）
// - away: 离开
// - xa: 长时间离开
// - dnd: 勿扰
// - chat: 想聊天
//
// 典型流程:
// 1. 好友上线 → PresenceChanged(show: null, status: 'Online')
// 2. 好友设置勿扰 → PresenceChanged(show: 'dnd', status: 'Working')
// 3. 查看好友资料 → VCardUpdated
// 4. 好友换头像 → AvatarUpdated(newHash)
// =============================================================================

/// Contact online/offline/away status changed
class PresenceChanged extends IMEvent {
  final String userBareJid;
  final ImPresence presence;
  final DateTime _timestamp;

  PresenceChanged(this.userBareJid, this.presence) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'PresenceChanged(userBareJid: $userBareJid, show: ${presence.show}, status: ${presence.status})';
}

/// vCard/profile updated (XEP-0054)
class VCardUpdated extends IMEvent {
  final String userBareJid;
  final String? nickname;
  final String? fullName;
  final String? email;
  final String? avatarHash; // For avatar change detection
  final DateTime _timestamp;

  VCardUpdated(
    this.userBareJid, {
    this.nickname,
    this.fullName,
    this.email,
    this.avatarHash,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'VCardUpdated(userBareJid: $userBareJid, name: $fullName)';
}

/// Avatar updated (XEP-0153 vCard-Based Avatars)
class AvatarUpdated extends IMEvent {
  final String userBareJid;
  final String? avatarHash; // SHA-1 hash of avatar
  final String? avatarUrl; // Local or remote URL
  final DateTime _timestamp;

  AvatarUpdated(this.userBareJid, {this.avatarHash, this.avatarUrl})
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'AvatarUpdated(userBareJid: $userBareJid, hash: $avatarHash)';
}

/// Last activity query result (XEP-0012)
class LastActivityReceived extends IMEvent {
  final String userBareJid;
  final int secondsAgo; // Seconds since last activity
  final String? status; // Optional status message
  final DateTime _timestamp;

  LastActivityReceived(this.userBareJid, this.secondsAgo, {this.status})
      : _timestamp = DateTime.now();

  DateTime get lastActiveAt =>
      DateTime.now().subtract(Duration(seconds: secondsAgo));

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'LastActivityReceived(userBareJid: $userBareJid, ago: ${secondsAgo}s)';
}

/// Mood/Activity/Location updated (XEP-0107/0108/0080)
class UserTuneUpdated extends IMEvent {
  final String userBareJid;
  final String? artist;
  final String? title;
  final String? source; // Album
  final int? length; // Duration in seconds
  final DateTime _timestamp;

  UserTuneUpdated(
    this.userBareJid, {
    this.artist,
    this.title,
    this.source,
    this.length,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() => 'UserTuneUpdated(userBareJid: $userBareJid, title: $title)';
}
