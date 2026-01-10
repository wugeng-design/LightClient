/// Debug 连接表单组件
///
/// 显示 JID、密码、连接地址输入框和连接按钮
/// 功能增强：
/// - 从当前登录用户获取 JID 和 IM Token
/// - 密码显示/隐藏
/// - 输入验证
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/auth/di/auth_dependency_injection.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart'
    show ConnectionState;
import 'package:arise_edx/features/im_v2/presentation/providers/connection/connection_provider.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/user/im_session_provider.dart';

/// 连接表单组件
class DebugConnectionForm extends ConsumerStatefulWidget {
  const DebugConnectionForm({
    super.key,
    required this.jidController,
    required this.passwordController,
    required this.wsUrlController,
    required this.connectionState,
    required this.onConnect,
  });

  final TextEditingController jidController;
  final TextEditingController passwordController;
  final TextEditingController wsUrlController;
  final ImConnectionState connectionState;
  final VoidCallback onConnect;

  @override
  ConsumerState<DebugConnectionForm> createState() => _DebugConnectionFormState();
}

class _DebugConnectionFormState extends ConsumerState<DebugConnectionForm> {
  bool _obscurePassword = true;
  bool _isLoadingToken = false;
  final _formKey = GlobalKey<FormState>();

  // XMPP 服务器配置
  static const _xmppServer = '114.55.60.47';
  static const _webWsUrl = 'wss://$_xmppServer:5443/ws';

  @override
  Widget build(BuildContext context) {
    final isConnecting = widget.connectionState.status == ConnectionState.connecting;
    final theme = Theme.of(context);
    final session = ref.watch(imSessionProvider);

    return Form(
      key: _formKey,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 标题
            Row(
              children: [
                Icon(Icons.dns, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                const Text(
                  'XMPP 连接配置',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 从当前用户获取配置
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '快速填充',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: session != null && !_isLoadingToken
                                ? _loadCurrentUserCredentials
                                : null,
                            icon: _isLoadingToken
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.person, size: 18),
                            label: Text(
                              session != null
                                  ? '使用当前用户 (${session.userBareJid.split('@').first})'
                                  : '请先登录业务系统',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (session == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '提示：需要先在业务系统登录，才能获取 IM 凭证',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // JID 输入
            TextFormField(
              controller: widget.jidController,
              decoration: InputDecoration(
                labelText: 'JID',
                hintText: 'user@server',
                prefixIcon: const Icon(Icons.person),
                border: const OutlineInputBorder(),
                helperText: '格式: username@domain',
              ),
              enabled: !isConnecting,
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return '请输入 JID';
                }
                if (!value.contains('@')) {
                  return 'JID 格式不正确，应包含 @';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // 密码输入
            TextFormField(
              controller: widget.passwordController,
              decoration: InputDecoration(
                labelText: '密码',
                prefixIcon: const Icon(Icons.lock),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(_obscurePassword
                      ? Icons.visibility_off
                      : Icons.visibility),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              obscureText: _obscurePassword,
              enabled: !isConnecting,
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return '请输入密码';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // 连接地址输入
            TextFormField(
              controller: widget.wsUrlController,
              decoration: InputDecoration(
                labelText: '连接地址',
                hintText: kIsWeb ? 'wss://server:5443/ws' : 'server.domain.com',
                prefixIcon: const Icon(Icons.link),
                border: const OutlineInputBorder(),
                helperText: kIsWeb
                    ? 'Web 端使用 ws:// 或 wss:// 协议'
                    : 'Native 端使用纯域名/IP（TCP 5222）',
              ),
              enabled: !isConnecting,
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return '请输入连接地址';
                }
                // Web 端验证 ws/wss 协议
                if (kIsWeb &&
                    !value.startsWith('ws://') &&
                    !value.startsWith('wss://')) {
                  return 'Web 端应使用 ws:// 或 wss:// 协议';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),

            // 连接按钮
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: isConnecting
                    ? null
                    : () {
                        if (_formKey.currentState!.validate()) {
                          widget.onConnect();
                        }
                      },
                icon: isConnecting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: Text(isConnecting ? '连接中...' : '连接'),
                style: ElevatedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),

            // 错误信息
            if (widget.connectionState.errorMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.connectionState.errorMessage!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // 连接说明
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '调试说明',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '• 此页面用于测试 XMPP 连接和消息收发\n'
                    '• 消息不会存储到真实数据库\n'
                    '• 事件日志可在「日志」Tab 查看\n'
                    '• 统计数据可在「统计」Tab 查看',
                    style: TextStyle(fontSize: 12, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    // 延迟到下一帧，确保 ref 可用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initFormWithCachedData();
    });
  }

  /// 使用缓存数据初始化表单
  void _initFormWithCachedData() {
    final session = ref.read(imSessionProvider);
    final lastToken = ref.read(lastUsedImTokenProvider);

    // 如果有 session，填充 JID 和连接地址
    if (session != null) {
      if (widget.jidController.text.isEmpty) {
        widget.jidController.text = session.userBareJid;
      }
      if (widget.wsUrlController.text.isEmpty) {
        widget.wsUrlController.text = kIsWeb ? _webWsUrl : _xmppServer;
      }
    }

    // 如果有缓存的 token，填充密码
    if (lastToken != null && widget.passwordController.text.isEmpty) {
      widget.passwordController.text = lastToken;
    }
  }

  /// 从当前登录用户获取 JID 和 IM Token
  Future<void> _loadCurrentUserCredentials() async {
    final session = ref.read(imSessionProvider);
    if (session == null) return;

    setState(() => _isLoadingToken = true);

    try {
      // 获取 IM Token
      final authDatasource = ref.read(authRemoteDatasourceProvider);
      final tokenResult = await authDatasource.getImToken();

      // 缓存 token（供下次使用）
      ref.read(lastUsedImTokenProvider.notifier).state = tokenResult.token;

      // 填充表单
      widget.jidController.text = session.userBareJid;
      widget.passwordController.text = tokenResult.token;
      widget.wsUrlController.text = kIsWeb ? _webWsUrl : _xmppServer;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已填充当前用户凭证（Token 已缓存）'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('获取 IM Token 失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingToken = false);
      }
    }
  }
}
