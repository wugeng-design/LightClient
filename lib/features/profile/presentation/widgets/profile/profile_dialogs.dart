import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/core.dart';
import '../../../../../core/themes/state/theme_provider.dart';
import '../../../../../shared/widgets/overlay/app_alert.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../im_v2/presentation/providers/user/im_session_provider.dart'
    show imUserIdProvider;

/// 个人中心页面对话框集合
class ProfileDialogs {
  ProfileDialogs._();

  /// 显示退出登录确认对话框
  static Future<void> showLogoutDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final confirmed = await AppAlert.confirm(
      context,
      title: l10n.logoutTitle,
      content: l10n.logoutMessage,
      cancelText: l10n.cancel,
      confirmText: l10n.confirm,
      isDangerous: true,
    );

    if (confirmed) {
      ref.read(authProvider.notifier).logout();
    }
  }

  /// 显示语言选择对话框
  static void showLanguageDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    final currentLocale = ref.read(localeProvider);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.selectLanguage),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<String>(
              groupValue: currentLocale.languageCode,
              onChanged: (String? value) {
                if (value == 'zh') {
                  ref
                      .read(localeProvider.notifier)
                      .changeLocale(const Locale('zh', 'CN'));
                } else if (value == 'en') {
                  ref
                      .read(localeProvider.notifier)
                      .changeLocale(const Locale('en', 'US'));
                }
                Navigator.of(context).pop();
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text(l10n.languageChinese),
                    leading: Radio<String>(value: 'zh'),
                    onTap: () {
                      ref
                          .read(localeProvider.notifier)
                          .changeLocale(const Locale('zh', 'CN'));
                      Navigator.of(context).pop();
                    },
                  ),
                  ListTile(
                    title: Text(l10n.languageEnglish),
                    leading: Radio<String>(value: 'en'),
                    onTap: () {
                      ref
                          .read(localeProvider.notifier)
                          .changeLocale(const Locale('en', 'US'));
                      Navigator.of(context).pop();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 显示主题选择对话框
  static void showThemeDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    final themeState = ref.read(themeProvider);
    final currentThemeMode = themeState.themeMode;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.selectTheme),
        content: RadioGroup<ThemeMode>(
          groupValue: currentThemeMode,
          onChanged: (ThemeMode? value) {
            if (value == null) return;
            switch (value) {
              case ThemeMode.light:
                ref.read(themeProvider.notifier).setLightTheme();
              case ThemeMode.dark:
                ref.read(themeProvider.notifier).setDarkTheme();
              case ThemeMode.system:
                ref.read(themeProvider.notifier).setSystemTheme();
            }
            Navigator.of(context).pop();
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(l10n.themeLight),
                leading: Radio<ThemeMode>(value: ThemeMode.light),
                onTap: () {
                  ref.read(themeProvider.notifier).setLightTheme();
                  Navigator.of(context).pop();
                },
              ),
              // 深色模式和跟随系统已隐藏
              // ListTile(
              //   title: Text(l10n.themeDark),
              //   leading: Radio<ThemeMode>(value: ThemeMode.dark),
              //   onTap: () {
              //     ref.read(themeProvider.notifier).setDarkTheme();
              //     Navigator.of(context).pop();
              //   },
              // ),
              // ListTile(
              //   title: Text(l10n.themeSystem),
              //   leading: Radio<ThemeMode>(value: ThemeMode.system),
              //   onTap: () {
              //     ref.read(themeProvider.notifier).setSystemTheme();
              //     Navigator.of(context).pop();
              //   },
              // ),
            ],
          ),
        ),
      ),
    );
  }

  /// 显示清理缓存对话框
  static void showClearCacheDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    showDialog(
      context: context,
      builder: (context) => _ClearCacheDialog(ref: ref, l10n: l10n),
    );
  }

  /// 显示清理所有数据对话框（仅 Debug 模式）
  static void showClearAllDataDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    showDialog(
      context: context,
      builder: (context) => _ClearAllDataDialog(ref: ref, l10n: l10n),
    );
  }

  /// 显示删除账号确认对话框
  static void showDeleteAccountDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => _DeleteAccountDialog(ref: ref, l10n: l10n),
    );
  }
}

/// 缓存清理对话框
class _ClearCacheDialog extends StatefulWidget {
  final WidgetRef ref;
  final AppLocalizations l10n;

  const _ClearCacheDialog({required this.ref, required this.l10n});

  @override
  State<_ClearCacheDialog> createState() => _ClearCacheDialogState();
}

class _ClearCacheDialogState extends State<_ClearCacheDialog> {
  StorageUsage? _usage;
  bool _isLoading = true;
  bool _isClearing = false;

  @override
  void initState() {
    super.initState();
    _loadCacheSize();
  }

  Future<void> _loadCacheSize() async {
    try {
      final storageManager = StorageManager();
      final usage = await storageManager.getTotalStorageUsage();
      if (mounted) {
        setState(() {
          _usage = usage;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _clearCache() async {
    setState(() {
      _isClearing = true;
    });

    try {
      final storageManager = StorageManager();

      // 清理用户缓存
      final authState = widget.ref.read(authProvider);
      final userId = authState.user?.id;
      if (userId != null && userId > 0) {
        await storageManager.clearUserCache(userId);
      }

      // 清理 IM 缓存
      // v21: 使用 userId（由 ImSession 提供）作为缓存隔离键
      final imUserId = widget.ref.read(imUserIdProvider);
      if (imUserId > 0) {
        await storageManager.clearImCache(imUserId);
      }

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.l10n.cacheCleared),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isClearing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${widget.l10n.clearCacheFailed}: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.l10n.clearCache),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.l10n.clearCacheMessage),
          const SizedBox(height: 16),
          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else if (_usage != null)
            _buildCacheInfo()
          else
            Text(widget.l10n.cacheCalculationFailed),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isClearing ? null : () => Navigator.of(context).pop(),
          child: Text(widget.l10n.cancel),
        ),
        TextButton(
          onPressed: _isClearing || _isLoading ? null : _clearCache,
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: _isClearing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.l10n.clearCache),
        ),
      ],
    );
  }

  Widget _buildCacheInfo() {
    final usage = _usage!;
    // v21: imSize 已移除，IM 数据包含在 usersSize 中
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildCacheRow(widget.l10n.userCache, usage.formatSize(usage.usersSize)),
        const SizedBox(height: 4),
        _buildCacheRow(widget.l10n.otherCache, usage.formatSize(usage.hiveSize)),
        const Divider(height: 16),
        _buildCacheRow(
          widget.l10n.totalCache,
          usage.formatSize(usage.totalSize),
          isBold: true,
        ),
      ],
    );
  }

  Widget _buildCacheRow(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: isBold ? const TextStyle(fontWeight: FontWeight.bold) : null,
        ),
        Text(
          value,
          style: isBold ? const TextStyle(fontWeight: FontWeight.bold) : null,
        ),
      ],
    );
  }
}

/// 清理所有数据对话框（仅 Debug 模式）
class _ClearAllDataDialog extends StatefulWidget {
  final WidgetRef ref;
  final AppLocalizations l10n;

  const _ClearAllDataDialog({required this.ref, required this.l10n});

  @override
  State<_ClearAllDataDialog> createState() => _ClearAllDataDialogState();
}

class _ClearAllDataDialogState extends State<_ClearAllDataDialog> {
  bool _isClearing = false;

  Future<void> _clearAllData() async {
    setState(() {
      _isClearing = true;
    });

    try {
      final storageManager = StorageManager();

      // 清理所有数据（用户数据 + IM 数据 + Hive）
      await storageManager.clearAllData();

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.l10n.allDataCleared),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isClearing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${widget.l10n.clearCacheFailed}: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.warning, color: Colors.red),
          const SizedBox(width: 8),
          Text(widget.l10n.clearAllData),
        ],
      ),
      content: Text(widget.l10n.clearAllDataMessage),
      actions: [
        TextButton(
          onPressed: _isClearing ? null : () => Navigator.of(context).pop(),
          child: Text(widget.l10n.cancel),
        ),
        TextButton(
          onPressed: _isClearing ? null : _clearAllData,
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: _isClearing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.l10n.confirm),
        ),
      ],
    );
  }
}

/// 删除账号确认对话框
class _DeleteAccountDialog extends StatefulWidget {
  final WidgetRef ref;
  final AppLocalizations l10n;

  const _DeleteAccountDialog({required this.ref, required this.l10n});

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _controller = TextEditingController();
  bool _isDeleting = false;
  bool _isValid = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_validateInput);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _validateInput() {
    setState(() {
      _isValid = _controller.text.trim().toLowerCase() ==
          widget.l10n.deleteAccountConfirmWord.toLowerCase();
    });
  }

  Future<void> _deleteAccount() async {
    if (!_isValid) return;

    setState(() {
      _isDeleting = true;
    });

    try {
      await widget.ref.read(authProvider.notifier).deleteAccount();

      if (mounted) {
        Navigator.of(context).pop();
        // 跳转到登录页由 auth_provider 的状态变化自动触发
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${widget.l10n.deleteAccountFailed}: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
          const SizedBox(width: 8),
          Text(widget.l10n.deleteAccountTitle),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.l10n.deleteAccountWarning,
            style: const TextStyle(height: 1.5),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            enabled: !_isDeleting,
            decoration: InputDecoration(
              hintText: widget.l10n.deleteAccountInputHint,
              border: const OutlineInputBorder(),
              errorText: _controller.text.isNotEmpty && !_isValid
                  ? widget.l10n.deleteAccountInputMismatch
                  : null,
            ),
            autofocus: true,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isDeleting ? null : () => Navigator.of(context).pop(),
          child: Text(widget.l10n.cancel),
        ),
        TextButton(
          onPressed: _isDeleting || !_isValid ? null : _deleteAccount,
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: _isDeleting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.l10n.deleteAccountConfirm),
        ),
      ],
    );
  }
}
