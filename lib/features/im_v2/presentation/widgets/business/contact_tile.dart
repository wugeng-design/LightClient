/// 联系人列表项组件 - Phase 16.1
///
/// 用于联系人列表页面显示单个联系人
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../domain/entities/contact_info.dart';
import '../../theme/im_design_tokens.dart';
import '../base/im_avatar.dart';

/// 联系人列表项
class ContactTile extends StatelessWidget {
  const ContactTile({
    super.key,
    required this.contact,
    required this.onTap,
  });

  /// 联系人信息
  final ContactInfo contact;

  /// 点击回调
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return ListTile(
      leading: ImAvatar(
        bareJid: contact.userBareJid,
        name: contact.nickname,
        avatarUrl: contact.avatar,
        size: 44,
      ),
      title: Text(
        contact.nickname,
        style: TextStyle(
          fontSize: 16,
          color: colors.textPrimary,
        ),
      ),
      subtitle: contact.isAdmin
          ? Text(
              AppLocalizations.of(context).admin,
              style: TextStyle(
                fontSize: 12,
                color: colors.primary,
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}
