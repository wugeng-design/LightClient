import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../providers/auth_provider.dart';

/// Auth Debug 页面
///
/// 用于测试和调试认证相关功能：
/// - Token 状态查看
/// - Token 刷新测试
/// - 认证信息展示
class AuthDebugPage extends ConsumerStatefulWidget {
  const AuthDebugPage({super.key});

  @override
  ConsumerState<AuthDebugPage> createState() => _AuthDebugPageState();
}

class _AuthDebugPageState extends ConsumerState<AuthDebugPage> {
  bool _isRefreshing = false;

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final authState = ref.watch(authProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        backgroundColor: theme.surface,
        elevation: 0,
        title: Text(
          'Auth Debug',
          style: AppTypography.titleMedium.copyWith(color: theme.textPrimary),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Token 状态卡片
          _buildTokenStatusCard(theme, authState),
          const SizedBox(height: 16),

          // 用户信息卡片
          _buildUserInfoCard(theme, authState),
          const SizedBox(height: 16),

          // 操作按钮
          _buildActionsCard(theme, authState),
        ],
      ),
    );
  }

  Widget _buildTokenStatusCard(AppThemeExtension theme, AuthState authState) {
    final expiresAt = authState.expiresAt;
    final now = DateTime.now();

    // 计算状态
    String statusText;
    Color statusColor;
    IconData statusIcon;

    if (expiresAt == null) {
      statusText = '未知';
      statusColor = Colors.grey;
      statusIcon = Icons.help_outline;
    } else {
      final remaining = expiresAt.difference(now);
      if (remaining.isNegative) {
        statusText = '已过期 ${_formatDuration(remaining.abs())}';
        statusColor = Colors.red;
        statusIcon = Icons.error_outline;
      } else if (remaining.inMinutes < 2) {
        statusText = '即将过期 ${_formatDuration(remaining)}';
        statusColor = Colors.orange;
        statusIcon = Icons.warning_amber_outlined;
      } else {
        statusText = '有效 ${_formatDuration(remaining)}';
        statusColor = Colors.green;
        statusIcon = Icons.check_circle_outline;
      }
    }

    return _buildCard(
      theme: theme,
      title: 'Token 状态',
      icon: Icons.token,
      children: [
        // 状态指示
        Row(
          children: [
            Icon(statusIcon, color: statusColor, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    statusText,
                    style: AppTypography.titleSmall.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (expiresAt != null)
                    Text(
                      '过期时间: ${_formatDateTime(expiresAt)}',
                      style: AppTypography.bodySmall.copyWith(
                        color: theme.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const Divider(height: 24),

        // Token 详情
        _buildInfoRow(theme, 'Access Token', _maskToken(authState.accessToken)),
        _buildInfoRow(theme, 'Refresh Token', _maskToken(authState.refreshToken)),
        _buildInfoRow(theme, '认证状态', authState.status.name),
        _buildInfoRow(theme, 'isTokenExpired', '${authState.isTokenExpired}'),
        _buildInfoRow(theme, 'isTokenExpiringSoon', '${authState.isTokenExpiringSoon}'),
      ],
    );
  }

  Widget _buildUserInfoCard(AppThemeExtension theme, AuthState authState) {
    final user = authState.user;

    return _buildCard(
      theme: theme,
      title: '用户信息',
      icon: Icons.person,
      children: [
        _buildInfoRow(theme, 'ID', '${user?.id ?? "N/A"}'),
        _buildInfoRow(theme, 'Email', user?.email ?? 'N/A'),
        _buildInfoRow(theme, 'Nickname', user?.nickname ?? 'N/A'),
        _buildInfoRow(theme, 'BareJid', user?.bareJid ?? 'N/A'),
        _buildInfoRow(theme, 'Active', '${user?.active ?? "N/A"}'),
        _buildInfoRow(theme, 'Roles', user?.roles.map((r) => r.name).join(', ') ?? 'N/A'),
      ],
    );
  }

  Widget _buildActionsCard(AppThemeExtension theme, AuthState authState) {
    return _buildCard(
      theme: theme,
      title: '操作',
      icon: Icons.build,
      children: [
        // 刷新 Token 按钮
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _isRefreshing ? null : _testRefreshToken,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 18),
            label: Text(_isRefreshing ? '刷新中...' : '测试 RefreshToken'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 刷新用户信息按钮
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _refreshUserInfo,
            icon: const Icon(Icons.person_outline, size: 18),
            label: const Text('刷新用户信息'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCard({
    required AppThemeExtension theme,
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: theme.shadow.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, color: theme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: AppTypography.titleSmall.copyWith(
                    color: theme.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Content
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(AppThemeExtension theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: AppTypography.bodySmall.copyWith(
                color: theme.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.bodySmall.copyWith(
                color: theme.textPrimary,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration duration) {
    if (duration.inHours > 0) {
      return '${duration.inHours}h ${duration.inMinutes % 60}m';
    } else if (duration.inMinutes > 0) {
      return '${duration.inMinutes}m ${duration.inSeconds % 60}s';
    } else {
      return '${duration.inSeconds}s';
    }
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }

  String _maskToken(String? token) {
    if (token == null || token.isEmpty) return 'N/A';
    if (token.length <= 20) return token;
    return '${token.substring(0, 10)}...${token.substring(token.length - 10)}';
  }

  Future<void> _testRefreshToken() async {
    final authState = ref.read(authProvider);

    setState(() => _isRefreshing = true);

    Logger.info('🧪 [DEBUG] 手动触发 refreshToken 测试');
    Logger.info('🧪 [DEBUG] 当前 expiresAt: ${authState.expiresAt}');
    Logger.info('🧪 [DEBUG] 当前 refreshToken: ${_maskToken(authState.refreshToken)}');

    try {
      await ref.read(authProvider.notifier).refreshToken();

      final newState = ref.read(authProvider);
      Logger.info('🧪 [DEBUG] 刷新后 expiresAt: ${newState.expiresAt}');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Token 刷新成功！新过期时间: ${_formatDateTime(newState.expiresAt!)}'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      Logger.error('🧪 [DEBUG] refreshToken 失败', error: e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Token 刷新失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _refreshUserInfo() async {
    Logger.info('🧪 [DEBUG] 手动触发用户信息刷新');

    try {
      await ref.read(authProvider.notifier).refreshUserInfo();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('用户信息刷新成功！'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      Logger.error('🧪 [DEBUG] 用户信息刷新失败', error: e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('用户信息刷新失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
