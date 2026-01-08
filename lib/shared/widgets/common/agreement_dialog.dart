import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_settings.dart';
import '../../../core/core.dart';
import '../../../core/storage/app_config_storage.dart';
import '../../../features/profile/presentation/pages/agreement_page.dart';

/// 首次启动协议弹窗
///
/// 功能：
/// - 首次启动时显示隐私政策和用户协议
/// - 用户必须同意后才能使用应用
/// - 提供查看协议详情的链接（内部管理，不依赖 Navigator）
/// - 不同意则退出应用
///
/// 实现说明：
/// 由于此弹窗在 MaterialApp.builder 中渲染（Navigator 之上），
/// 无法使用 Navigator.push 或 showDialog 跳转。
/// 因此采用 Stack + 状态管理方式，在弹窗内部切换显示协议详情。
///
/// 使用方式：
/// 1. 作为 Widget 直接嵌入（推荐）
/// 2. 通过 showDialog 显示
class AgreementDialog extends ConsumerStatefulWidget {
  const AgreementDialog({
    required this.onAgreed,
    this.isOverlay = true,
    super.key,
  });

  /// 用户同意后的回调
  final VoidCallback onAgreed;

  /// 是否作为叠加层使用（直接嵌入 Widget 树）
  /// false 时作为 AlertDialog 使用（通过 showDialog 显示）
  final bool isOverlay;

  @override
  ConsumerState<AgreementDialog> createState() => _AgreementDialogState();
}

class _AgreementDialogState extends ConsumerState<AgreementDialog> {
  /// 当前正在查看的协议类型（null 表示显示主弹窗）
  AgreementType? _viewingAgreementType;

  /// 是否显示退出确认弹窗
  bool _showingExitConfirm = false;

  @override
  Widget build(BuildContext context) {
    // 如果正在查看协议详情，显示协议页面
    if (_viewingAgreementType != null) {
      return _AgreementContentView(
        type: _viewingAgreementType!,
        onBack: () => setState(() => _viewingAgreementType = null),
      );
    }

    // 使用 Stack 叠加退出确认弹窗
    return Stack(
      children: [
        // 主弹窗
        _buildMainDialog(context),
        // 退出确认弹窗（覆盖在上层）
        if (_showingExitConfirm) _buildExitConfirmDialog(context),
      ],
    );
  }

  Widget _buildMainDialog(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    // 使用 ConstrainedBox 限制最大宽度，避免大屏幕上弹窗过宽
    // Material Design 3 Dialog 推荐最大宽度: 560dp
    final dialogContent = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 32),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000), // 10% black
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 标题
          Text(
            l10n.agreementDialogTitle,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: theme.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          // 内容
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 14,
                color: theme.textSecondary,
                height: 1.6,
              ),
              children: [
                TextSpan(text: l10n.agreementDialogContent.split('《')[0]),
                TextSpan(
                  text: '《${l10n.userAgreement}》',
                  style: TextStyle(
                    color: theme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _openAgreement(AgreementType.user),
                ),
                TextSpan(text: l10n.agreementDialogAnd),
                TextSpan(
                  text: '《${l10n.privacyPolicy}》',
                  style: TextStyle(
                    color: theme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _openAgreement(AgreementType.privacy),
                ),
                TextSpan(
                  text: l10n.agreementDialogContent.contains('方可使用')
                      ? '后，方可使用本应用。'
                      : ' before using this app.',
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          // 同意按钮
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              onPressed: _onAgree,
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                l10n.agreementDialogAgree,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // 不同意按钮
          SizedBox(
            width: double.infinity,
            height: 44,
            child: TextButton(
              onPressed: _onDisagree,
              style: TextButton.styleFrom(
                foregroundColor: theme.textSecondary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                l10n.agreementDialogDisagree,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
        ],
      ),
      ),
    );

    if (widget.isOverlay) {
      return Center(child: dialogContent);
    }

    // 作为 AlertDialog 使用时的包装
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        child: dialogContent,
      ),
    );
  }

  void _openAgreement(AgreementType type) {
    setState(() => _viewingAgreementType = type);
  }

  Future<void> _onAgree() async {
    await AppConfigStorage.saveAgreementAccepted(true);
    widget.onAgreed();
  }

  void _onDisagree() {
    setState(() => _showingExitConfirm = true);
  }

  /// 构建退出确认弹窗（不依赖 Overlay.of，作为 Widget 直接渲染）
  Widget _buildExitConfirmDialog(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    return Positioned.fill(
      child: Material(
        color: Colors.black54,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 40),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.agreementDialogMustAgree,
                    style: TextStyle(
                      fontSize: 16,
                      color: theme.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => setState(() => _showingExitConfirm = false),
                        child: Text(
                          l10n.cancel,
                          style: TextStyle(color: theme.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 16),
                      TextButton(
                        onPressed: () => exit(0),
                        child: Text(
                          l10n.agreementDialogExit,
                          style: TextStyle(color: theme.error),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 协议内容查看视图（内嵌在弹窗中，不依赖 Navigator）
class _AgreementContentView extends ConsumerStatefulWidget {
  const _AgreementContentView({
    required this.type,
    required this.onBack,
  });

  final AgreementType type;
  final VoidCallback onBack;

  @override
  ConsumerState<_AgreementContentView> createState() =>
      _AgreementContentViewState();
}

class _AgreementContentViewState extends ConsumerState<_AgreementContentView> {
  String? _content;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAgreement();
  }

  Future<void> _loadAgreement() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final dio = ref.read(dioProvider);
      final response = await dio.get<String>(
        widget.type.endpoint,
        options: Options(responseType: ResponseType.plain),
      );

      final content = response.data;
      if (content == null || content.isEmpty) {
        throw Exception('Empty content');
      }

      setState(() {
        _content = content;
        _isLoading = false;
      });
    } catch (e) {
      Logger.error('AgreementContentView: Failed to load agreement', error: e);
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _openInBrowser() async {
    final url = '${AppSettings.apiBaseUrl}${widget.type.endpoint}';
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final title = widget.type == AgreementType.privacy
        ? l10n.privacyPolicy
        : l10n.userAgreement;

    // 使用 Overlay 包装，让 Tooltip 等需要 Overlay 的组件正常工作
    return Overlay(
      initialEntries: [
        OverlayEntry(
          builder: (_) => Material(
            color: theme.background,
            child: SafeArea(
              child: Column(
                children: [
                  // 自定义 AppBar（不依赖 Navigator）
                  Container(
                    height: 56,
                    color: theme.surface,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back),
                          color: theme.textPrimary,
                          onPressed: widget.onBack,
                        ),
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: theme.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.open_in_browser),
                          color: theme.textPrimary,
                          tooltip: l10n.openInBrowser,
                          onPressed: _openInBrowser,
                        ),
                      ],
                    ),
                  ),
                  // 内容区域
                  Expanded(child: _buildBody(theme, l10n)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(AppThemeExtension theme, AppLocalizations l10n) {
    if (_isLoading) {
      return LoadingWidget(message: l10n.agreementLoading, color: theme.primary);
    }

    if (_error != null) {
      return AppErrorWidget(
        message: l10n.agreementLoadFailed,
        icon: Icons.wifi_off_rounded,
        onRetry: _loadAgreement,
      );
    }

    if (_content == null) {
      return AppErrorWidget(
        message: l10n.agreementLoadFailed,
        icon: Icons.description_outlined,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Html(
        data: _content!,
        style: {
          'body': Style(
            fontSize: FontSize(15),
            lineHeight: const LineHeight(1.6),
            color: theme.textPrimary,
          ),
          'h1': Style(
            fontSize: FontSize(24),
            fontWeight: FontWeight.bold,
            color: theme.textPrimary,
            margin: Margins.only(bottom: 16),
          ),
          'h2': Style(
            fontSize: FontSize(20),
            fontWeight: FontWeight.bold,
            color: theme.textPrimary,
            margin: Margins.only(top: 16, bottom: 12),
          ),
          'h3': Style(
            fontSize: FontSize(18),
            fontWeight: FontWeight.w600,
            color: theme.textPrimary,
            margin: Margins.only(top: 12, bottom: 8),
          ),
          'p': Style(
            color: theme.textPrimary,
            margin: Margins.only(bottom: 12),
          ),
          'ul': Style(
            color: theme.textPrimary,
            margin: Margins.only(left: 16, bottom: 12),
          ),
          'ol': Style(
            color: theme.textPrimary,
            margin: Margins.only(left: 16, bottom: 12),
          ),
        },
      ),
    );
  }
}
