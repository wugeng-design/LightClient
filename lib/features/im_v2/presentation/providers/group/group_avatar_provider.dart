/// 群头像 Provider
///
/// 懒加载生成和缓存群聊九宫格头像
///
/// 使用方式：
/// ```dart
/// final avatarPath = ref.watch(groupAvatarProvider((
///   groupBareJid: 'room@conference.example.com',
///   targetSize: 40.0,
///   devicePixelRatio: MediaQuery.of(context).devicePixelRatio,
/// )));
///
/// avatarPath.when(
///   data: (path) => path != null
///       ? Image.file(File(path))
///       : DefaultGroupIcon(),
///   loading: () => Shimmer(),
///   error: (e, s) => DefaultGroupIcon(),
/// );
/// ```
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/jid_helper.dart';
import '../../../data/features/groups/services/group_avatar_service.dart';
import '../../widgets/base/im_group_avatar.dart';
import 'group_members_provider.dart';

/// 群头像参数
class GroupAvatarParams {
  const GroupAvatarParams({
    required this.groupBareJid,
    required this.targetSize,
    required this.devicePixelRatio,
  });

  final String groupBareJid;
  final double targetSize;
  final double devicePixelRatio;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GroupAvatarParams &&
          runtimeType == other.runtimeType &&
          groupBareJid == other.groupBareJid &&
          targetSize == other.targetSize &&
          devicePixelRatio == other.devicePixelRatio;

  @override
  int get hashCode =>
      groupBareJid.hashCode ^ targetSize.hashCode ^ devicePixelRatio.hashCode;
}

/// 群头像 Provider
///
/// 返回缓存的群头像文件路径，如果不存在则触发生成
final groupAvatarProvider =
    FutureProvider.family<String?, GroupAvatarParams>((ref, params) async {
  // 获取群成员
  final membersAsync = ref.watch(groupMembersProvider(params.groupBareJid));

  // 等待成员数据
  final members = membersAsync.valueOrNull;
  if (members == null || members.isEmpty) {
    // 成员数据未加载或为空，返回 null（显示默认图标）
    return null;
  }

  // 转换为 GroupAvatarMember
  final avatarMembers = members.take(9).map((m) {
    return GroupAvatarMember(
      jidLocalpart: JidHelper.getJidLocalpart(m.memberXmppJid) ?? m.memberXmppJid,
      avatarUrl: m.avatar,
      name: m.nickname,
    );
  }).toList();

  // 选择合适的尺寸
  final size = GroupAvatarService.selectSize(
    params.targetSize,
    params.devicePixelRatio,
  );

  // 获取或生成头像
  final path = await GroupAvatarService.instance.getOrGenerate(
    groupBareJid: params.groupBareJid,
    members: avatarMembers,
    size: size,
  );

  return path;
});

/// 同步版本：获取已缓存的群头像路径
///
/// 如果缓存不存在返回 null，不会触发生成
/// 用于不想等待异步加载的场景
final cachedGroupAvatarProvider =
    Provider.family<String?, GroupAvatarParams>((ref, params) {
  final asyncValue = ref.watch(groupAvatarProvider(params));
  return asyncValue.valueOrNull;
});

/// 清除群头像缓存
///
/// 当群成员变化时可调用此方法强制重新生成
Future<void> clearGroupAvatarCache(String groupBareJid) async {
  await GroupAvatarService.instance.clearCache(groupBareJid);
}

/// 预加载群头像
///
/// 可在进入会话列表前预加载，提升用户体验
Future<void> preloadGroupAvatars(
  WidgetRef ref,
  List<String> groupBareJids, {
  double targetSize = 40.0,
  double devicePixelRatio = 2.0,
}) async {
  for (final jid in groupBareJids) {
    // 触发 Provider，开始加载
    ref.read(groupAvatarProvider(GroupAvatarParams(
      groupBareJid: jid,
      targetSize: targetSize,
      devicePixelRatio: devicePixelRatio,
    )));
  }
}
