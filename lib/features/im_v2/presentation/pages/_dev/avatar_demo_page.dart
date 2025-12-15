import 'package:flutter/material.dart';
import '../../widgets/base/im_avatar.dart';
import '../../theme/im_design_tokens.dart';

/// Avatar 组件验证页面
///
/// 用于开发时快速验证 ImAvatar 组件的各种状态
class AvatarDemoPage extends StatelessWidget {
  const AvatarDemoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('ImAvatar 验证'),
        backgroundColor: colors.surface,
      ),
      body: ListView(
        padding: const EdgeInsets.all(ImDesignTokens.pagePadding),
        children: [
          _buildSection(
            '占位符 - 不同用户',
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                ImAvatar.medium(bareJid: 'user1', name: '张三'),
                ImAvatar.medium(bareJid: 'user2', name: '李四'),
                ImAvatar.medium(bareJid: 'user3', name: 'Alice'),
                ImAvatar.medium(bareJid: 'user4', name: 'Bob'),
              ],
            ),
          ),
          const SizedBox(height: ImDesignTokens.spacing24),
          _buildSection(
            '三种尺寸',
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                ImAvatar.small(bareJid: 'user5', name: '小'),
                ImAvatar.medium(bareJid: 'user6', name: '中'),
                ImAvatar.large(bareJid: 'user7', name: '大'),
              ],
            ),
          ),
          const SizedBox(height: ImDesignTokens.spacing24),
          _buildSection(
            '在线状态',
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                ImAvatar.medium(
                  bareJid: 'user8',
                  name: '在线',
                  showOnlineStatus: true,
                  isOnline: true,
                ),
                ImAvatar.medium(
                  bareJid: 'user9',
                  name: '离线',
                  showOnlineStatus: true,
                  isOnline: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: ImDesignTokens.spacing24),
          _buildSection(
            '网络图片（示例）',
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                ImAvatar.medium(
                  bareJid: 'user10',
                  name: '图片',
                  avatarUrl: 'https://picsum.photos/200',
                ),
                ImAvatar.medium(
                  bareJid: 'user11',
                  name: '失败',
                  avatarUrl: 'https://invalid-url',
                ),
              ],
            ),
          ),
          const SizedBox(height: ImDesignTokens.spacing24),
          _buildSection(
            'Emoji 用户名',
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                ImAvatar.medium(bareJid: 'user12', name: '😀开心'),
                ImAvatar.medium(bareJid: 'user13', name: '🎉庆祝'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: ImDesignTokens.fontSizeTitle,
            fontWeight: ImDesignTokens.fontWeightBold,
          ),
        ),
        const SizedBox(height: ImDesignTokens.spacing12),
        child,
      ],
    );
  }
}
