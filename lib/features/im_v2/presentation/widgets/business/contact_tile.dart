/// 联系人列表项组件 - Phase 16.1
///
/// 用于联系人列表页面显示单个联系人
///
/// 优化：从 ImUserCache 获取最新的昵称和头像
/// - 优先使用 ImUserCache 中的数据（最新）
/// - fallback 到 ContactInfo 中的数据
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../domain/entities/contact_info.dart';
import '../../providers/group/group_members_provider.dart' show cachedUserCacheProvider;
import '../../theme/im_design_tokens.dart';
import '../base/im_avatar.dart';

/// 联系人列表项
class ContactTile extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 从 ImUserCache 获取最新信息，fallback 到 ContactInfo
    final userCache = ref.watch(cachedUserCacheProvider(contact.userBareJid));
    final displayNickname = (userCache?.nickname?.isNotEmpty ?? false)
        ? userCache!.nickname!
        : contact.nickname;
    final displayAvatar = userCache?.avatar ?? contact.avatar;

    return ListTile(
      leading: ImAvatar(
        bareJid: contact.userBareJid,
        name: displayNickname,
        avatarUrl: displayAvatar,
        size: 44,
      ),
      title: Text(
        displayNickname,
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
