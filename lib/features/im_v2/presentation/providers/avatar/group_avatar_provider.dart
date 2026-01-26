/// 群头像 Provider
///
/// 提供群头像的九宫格合成和缓存功能
///
/// 使用方式：
/// ```dart
/// final groupAvatarPath = ref.watch(groupAvatarProvider(GroupAvatarParams(
///   groupBareJid: 'room@conference.server.com',
///   size: 80,
/// )));
///
/// groupAvatarPath.when(
///   data: (path) => path != null
///       ? Image.file(File(path))
///       : PlaceholderWidget(),
///   loading: () => PlaceholderWidget(),
///   error: (_, __) => PlaceholderWidget(),
/// );
/// ```
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/avatars/services/group_avatar_composer.dart';
import '../../../domain/entities/group_member.dart';
import '../group/group_members_provider.dart';

/// 群头像参数
class GroupAvatarParams {
  const GroupAvatarParams({
    required this.groupBareJid,
    required this.size,
  });

  /// 群组 JID
  final String groupBareJid;

  /// 输出尺寸（像素）
  final int size;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GroupAvatarParams &&
          runtimeType == other.runtimeType &&
          groupBareJid == other.groupBareJid &&
          size == other.size;

  @override
  int get hashCode => groupBareJid.hashCode ^ size.hashCode;
}

/// 群头像合成服务 Provider
final groupAvatarComposerProvider = Provider<GroupAvatarComposer>((ref) {
  return GroupAvatarComposer.instance;
});

/// 群头像 Provider
///
/// 自动监听群成员变化，成员变化时重新合成
/// 优化：members loading 时先使用已缓存的图片，避免闪烁
final groupAvatarProvider = FutureProvider.family<String?, GroupAvatarParams>(
  (ref, params) async {
    final composer = ref.watch(groupAvatarComposerProvider);

    // 1. 监听群成员列表
    final membersAsync = ref.watch(groupMembersProvider(params.groupBareJid));

    // 等待成员数据
    final List<ImGroupMember> members = membersAsync.when(
      data: (data) => data,
      loading: () => <ImGroupMember>[],
      error: (_, __) => <ImGroupMember>[],
    );

    // 2. members 为空时（loading 或 error），尝试使用已缓存的图片
    if (members.isEmpty) {
      return composer.getLatestCachedAvatar(params.groupBareJid, params.size);
    }

    // 3. 转换为 MemberAvatarInfo
    final memberInfos = members.take(9).map((m) => MemberAvatarInfo(
      memberJid: m.memberXmppJid,
      avatarUrl: m.avatar,
      nickname: m.nickname,
    )).toList();

    // 4. 合成群头像
    return composer.compose(
      groupBareJid: params.groupBareJid,
      members: memberInfos,
      size: params.size,
    );
  },
);

/// 清除群头像缓存的辅助函数
Future<void> clearGroupAvatarCache(String groupBareJid) async {
  await GroupAvatarComposer.instance.clearGroupCache(groupBareJid);
}

/// 清除所有群头像缓存
Future<void> clearAllGroupAvatarCache() async {
  await GroupAvatarComposer.instance.clearAllCache();
}
