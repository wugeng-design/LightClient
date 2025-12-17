import 'package:flutter/material.dart';
import '../../theme/im_design_tokens.dart';
import 'im_avatar.dart';

/// 群聊头像组件 - Phase 13
///
/// 功能:
/// - 多头像组合显示 (最多 9 人)
/// - 类似微信群头像的网格布局
/// - 支持三种尺寸 (small/medium/large)
///
/// 布局规则:
/// - 1 人: 单头像
/// - 2 人: 左右并排
/// - 3 人: 上 2 下 1 居中
/// - 4 人: 2x2 网格
/// - 5-9 人: 3x3 网格 (空位留白)
class ImGroupAvatar extends StatelessWidget {
  const ImGroupAvatar({
    super.key,
    required this.roomBareJid,
    required this.members,
    this.size,
  });

  /// 群组 bareJid (用于生成默认头像颜色)
  final String roomBareJid;

  /// 成员列表 (包含 jidLocalpart, avatarUrl, name)
  final List<GroupAvatarMember> members;

  /// 整体尺寸 (null 时使用 medium)
  final double? size;

  /// 命名构造函数: 小尺寸
  const ImGroupAvatar.small({
    super.key,
    required this.roomBareJid,
    required this.members,
  }) : size = ImDesignTokens.avatarSizeSmall;

  /// 命名构造函数: 中尺寸
  const ImGroupAvatar.medium({
    super.key,
    required this.roomBareJid,
    required this.members,
  }) : size = ImDesignTokens.avatarSizeMedium;

  /// 命名构造函数: 大尺寸
  const ImGroupAvatar.large({
    super.key,
    required this.roomBareJid,
    required this.members,
  }) : size = ImDesignTokens.avatarSizeLarge;

  @override
  Widget build(BuildContext context) {
    final avatarSize = size ?? ImDesignTokens.avatarSizeMedium;
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 没有成员时显示默认群头像
    if (members.isEmpty) {
      return _buildDefaultGroupIcon(avatarSize, colors);
    }

    // 只有 1 个成员时显示单头像
    if (members.length == 1) {
      return ImAvatar(
        bareJid: members[0].jidLocalpart,
        avatarUrl: members[0].avatarUrl,
        name: members[0].name,
        size: avatarSize,
      );
    }

    // 多成员网格布局
    // 使用 roomBareJid + 成员数量作为 key，避免不必要的重建抖动
    return ClipRRect(
      key: ValueKey('group_avatar_${roomBareJid}_${members.length}'),
      borderRadius: ImDesignTokens.borderRadiusRound,
      child: Container(
        width: avatarSize,
        height: avatarSize,
        color: colors.surfaceVariant,
        child: _buildMemberGrid(avatarSize),
      ),
    );
  }

  /// 构建成员网格
  Widget _buildMemberGrid(double totalSize) {
    final memberCount = members.length.clamp(1, 9);
    final gridConfig = _getGridConfig(memberCount);
    final itemSize = totalSize / gridConfig.columns;
    final gap = 1.0; // 间隔

    // 取前 9 个成员
    final displayMembers = members.take(9).toList();

    return Center(
      child: Wrap(
        spacing: gap,
        runSpacing: gap,
        alignment: WrapAlignment.center,
        children: List.generate(displayMembers.length, (index) {
          final member = displayMembers[index];
          final effectiveSize = itemSize - gap;

          return SizedBox(
            width: effectiveSize,
            height: effectiveSize,
            child: _buildMiniAvatar(member, effectiveSize),
          );
        }),
      ),
    );
  }

  /// 构建小头像
  Widget _buildMiniAvatar(GroupAvatarMember member, double size) {
    return ImAvatar(
      bareJid: member.jidLocalpart,
      avatarUrl: member.avatarUrl,
      name: member.name,
      size: size,
    );
  }

  /// 构建默认群图标
  Widget _buildDefaultGroupIcon(double size, ImColorScheme colors) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.15),
        borderRadius: ImDesignTokens.borderRadiusRound,
      ),
      child: Icon(
        Icons.group,
        size: size * 0.5,
        color: colors.primary,
      ),
    );
  }

  /// 获取网格配置
  _GridConfig _getGridConfig(int memberCount) {
    if (memberCount <= 2) {
      return const _GridConfig(columns: 2, rows: 1);
    } else if (memberCount <= 4) {
      return const _GridConfig(columns: 2, rows: 2);
    } else {
      return const _GridConfig(columns: 3, rows: 3);
    }
  }
}

/// 网格配置
class _GridConfig {
  const _GridConfig({required this.columns, required this.rows});
  final int columns;
  final int rows;
}

/// 群头像成员数据
class GroupAvatarMember {
  const GroupAvatarMember({
    required this.jidLocalpart,
    this.avatarUrl,
    this.name,
  });

  /// JID 本地部分（如 "123"，从 memberJid 提取）
  final String jidLocalpart;

  /// 头像URL
  final String? avatarUrl;

  /// 用户名 (用于占位符)
  final String? name;
}
