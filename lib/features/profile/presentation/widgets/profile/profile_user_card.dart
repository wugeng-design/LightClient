import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/core.dart';

/// 个人中心页面顶部渐变背景 + 用户信息
///
/// 基于 Figma 设计稿 (1282:10228)
/// 无卡片边框，用户信息直接显示在渐变背景上
class ProfileUserCard extends ConsumerWidget {
  const ProfileUserCard({
    super.key,
    required this.theme,
    required this.l10n,
  });

  final AppThemeExtension theme;
  final AppLocalizations l10n;

  // Figma 设计稿颜色常量
  static const _textDark = Color(0xFF222222);
  static const _genderFemale = Color(0xFFFD5D60); // 女性粉色

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      // Figma: 渐变背景高度 212px，但用户信息区域 top: 54px (状态栏)
      height: 212,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF166FFF).withValues(alpha: 0.5),
            const Color(0xFFF6F7FB),
          ],
        ),
      ),
      child: _buildUserInfo(context, ref),
    );
  }

  /// 构建用户信息区域 - Figma: padding 20px 水平, 40px 垂直
  Widget _buildUserInfo(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);

    return InkWell(
      onTap: () => context.push('/edit-profile'),
      child: Padding(
        // Figma: item 区域 padding 20px 水平, 40px 垂直
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        child: Row(
          children: [
            // 头像 - Figma: 60x60, 圆角 8px, 无边框
            AvatarWidget(
              imageUrl: user?.avatar,
              name: user?.nickname ?? '',
              size: 60,
              borderRadius: 8,
            ),
            // Figma: 头像和文字间距 12px
            const SizedBox(width: 12),

            // 用户信息 - Figma: 高度 56px，垂直居中
            Expanded(
              child: SizedBox(
                height: 56,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 昵称 + 性别图标 - Figma: 17px Medium
                    Row(
                      children: [
                        Text(
                          user?.nickname ?? l10n.notLoggedIn,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: _textDark,
                          ),
                        ),
                        // Figma: 性别图标间距 8px
                        const SizedBox(width: 8),
                        // 性别图标 - Figma: 14x14
                        if (user?.gender != null)
                          Icon(
                            _getGenderIcon(user?.gender),
                            size: 14,
                            color: _getGenderColor(user?.gender),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // 右箭头 - Figma: 14x14
            const Icon(
              Icons.chevron_right,
              size: 14,
              color: _textDark,
            ),
          ],
        ),
      ),
    );
  }

  /// 根据性别返回对应的图标
  IconData _getGenderIcon(Gender? gender) {
    switch (gender) {
      case Gender.male:
        return Icons.male;
      case Gender.female:
        return Icons.female;
      default:
        return Icons.person_outline;
    }
  }

  /// 根据性别返回对应的颜色 - Figma: 女性 #FD5D60
  Color _getGenderColor(Gender? gender) {
    switch (gender) {
      case Gender.male:
        return const Color(0xFF4A90E2); // 蓝色
      case Gender.female:
        return _genderFemale; // Figma: #FD5D60
      default:
        return _textDark;
    }
  }
}
