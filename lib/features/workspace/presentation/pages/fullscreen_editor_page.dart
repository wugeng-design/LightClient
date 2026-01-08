import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/app_settings.dart';
import '../../../../shared/providers/shared_providers.dart';
import '../../../../shared/services/upload_service.dart';
import '../../../../shared/widgets/editor/rich_text_editor_widget.dart';

/// 全屏富文本编辑页面
///
/// 用于编辑课程内容等需要较大编辑空间的内容
class FullscreenEditorPage extends ConsumerStatefulWidget {
  const FullscreenEditorPage({
    super.key,
    required this.title,
    required this.uploadBizType,
    this.initialContent,
    this.hint,
  });

  final String title;
  final UploadBizType uploadBizType;
  final String? initialContent;
  final String? hint;

  @override
  ConsumerState<FullscreenEditorPage> createState() => _FullscreenEditorPageState();
}

class _FullscreenEditorPageState extends ConsumerState<FullscreenEditorPage> {
  UploadService? _uploadService;
  String _htmlContent = '';

  // Figma 颜色
  static const _textDark = Color(0xFF222222);
  static const _primaryBlue = Color(0xFF166FFF);
  static const _background = Color(0xFFF6F7FB);
  static const _dividerColor = Color(0xFFF2F2F2);

  /// 懒加载 UploadService（ref 在 initState 中不可用）
  UploadService get uploadService {
    _uploadService ??= UploadService(
      dio: ref.read(dioProvider),
      baseUrl: AppSettings.uploadServiceBaseUrl,
      allowSelfSignedCert: !kReleaseMode,
    );
    return _uploadService!;
  }

  @override
  void initState() {
    super.initState();
    _htmlContent = widget.initialContent ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: Text(
          widget.title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: _textDark,
          ),
        ),
        backgroundColor: Colors.white,
        foregroundColor: _textDark,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _htmlContent),
            child: const Text(
              '完成',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: _primaryBlue,
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _dividerColor),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Container(
            color: Colors.white,
            child: RichTextEditorWidget(
              uploadService: uploadService,
              uploadBizType: widget.uploadBizType,
              height: constraints.maxHeight,
              hint: widget.hint ?? '请输入内容',
              initialContent: widget.initialContent,
              onContentChanged: (html) {
                _htmlContent = html;
              },
            ),
          );
        },
      ),
    );
  }
}
