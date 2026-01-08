import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/config/app_settings.dart';
import '../../../../core/core.dart';

/// 协议类型
enum AgreementType {
  /// 用户协议
  user('/api/v1/agreement/user'),

  /// 隐私政策
  privacy('/api/v1/agreement/privacy');

  const AgreementType(this.endpoint);

  final String endpoint;
}

/// 协议查看页面
///
/// 通用的协议内容查看页面，支持：
/// - 用户协议
/// - 隐私政策
/// - HTML 内容渲染
/// - 在浏览器中打开
class AgreementPage extends ConsumerStatefulWidget {
  const AgreementPage({
    required this.type,
    super.key,
  });

  final AgreementType type;

  @override
  ConsumerState<AgreementPage> createState() => _AgreementPageState();
}

class _AgreementPageState extends ConsumerState<AgreementPage> {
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
      // 协议接口直接返回 HTML 内容，不是 JSON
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
      Logger.error('AgreementPage: Failed to load agreement', error: e);
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _openInBrowser() async {
    // 使用 API 端点作为网页地址（API 直接返回 HTML）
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

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(title),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            tooltip: l10n.openInBrowser,
            onPressed: _openInBrowser,
          ),
        ],
      ),
      body: _buildBody(theme, l10n),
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
