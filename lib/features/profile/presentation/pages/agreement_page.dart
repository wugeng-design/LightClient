import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/core.dart';

/// 协议类型
enum AgreementType {
  /// 用户协议
  user('/v1/agreement/user'),

  /// 隐私政策
  privacy('/v1/agreement/privacy');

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
      final response = await dio.get<Map<String, dynamic>>(
        widget.type.endpoint,
      );

      if (response.data == null) {
        throw Exception('No data received');
      }

      // 假设 API 返回格式: { "code": 0, "msg": "success", "data": { "content": "..." } }
      final data = response.data!;
      final content = data['data']?['content'] as String?;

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
    final url = '${AppConfig.apiBaseUrl}${widget.type.endpoint}';

    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = widget.type == AgreementType.privacy
        ? l10n.privacyPolicy
        : l10n.userAgreement;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            tooltip: l10n.openInBrowser,
            onPressed: _openInBrowser,
          ),
        ],
      ),
      body: _buildBody(l10n),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l10n.agreementLoading),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.agreementLoadFailed,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadAgreement,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.agreementRetry),
            ),
          ],
        ),
      );
    }

    if (_content == null) {
      return Center(
        child: Text(l10n.agreementLoadFailed),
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
          ),
          'h1': Style(
            fontSize: FontSize(24),
            fontWeight: FontWeight.bold,
            margin: Margins.only(bottom: 16),
          ),
          'h2': Style(
            fontSize: FontSize(20),
            fontWeight: FontWeight.bold,
            margin: Margins.only(top: 16, bottom: 12),
          ),
          'h3': Style(
            fontSize: FontSize(18),
            fontWeight: FontWeight.w600,
            margin: Margins.only(top: 12, bottom: 8),
          ),
          'p': Style(
            margin: Margins.only(bottom: 12),
          ),
          'ul': Style(
            margin: Margins.only(left: 16, bottom: 12),
          ),
          'ol': Style(
            margin: Margins.only(left: 16, bottom: 12),
          ),
        },
      ),
    );
  }
}
