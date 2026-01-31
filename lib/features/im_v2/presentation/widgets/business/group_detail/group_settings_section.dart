/// 群设置区域 - Phase 群聊功能增强
///
/// 显示群聊设置开关：
/// - 消息免打扰
/// - 置顶聊天
/// - 保存到通讯录（Bookmark）
/// - 查找聊天记录
/// - 清空聊天记录
import 'package:flutter/material.dart';

import '../../../theme/im_design_tokens.dart';

/// 群设置区域
///
/// 复用 [ChatSettingsPage] 的开关样式
/// 通过回调将操作委托给父组件
class GroupSettingsSection extends StatelessWidget {
  const GroupSettingsSection({
    super.key,
    required this.colors,
    required this.isMuted,
    required this.isPinned,
    required this.isBookmarked,
    required this.onMutedChanged,
    required this.onPinnedChanged,
    required this.onBookmarkChanged,
    required this.onSearchTap,
    required this.onClearHistoryTap,
    required this.muteText,
    required this.pinText,
    required this.bookmarkText,
    required this.searchText,
    required this.clearHistoryText,
    this.isBookmarkLoading = false,
    this.onClassContactsTap,
    this.classContactsText,
    this.onAnnouncementTap,
    this.announcementText,
    this.groupName,
    this.groupNameLabel,
  });

  final ImColorScheme colors;

  /// 群聊名称
  final String? groupName;

  /// 群聊名称标签（i18n）
  final String? groupNameLabel;

  /// 是否静音
  final bool isMuted;

  /// 是否置顶
  final bool isPinned;

  /// 是否已保存到通讯录
  final bool isBookmarked;

  /// Bookmark 操作加载中
  final bool isBookmarkLoading;

  /// 静音开关回调
  final ValueChanged<bool> onMutedChanged;

  /// 置顶开关回调
  final ValueChanged<bool> onPinnedChanged;

  /// 保存到通讯录开关回调
  final ValueChanged<bool> onBookmarkChanged;

  /// 查找聊天记录点击回调
  final VoidCallback onSearchTap;

  /// 清空聊天记录点击回调
  final VoidCallback onClearHistoryTap;

  /// 查看班级成员点击回调（可选）
  final VoidCallback? onClassContactsTap;

  /// 群公告点击回调（可选，仅业务管理员可见）
  final VoidCallback? onAnnouncementTap;

  // i18n 文本
  final String muteText;
  final String pinText;
  final String bookmarkText;
  final String searchText;
  final String clearHistoryText;
  final String? classContactsText;
  final String? announcementText;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: colors.surface,
      child: Column(
        children: [
          // 群聊名称（显示完整群名，支持折行）
          if (groupName != null && groupNameLabel != null) ...[
            _buildInfoTile(
              label: groupNameLabel!,
              value: groupName!,
            ),
            _buildDivider(),
          ],
          // 消息免打扰 - 本期不做，隐藏
          // _buildSwitchTile(
          //   title: muteText,
          //   value: isMuted,
          //   onChanged: onMutedChanged,
          // ),
          // _buildDivider(),
          // 置顶聊天
          _buildSwitchTile(
            title: pinText,
            value: isPinned,
            onChanged: onPinnedChanged,
          ),
          _buildDivider(),
          // 保存到通讯录 - 功能暂时隐藏，仅在 Debug 页面显示状态
          // TODO: 服务器 Bookmark 功能完善后恢复显示
          // _buildSwitchTile(
          //   title: bookmarkText,
          //   value: isBookmarked,
          //   onChanged: isBookmarkLoading ? null : onBookmarkChanged,
          //   trailing: isBookmarkLoading
          //       ? const SizedBox(
          //           width: 24,
          //           height: 24,
          //           child: CircularProgressIndicator(strokeWidth: 2),
          //         )
          //       : null,
          // ),
          // _buildDivider(),
          // 查看班级成员（仅当有回调时显示）
          if (onClassContactsTap != null && classContactsText != null) ...[
            _buildNavigationTile(
              title: classContactsText!,
              onTap: onClassContactsTap!,
            ),
            _buildDivider(),
          ],
          // 群公告（仅业务管理员可见）
          if (onAnnouncementTap != null && announcementText != null) ...[
            _buildNavigationTile(
              title: announcementText!,
              onTap: onAnnouncementTap!,
            ),
            _buildDivider(),
          ],
          // 查找聊天记录
          _buildNavigationTile(
            title: searchText,
            onTap: onSearchTap,
          ),
          _buildDivider(),
          // 清空聊天记录（红色文字，无箭头）
          _buildDangerTile(
            title: clearHistoryText,
            onTap: onClearHistoryTap,
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Divider(height: 1, indent: 16, color: colors.divider);
  }

  /// 开关设置项
  Widget _buildSwitchTile({
    required String title,
    required bool value,
    required ValueChanged<bool>? onChanged,
    Widget? trailing,
  }) {
    return ListTile(
      title: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          color: colors.textPrimary,
        ),
      ),
      trailing: trailing ??
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            activeTrackColor: colors.primary.withValues(alpha: 0.5),
            activeThumbColor: colors.primary,
          ),
    );
  }

  /// 导航设置项
  Widget _buildNavigationTile({
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      title: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          color: colors.textPrimary,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: colors.textTertiary,
      ),
      onTap: onTap,
    );
  }

  /// 危险操作项（黑色文字，无箭头）
  Widget _buildDangerTile({
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      title: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          color: colors.textPrimary,
        ),
      ),
      onTap: onTap,
    );
  }

  /// 信息展示项（左侧标签，右侧值，支持多行）
  Widget _buildInfoTile({
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16,
                color: colors.textSecondary,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
