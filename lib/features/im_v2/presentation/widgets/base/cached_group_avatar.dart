/// 缓存群头像组件
///
/// 使用预生成的九宫格图片，避免每次渲染都重新组装
///
/// 功能：
/// - 懒加载：首次显示时生成并缓存
/// - 本地缓存：后续直接读取缓存图片
/// - 占位符：加载中显示默认图标
///
/// 与 ImGroupAvatar 的区别：
/// - ImGroupAvatar: 每次都动态组装九宫格（适合少量使用）
/// - CachedGroupAvatar: 使用预生成的缓存图片（适合列表场景）
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/group/group_avatar_provider.dart';
import '../../theme/im_design_tokens.dart';

/// 缓存群头像组件
class CachedGroupAvatar extends ConsumerWidget {
  const CachedGroupAvatar({
    super.key,
    required this.roomBareJid,
    this.size,
  });

  /// 群组 bareJid
  final String roomBareJid;

  /// 整体尺寸 (null 时使用 medium)
  final double? size;

  /// 命名构造函数: 小尺寸
  const CachedGroupAvatar.small({
    super.key,
    required this.roomBareJid,
  }) : size = ImDesignTokens.avatarSizeSmall;

  /// 命名构造函数: 中尺寸
  const CachedGroupAvatar.medium({
    super.key,
    required this.roomBareJid,
  }) : size = ImDesignTokens.avatarSizeMedium;

  /// 命名构造函数: 大尺寸
  const CachedGroupAvatar.large({
    super.key,
    required this.roomBareJid,
  }) : size = ImDesignTokens.avatarSizeLarge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatarSize = size ?? ImDesignTokens.avatarSizeMedium;
    final colors = ImDesignTokens.colorSchemeOf(context);
    final devicePixelRatio = MediaQuery.of(context).devicePixelRatio;

    // 获取缓存的群头像
    final avatarPathAsync = ref.watch(groupAvatarProvider(GroupAvatarParams(
      groupBareJid: roomBareJid,
      targetSize: avatarSize,
      devicePixelRatio: devicePixelRatio,
    )));

    return ClipRRect(
      borderRadius: ImDesignTokens.borderRadiusRound,
      child: SizedBox(
        width: avatarSize,
        height: avatarSize,
        child: avatarPathAsync.when(
          data: (path) {
            if (path != null && File(path).existsSync()) {
              return Image.file(
                File(path),
                width: avatarSize,
                height: avatarSize,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    _buildDefaultIcon(avatarSize, colors),
              );
            }
            return _buildDefaultIcon(avatarSize, colors);
          },
          loading: () => _buildLoadingPlaceholder(avatarSize, colors),
          error: (error, stackTrace) => _buildDefaultIcon(avatarSize, colors),
        ),
      ),
    );
  }

  /// 构建加载中占位符
  Widget _buildLoadingPlaceholder(double size, ImColorScheme colors) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: SizedBox(
          width: size * 0.4,
          height: size * 0.4,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: colors.textTertiary,
          ),
        ),
      ),
    );
  }

  /// 构建默认群图标
  Widget _buildDefaultIcon(double size, ImColorScheme colors) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.group,
        size: size * 0.5,
        color: colors.primary,
      ),
    );
  }
}
