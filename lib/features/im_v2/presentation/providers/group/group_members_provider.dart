/// Group Members Provider
///
/// 群组成员数据 Provider
///
/// Phase 13: 群聊功能
/// Phase 20: 群公告功能
///
/// 职责：
/// - 缓存当前群聊的成员列表
/// - 提供成员昵称查找
/// - 响应式监听成员变化
/// - 提供群组信息（包含公告/subject）
///
/// 使用场景：
/// - ChatDetailPage: resolveUser 查找发送者昵称
/// - GroupDetailPage: 显示成员列表、群公告
/// - @提及功能: 弹出成员选择
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/im_logger.dart';
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider;
import '../../../data/models/business_role.dart';
import '../../../domain/entities/group.dart';
import '../../../domain/entities/group_member.dart';
import '../infrastructure/api_data_providers.dart' show localGroupMemberDataSourceProvider;
import '../infrastructure/coordinator_providers.dart';
import '../usecase_providers.dart';

// Re-export user cache providers for backward compatibility
export '../user/user_cache_provider.dart';

/// 群组成员 Provider (family, 按 groupBareJid 区分)
///
/// v2.9.1: 根据数据源模式选择数据来源
/// - apiIncremental: 从 ApiGroupMembers 表读取
/// - 其他模式: 从 GroupMembers 表读取（XMPP 数据）
///
/// 用法:
/// ```dart
/// final members = ref.watch(groupMembersProvider(groupBareJid));
/// ```
final groupMembersProvider =
    StreamProvider.family<List<ImGroupMember>, String>((ref, groupBareJid) {
  final mode = ref.watch(conversationListDataSourceModeProvider);

  if (mode == DataSourceMode.apiIncremental) {
    // apiIncremental 模式: 从 ApiGroupMembers 表读取
    final localDataSource = ref.watch(localGroupMemberDataSourceProvider);
    if (localDataSource != null) {
      return localDataSource.watchActiveMembers(groupBareJid).map((apiMembers) {
        // 转换 ApiGroupMemberInfo → ImGroupMember
        final allMembers = apiMembers.map((m) => ImGroupMember(
          roomBareJid: groupBareJid,
          memberXmppJid: m.memberJid,
          nickname: m.nickname ?? '',
          uid: m.uid,
          role: _businessRoleToGroupRole(m.businessRole),
          avatar: m.avatarUrl,
          joinedAt: m.joinedAt,
        )).toList();

        // 🔧 去重：按 uid 去重（同一用户可能有多个 JID，如数据迁移后遗留旧数据）
        // uid 为 null 时回退到按 JID 去重
        final seenUids = <int>{};
        final seenJids = <String>{};
        final result = <ImGroupMember>[];
        for (final m in allMembers) {
          final uid = m.uid;
          if (uid != null) {
            // 有 uid：按 uid 去重
            if (!seenUids.contains(uid)) {
              seenUids.add(uid);
              result.add(m);
            } else {
              imLogWarn(
                '⚠️ groupMembersProvider: 发现重复用户 uid=$uid, jid=${m.memberXmppJid}',
                tag: 'GroupMembersProvider',
              );
            }
          } else {
            // 无 uid：按 JID 去重
            final normalizedJid = m.memberXmppJid.toLowerCase();
            if (!seenJids.contains(normalizedJid)) {
              seenJids.add(normalizedJid);
              result.add(m);
            }
          }
        }

        // 🔍 调试日志（仅在有重复时打印详情）
        if (apiMembers.length != result.length) {
          imLog(
            '📊 groupMembersProvider: 输入 ${apiMembers.length} 个 → 去重后 ${result.length} 个成员',
            tag: 'GroupMembersProvider',
          );
        }
        return result;
      });
    }
    // localDataSource 为 null 时（IM 模块未初始化），回退到 XMPP 数据源
  }

  // 其他模式: 从 GroupMembers 表读取（XMPP 数据）
  final useCase = ref.watch(getGroupMembersUseCaseProvider);
  return useCase.watch(groupBareJid).map((members) {
    // 🔧 去重：按 memberXmppJid 去重，防止数据库有重复数据
    final seen = <String>{};
    final result = <ImGroupMember>[];
    for (final m in members) {
      final normalizedJid = m.memberXmppJid.toLowerCase();
      if (!seen.contains(normalizedJid)) {
        seen.add(normalizedJid);
        result.add(m);
      } else {
        imLogWarn(
          '⚠️ groupMembersProvider (XMPP): 发现重复成员 ${m.memberXmppJid}',
          tag: 'GroupMembersProvider',
        );
      }
    }
    return result;
  });
});

/// 将 BusinessRole 转换为 GroupRole
GroupRole _businessRoleToGroupRole(BusinessRole businessRole) {
  switch (businessRole) {
    case BusinessRole.admin:
      return GroupRole.admin;
    case BusinessRole.teacher:
    case BusinessRole.student:
    case BusinessRole.member:
      return GroupRole.member;
  }
}

/// 群组成员 Map Provider (优化查找性能)
///
/// 将成员列表转换为 `Map<memberJid, ImGroupMember>`
/// 用于快速查找成员信息
///
/// 用法:
/// ```dart
/// final membersMap = ref.watch(groupMemberMapProvider(groupBareJid));
/// final member = membersMap.value?['user@domain.com'];
/// ```
final groupMemberMapProvider =
    Provider.family<AsyncValue<Map<String, ImGroupMember>>, String>(
        (ref, groupBareJid) {
  final membersAsync = ref.watch(groupMembersProvider(groupBareJid));
  return membersAsync.whenData((members) {
    return {for (final m in members) m.memberXmppJid: m};
  });
});

/// 查找群成员昵称
///
/// 用于 resolveUser 快速获取成员显示名
/// 如果找不到成员，返回 JID 的 local part
///
/// 用法:
/// ```dart
/// final nickname = ref.read(groupMemberNicknameProvider((
///   groupBareJid: 'group@conference.domain.com',
///   memberJid: 'user@domain.com',
/// )));
/// ```
final groupMemberNicknameProvider =
    Provider.family<String, ({String groupBareJid, String memberJid})>((ref, args) {
  final membersMapAsync = ref.watch(groupMemberMapProvider(args.groupBareJid));

  return membersMapAsync.when(
    data: (membersMap) {
      final member = membersMap[args.memberJid];
      // v13: 只使用 ImUserCache.nickname，无 fallback（防止暴露技术 ID）
      if (member != null) {
        return member.nickname; // 可能为空字符串，UI 应显示空白
      }
      return '';
    },
    loading: () => '', // v13: 加载中不显示 JID，留空
    error: (e, s) => '', // v13: 错误时不显示 JID，留空
  );
});

/// 群组信息 Provider (family, 按 groupBareJid 区分)
///
/// Phase 20: 提供群组详细信息，包含公告(subject)
///
/// 修复说明（P0 Bug Fix）:
/// - 从 FutureProvider 改为 StreamProvider
/// - 实时响应群组信息变化（如 myRole 变更）
/// - 解决用户加入群组后 myRole 不更新的问题
///
/// 用法:
/// ```dart
/// final groupAsync = ref.watch(groupInfoProvider(groupBareJid));
/// groupAsync.when(
///   data: (group) => Text(group?.subject ?? '暂无公告'),
///   loading: () => CircularProgressIndicator(),
///   error: (e, s) => Text('加载失败'),
/// );
/// ```
final groupInfoProvider =
    StreamProvider.family<ImGroup?, String>((ref, groupBareJid) {
  final repository = ref.watch(groupRepositoryProvider);
  return repository.watchGroup(groupBareJid);
});

/// 查询群成员 Affiliations Provider
///
/// 仅 admin/owner 可使用，用于获取完整成员列表（包括离线成员）
///
/// 用法:
/// ```dart
/// // 在 admin/owner 进入群成员页时调用
/// await ref.read(queryGroupAffiliationsProvider(groupBareJid).future);
/// ```
final queryGroupAffiliationsProvider =
    FutureProvider.family<void, String>((ref, groupBareJid) async {
  final sendCoordinator = ref.watch(sendCoordinatorProvider);

  debugPrint('📥 查询群成员 affiliations: $groupBareJid');

  try {
    await sendCoordinator.queryAllRoomAffiliations(groupBareJid);
    debugPrint('✅ 群成员 affiliations 查询已发送: $groupBareJid');
  } catch (e) {
    debugPrint('❌ 查询群成员 affiliations 失败: $e');
    rethrow;
  }
});

