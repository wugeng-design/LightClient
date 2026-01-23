import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/avatar/avatar_cache_provider.dart';
import '../../providers/avatar/group_avatar_provider.dart';
import '../../theme/im_design_tokens.dart';

/// IM 头像组件
///
/// 功能:
/// - 显示用户/群组头像
/// - 支持三种尺寸 (small/medium/large)
/// - 支持占位符 (用户名首字母 + 随机背景色)
/// - 支持群名头像模式 (显示群名前几个字符)
/// - 支持在线状态指示器
/// - 圆形头像
/// - 统一缓存管理（每个会话一个文件夹，按尺寸存储）
class ImAvatar extends ConsumerWidget {
  const ImAvatar({
    super.key,
    required this.bareJid,
    this.avatarUrl,
    this.name,
    this.size,
    this.showOnlineStatus = false,
    this.isOnline = false,
    this.isGroupNameAvatar = false,
    this.useGroupGridAvatar = false,
    this.showUnreadDot = false,
  });

  /// bareJid 标识符（用于生成占位符颜色和缓存键）
  ///
  /// 可以传入完整 bareJid（如 `user@domain`）或 jidLocalpart（如 `user`）
  final String bareJid;

  /// 头像URL（null时显示占位符）
  final String? avatarUrl;

  /// 用户名（用于占位符首字母）
  final String? name;

  /// 尺寸（null时使用medium）
  final double? size;

  /// 是否显示在线状态
  final bool showOnlineStatus;

  /// 是否在线
  final bool isOnline;

  /// 是否为群名头像模式
  ///
  /// 为 true 时，占位符显示群名的前 2-4 个字符（而非单字符）
  /// 适用于群聊头像，群名不变时头像不会闪烁
  final bool isGroupNameAvatar;

  /// 是否使用九宫格群头像
  ///
  /// 为 true 时，从群成员数据合成九宫格头像
  /// 优先级：avatarUrl > groupGridAvatar > placeholder
  final bool useGroupGridAvatar;

  /// 是否显示未读红点
  ///
  /// 为 true 时，在头像右上角显示红点
  final bool showUnreadDot;

  /// 命名构造函数：小尺寸
  const ImAvatar.small({
    super.key,
    required this.bareJid,
    this.avatarUrl,
    this.name,
    this.showOnlineStatus = false,
    this.isOnline = false,
    this.isGroupNameAvatar = false,
    this.useGroupGridAvatar = false,
    this.showUnreadDot = false,
  }) : size = ImDesignTokens.avatarSizeSmall;

  /// 命名构造函数：中尺寸
  const ImAvatar.medium({
    super.key,
    required this.bareJid,
    this.avatarUrl,
    this.name,
    this.showOnlineStatus = false,
    this.isOnline = false,
    this.isGroupNameAvatar = false,
    this.useGroupGridAvatar = false,
    this.showUnreadDot = false,
  }) : size = ImDesignTokens.avatarSizeMedium;

  /// 命名构造函数：大尺寸
  const ImAvatar.large({
    super.key,
    required this.bareJid,
    this.avatarUrl,
    this.name,
    this.showOnlineStatus = false,
    this.isOnline = false,
    this.isGroupNameAvatar = false,
    this.useGroupGridAvatar = false,
    this.showUnreadDot = false,
  }) : size = ImDesignTokens.avatarSizeLarge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatarSize = size ?? ImDesignTokens.avatarSizeMedium;
    final colors = ImDesignTokens.colorSchemeOf(context);

    return SizedBox(
      width: avatarSize,
      height: avatarSize,
      child: Stack(
        clipBehavior: Clip.none, // 允许红点超出边界
        children: [
          // 头像主体
          _buildAvatar(context, ref, avatarSize, colors),

          // 未读红点（右上角）
          if (showUnreadDot)
            Positioned(
              right: -2,
              top: -2,
              child: _buildUnreadDot(colors),
            ),

          // 在线状态指示器（右下角）
          if (showOnlineStatus)
            Positioned(
              right: 0,
              bottom: 0,
              child: _buildOnlineIndicator(avatarSize, colors),
            ),
        ],
      ),
    );
  }

  /// 构建头像主体
  Widget _buildAvatar(
    BuildContext context,
    WidgetRef ref,
    double avatarSize,
    ImColorScheme colors,
  ) {
    return ClipRRect(
      borderRadius: ImDesignTokens.borderRadiusRound,
      child: _buildAvatarContent(ref, avatarSize, colors),
    );
  }

  /// 构建头像内容
  ///
  /// 优先级：avatarUrl > 九宫格合成 > 占位符
  Widget _buildAvatarContent(WidgetRef ref, double avatarSize, ImColorScheme colors) {
    // 1. 优先使用 avatarUrl（如果有）
    if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      return _buildCachedImage(ref, avatarSize, colors);
    }

    // 2. 群头像九宫格模式
    if (useGroupGridAvatar) {
      return _buildGroupGridAvatar(ref, avatarSize, colors);
    }

    // 3. 默认占位符
    return _buildPlaceholder(avatarSize, colors);
  }

  /// 构建九宫格群头像
  Widget _buildGroupGridAvatar(WidgetRef ref, double avatarSize, ImColorScheme colors) {
    final cacheSize = (avatarSize * 2).toInt();

    final groupAvatarAsync = ref.watch(groupAvatarProvider(GroupAvatarParams(
      groupBareJid: bareJid,
      size: cacheSize,
    )));

    return groupAvatarAsync.when(
      data: (path) {
        if (path != null && File(path).existsSync()) {
          return Image.file(
            File(path),
            key: ValueKey('group_avatar_${bareJid}_$cacheSize'),
            width: avatarSize,
            height: avatarSize,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _buildPlaceholder(avatarSize, colors),
          );
        }
        // 没有合成结果时，使用群名占位符
        return _buildPlaceholder(avatarSize, colors);
      },
      loading: () => _buildPlaceholder(avatarSize, colors),
      error: (_, __) => _buildPlaceholder(avatarSize, colors),
    );
  }

  /// 构建缓存图片头像
  ///
  /// 缓存策略:
  /// - 统一缓存目录: im_avatars/{bareJid}/{size}.png
  /// - 不同尺寸独立缓存
  /// - 相同尺寸跨页面复用
  Widget _buildCachedImage(WidgetRef ref, double avatarSize, ImColorScheme colors) {
    // 使用实际显示尺寸（考虑 Retina）
    final cacheSize = (avatarSize * 2).toInt();

    final cachedPathAsync = ref.watch(avatarCacheProvider(AvatarCacheParams(
      bareJid: bareJid,
      url: avatarUrl!,
      size: cacheSize,
    )));

    return cachedPathAsync.when(
      data: (path) {
        if (path != null && File(path).existsSync()) {
          return Image.file(
            File(path),
            key: ValueKey('avatar_${bareJid}_$cacheSize'),
            width: avatarSize,
            height: avatarSize,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) =>
                _buildPlaceholder(avatarSize, colors),
          );
        }
        return _buildPlaceholder(avatarSize, colors);
      },
      loading: () => _buildPlaceholder(avatarSize, colors),
      error: (error, stackTrace) => _buildPlaceholder(avatarSize, colors),
    );
  }

  /// 构建占位符（首字母/群名 + 背景色）
  Widget _buildPlaceholder(double avatarSize, ImColorScheme colors) {
    final placeholderText = _getPlaceholderText();
    final backgroundColor = _getPlaceholderColor();

    // 群名头像字体稍小，以适应更多字符
    final fontSize = isGroupNameAvatar
        ? avatarSize * 0.28 // 群名头像字体为头像的 28%
        : avatarSize * 0.4; // 单字符字体为头像的 40%

    return Container(
      // 使用 bareJid + name 作为 key，群名不变时复用 widget 避免刷新抖动
      key: ValueKey('placeholder_${bareJid}_$name'),
      width: avatarSize,
      height: avatarSize,
      color: backgroundColor,
      alignment: Alignment.center,
      child: Text(
        placeholderText,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: ImDesignTokens.fontWeightMedium,
        ),
        textAlign: TextAlign.center,
        maxLines: isGroupNameAvatar ? 2 : 1,
        overflow: TextOverflow.clip,
      ),
    );
  }

  /// 获取占位符文本
  ///
  /// - 普通模式：用户名首字母
  /// - 群名头像模式：群名前 2-4 个字符
  String _getPlaceholderText() {
    if (name == null || name!.isEmpty) return '?';

    if (isGroupNameAvatar) {
      // 群名头像：取前 4 个字符
      final chars = name!.characters;
      final length = chars.length.clamp(1, 4);
      return chars.take(length).join(); // 使用 join() 而非 toString()
    }

    // 普通头像：取第一个字符
    final firstChar = name!.characters.first;
    return firstChar.toUpperCase();
  }

  /// 根据 bareJid 生成固定的占位符背景色
  Color _getPlaceholderColor() {
    // 预定义颜色列表（柔和的颜色）
    const colors = [
      Color(0xFF5B8FF9), // 蓝色
      Color(0xFF5AD8A6), // 青色
      Color(0xFF5D7092), // 灰蓝
      Color(0xFFF6BD16), // 黄色
      Color(0xFFE86452), // 红色
      Color(0xFF6DC8EC), // 浅蓝
      Color(0xFF945FB9), // 紫色
      Color(0xFFFF9845), // 橙色
      Color(0xFF1E9493), // 深青
      Color(0xFF6F5EF9), // 深紫
    ];

    // 根据 bareJid 哈希选择颜色
    final hash = bareJid.hashCode.abs();
    return colors[hash % colors.length];
  }

  /// 构建未读红点（微信风格）
  Widget _buildUnreadDot(ImColorScheme colors) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: colors.unreadDot,
        shape: BoxShape.circle,
      ),
    );
  }

  /// 构建在线状态指示器
  Widget _buildOnlineIndicator(double avatarSize, ImColorScheme colors) {
    final indicatorSize = avatarSize * 0.30; // 指示器为头像的 30%（从 25% 增大）

    return Container(
      width: indicatorSize,
      height: indicatorSize,
      decoration: BoxDecoration(
        color: isOnline ? colors.statusOnline : colors.statusOffline,
        shape: BoxShape.circle,
        border: Border.all(
          color: colors.surface,
          width: 2,
        ),
        // 添加阴影让指示器更突出
        boxShadow: [
          BoxShadow(
            color: (isOnline ? colors.statusOnline : colors.statusOffline)
                .withValues(alpha: 0.4),
            blurRadius: 4,
            spreadRadius: 1,
          ),
        ],
      ),
    );
  }
}
