/// Group UseCase Providers - 群组相关业务逻辑
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/usecases/group/create_group_usecase.dart';
import '../../../domain/usecases/group/disband_group_usecase.dart';
import '../../../domain/usecases/group/get_group_members_usecase.dart';
import '../../../domain/usecases/group/invite_member_usecase.dart';
import '../../../domain/usecases/group/join_group_usecase.dart';
import '../../../domain/usecases/group/leave_group_usecase.dart';
import '../../../domain/usecases/group/remove_member_usecase.dart';
import '../../../domain/usecases/group/set_admin_usecase.dart';
import '../../../domain/usecases/group/set_announcement_usecase.dart';
import '../../../domain/usecases/group/transfer_owner_usecase.dart';
import '../connection/connection_provider.dart';
import '../infrastructure/repository_providers.dart';

// ===========================================================================
// Basic Group UseCases (Phase 13)
// ===========================================================================

/// CreateGroupUseCase Provider
final createGroupUseCaseProvider = Provider<CreateGroupUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return CreateGroupUseCase(groupRepository: groupRepository);
});

/// JoinGroupUseCase Provider
final joinGroupUseCaseProvider = Provider<JoinGroupUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return JoinGroupUseCase(groupRepository: groupRepository);
});

/// LeaveGroupUseCase Provider
final leaveGroupUseCaseProvider = Provider<LeaveGroupUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return LeaveGroupUseCase(groupRepository: groupRepository);
});

/// InviteMemberUseCase Provider
final inviteMemberUseCaseProvider = Provider<InviteMemberUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return InviteMemberUseCase(groupRepository: groupRepository);
});

/// RemoveMemberUseCase Provider
final removeMemberUseCaseProvider = Provider<RemoveMemberUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return RemoveMemberUseCase(groupRepository: groupRepository);
});

/// GetGroupMembersUseCase Provider
final getGroupMembersUseCaseProvider = Provider<GetGroupMembersUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return GetGroupMembersUseCase(groupRepository: groupRepository);
});

// ===========================================================================
// Group Management UseCases (群聊功能增强)
// ===========================================================================

/// SetAdminUseCase Provider - 设置/取消管理员
final setAdminUseCaseProvider = Provider<SetAdminUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return SetAdminUseCase(groupRepository: groupRepository);
});

/// TransferOwnerUseCase Provider - 转让群主
final transferOwnerUseCaseProvider = Provider<TransferOwnerUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  final currentUserBareJid = ref.watch(connectedImJidProvider) ?? '';

  return TransferOwnerUseCase(
    groupRepository: groupRepository,
    currentUserBareJid: currentUserBareJid,
  );
});

/// DisbandGroupUseCase Provider - 解散群组
final disbandGroupUseCaseProvider = Provider<DisbandGroupUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return DisbandGroupUseCase(groupRepository: groupRepository);
});

/// SetAnnouncementUseCase Provider - 设置群公告
final setAnnouncementUseCaseProvider = Provider<SetAnnouncementUseCase>((ref) {
  final groupRepository = ref.watch(groupRepositoryProvider);
  return SetAnnouncementUseCase(groupRepository: groupRepository);
});
