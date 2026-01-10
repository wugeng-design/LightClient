/// 联系人详情页 - Phase 21
///
/// 显示联系人详细信息，包含:
/// - 头像和基本信息（昵称、JID、在线状态）
/// - 发送消息按钮（仅管理员可见）
/// - 查看共同群组（如有）
///
/// 注意：由于没有好友机制，不需要订阅状态和删除联系人功能
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../domain/entities/contact_info.dart';
import '../../../domain/entities/conversation.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/base/im_avatar.dart';
import '../chat/chat_detail_page.dart';

/// 联系人详情页
class ContactDetailPage extends ConsumerWidget {
  const ContactDetailPage({
    super.key,
    required this.contact,
  });

  /// 联系人信息
  final ContactInfo contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);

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
          AppLocalizations.of(context).contactInfo,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // 头像和基本信息
            _buildHeaderSection(context, colors),
            const SizedBox(height: 12),
            // 操作区域
            _buildActionsSection(context, ref, colors),
            const SizedBox(height: 12),
            // 详细信息区域（仅在有内容时显示）
            if (_hasDetailInfo()) _buildDetailSection(context, colors),
          ],
        ),
      ),
    );
  }

  /// 头像和基本信息区域
  Widget _buildHeaderSection(BuildContext context, ImColorScheme colors) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      width: double.infinity,
      child: Column(
        children: [
          // 头像
          ImAvatar(
            bareJid: contact.userBareJid,
            name: contact.nickname,
            avatarUrl: contact.avatar,
            size: 80,
          ),
          const SizedBox(height: 16),
          // 昵称
          Text(
            contact.nickname,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          // JID
          Text(
            contact.userBareJid,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          // 角色标签
          if (contact.isAdmin)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                AppLocalizations.of(context).admin,
                style: TextStyle(
                  color: colors.primary,
                  fontSize: 12,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 操作区域
  ///
  /// 发送消息按钮仅对管理员可见
  Widget _buildActionsSection(
    BuildContext context,
    WidgetRef ref,
    ImColorScheme colors,
  ) {
    // 获取当前登录用户，判断是否是管理员
    final currentUser = ref.watch(authProvider).user;
    final isCurrentUserAdmin = currentUser?.isAdmin ?? false;

    // 非管理员不显示操作区域
    if (!isCurrentUserAdmin) {
      return const SizedBox.shrink();
    }

    return Container(
      color: colors.surface,
      child: Column(
        children: [
          // 发送消息（仅管理员可见）
          _buildActionTile(
            context: context,
            icon: Icons.message_outlined,
            title: AppLocalizations.of(context).sendMessage,
            iconColor: colors.primary,
            onTap: () => _onSendMessage(context, ref),
            colors: colors,
          ),
        ],
      ),
    );
  }

  /// 是否有详细信息可显示
  bool _hasDetailInfo() {
    return contact.gender != Gender.unknown ||
        (contact.email != null && contact.email!.isNotEmpty);
  }

  /// 详细信息区域
  Widget _buildDetailSection(BuildContext context, ImColorScheme colors) {
    final l10n = AppLocalizations.of(context);
    return Container(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              l10n.detailedInfo,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          // 性别
          if (contact.gender != Gender.unknown)
            _buildInfoRow(
              title: l10n.gender,
              value: _getGenderText(context, contact.gender),
              colors: colors,
            ),
          // 邮箱
          if (contact.email != null && contact.email!.isNotEmpty)
            _buildInfoRow(
              title: l10n.email,
              value: contact.email!,
              colors: colors,
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// 构建操作项
  Widget _buildActionTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required Color iconColor,
    required VoidCallback onTap,
    required ImColorScheme colors,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor),
      title: Text(
        title,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 16,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: colors.textTertiary,
      ),
      onTap: onTap,
    );
  }

  /// 构建信息行
  Widget _buildInfoRow({
    required String title,
    required String value,
    required ImColorScheme colors,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 15,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  /// 发送消息
  void _onSendMessage(BuildContext context, WidgetRef ref) {
    // 创建或获取会话
    final conversation = Conversation(
      id: contact.userBareJid,
      name: contact.nickname,
      avatarUrl: contact.avatar,
      isGroup: false,
      lastMessage: null,
      lastMessageTime: DateTime.now().toUtc(), // 新会话使用当前时间
      unreadCount: 0,
      isPinned: false,
      isMuted: false,
    );

    // 跳转到聊天详情页
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(conversation: conversation),
      ),
    );
  }

  /// 获取性别文本
  String _getGenderText(BuildContext context, Gender gender) {
    final l10n = AppLocalizations.of(context);
    switch (gender) {
      case Gender.male:
        return l10n.male;
      case Gender.female:
        return l10n.female;
      case Gender.unknown:
        return l10n.unknown;
    }
  }
}
