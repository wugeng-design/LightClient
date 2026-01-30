/// 群聊邀请管理页 - Phase 21
///
/// 显示待处理的群聊邀请列表，支持接受/拒绝操作
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/common/async_value_builder.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/group_invitation.dart';
import '../../providers/group/group_invitation_provider.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/base/im_avatar.dart';

/// 群聊邀请管理页
class GroupInvitationsPage extends ConsumerWidget {
  const GroupInvitationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final invitationsAsync = ref.watch(groupInvitationsProvider);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          l10n.groupInvitations,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: AsyncValueBuilder<List<GroupInvitation>>(
        value: invitationsAsync,
        onRetry: () => ref.invalidate(groupInvitationsProvider),
        builder: (invitations) {
          if (invitations.isEmpty) {
            return _buildEmptyState(context, colors);
          }
          return _buildInvitationList(context, ref, invitations, colors);
        },
      ),
    );
  }

  /// 构建空状态
  Widget _buildEmptyState(BuildContext context, ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.group_add_outlined,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.noGroupInvitations,
            style: TextStyle(
              fontSize: 16,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建邀请列表
  Widget _buildInvitationList(
    BuildContext context,
    WidgetRef ref,
    List<GroupInvitation> invitations,
    ImColorScheme colors,
  ) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: invitations.length,
      separatorBuilder: (_, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final invitation = invitations[index];
        return _InvitationCard(
          invitation: invitation,
          colors: colors,
        );
      },
    );
  }
}

/// 邀请卡片组件
class _InvitationCard extends ConsumerWidget {
  const _InvitationCard({
    required this.invitation,
    required this.colors,
  });

  final GroupInvitation invitation;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: ImDesignTokens.borderRadiusMedium,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 群组信息行
          Row(
            children: [
              // 群组头像
              ImAvatar(
                bareJid: invitation.roomBareJid,
                name: invitation.displayRoomName,
                size: 48,
                isGroupNameAvatar: true,
              ),
              const SizedBox(width: 12),
              // 群组信息
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      invitation.displayRoomName,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      invitation.roomBareJid,
                      style: TextStyle(
                        color: colors.textTertiary,
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 邀请者信息
          Row(
            children: [
              Icon(Icons.person_outline, size: 16, color: colors.textSecondary),
              const SizedBox(width: 4),
              Text(
                AppLocalizations.of(context).inviter(invitation.displayInviterName),
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          // 邀请原因
          if (invitation.reason != null && invitation.reason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.format_quote, size: 16, color: colors.textTertiary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      invitation.reason!,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          // 操作按钮
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // 拒绝按钮
              OutlinedButton(
                onPressed: () => _handleDecline(context, ref),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.error,
                  side: BorderSide(color: colors.error),
                ),
                child: Text(AppLocalizations.of(context).decline),
              ),
              const SizedBox(width: 12),
              // 接受按钮
              ElevatedButton.icon(
                onPressed: () => _handleAccept(context, ref),
                icon: const Icon(Icons.check, size: 18),
                label: Text(AppLocalizations.of(context).accept),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 处理拒绝邀请
  Future<void> _handleDecline(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    const primaryBlue = Color(0xFF166FFF);
    const dangerRed = Color(0xFFE53935);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 0,
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40),
        child: SizedBox(
          width: 284,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 标题
                Text(
                  l10n.declineInvitation,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: textDark,
                    height: 1.375,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 内容
                Text(
                  l10n.declineInvitationConfirm(invitation.displayRoomName),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                    height: 1.57,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 按钮行
                Row(
                  children: [
                    // 取消按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(dialogContext).pop(false),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            l10n.cancel,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 拒绝按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(dialogContext).pop(true),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            l10n.decline,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: dangerRed,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref
            .read(groupInvitationActionsProvider)
            .declineInvitation(invitation);
        if (context.mounted) {
          AppToast.info(context, l10n.declinedInvitation(invitation.displayRoomName));
        }
      } catch (e) {
        if (context.mounted) {
          AppToast.error(context, '${l10n.declineFailed}: $e');
        }
      }
    }
  }

  /// 处理接受邀请
  Future<void> _handleAccept(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final nicknameController = TextEditingController();

    // 使用 bareJid 的 localpart 作为默认昵称（用于群内身份识别）
    final currentJid = ref.read(currentUserBareJidForInvitationProvider);
    if (currentJid != null) {
      nicknameController.text = JidHelper.getJidLocalpart(currentJid) ?? currentJid;
    }

    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    final nickname = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 0,
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40),
        child: SizedBox(
          width: 284,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 标题
                Text(
                  l10n.setGroupNickname,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: textDark,
                    height: 1.375,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 内容
                Text(
                  l10n.joinGroupConfirm(invitation.displayRoomName),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                    height: 1.57,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 输入框
                TextField(
                  controller: nicknameController,
                  decoration: InputDecoration(
                    labelText: l10n.groupNickname,
                    hintText: l10n.enterGroupNickname,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.badge_outlined),
                  ),
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (value) {
                    if (value.trim().isNotEmpty) {
                      Navigator.of(dialogContext).pop(value.trim());
                    }
                  },
                ),
                const SizedBox(height: 16),
                // 按钮行
                Row(
                  children: [
                    // 取消按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(dialogContext).pop(),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            l10n.cancel,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 加入按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          final nickname = nicknameController.text.trim();
                          if (nickname.isNotEmpty) {
                            Navigator.of(dialogContext).pop(nickname);
                          }
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            l10n.join,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (nickname != null && nickname.isNotEmpty && context.mounted) {
      try {
        await ref
            .read(groupInvitationActionsProvider)
            .acceptInvitation(invitation, nickname);
        if (context.mounted) {
          AppToast.success(context, l10n.joinedGroup(invitation.displayRoomName));
        }
      } catch (e) {
        if (context.mounted) {
          AppToast.error(context, '${l10n.joinFailed}: $e');
        }
      }
    }
  }
}
