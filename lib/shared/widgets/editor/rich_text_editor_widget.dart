import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill_delta_from_html/flutter_quill_delta_from_html.dart';
import 'package:flutter_quill_extensions/flutter_quill_extensions.dart';
import 'package:vsc_quill_delta_to_html/vsc_quill_delta_to_html.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/upload_service.dart';
import '../overlay/overlay.dart';

/// 富文本编辑器组件
///
/// 基于 flutter_quill 实现，功能:
/// - 所见即所得的富文本编辑
/// - 图片上传和插入
/// - 工具栏定制
/// - 内容变化监听
/// - 初始内容设置
/// - 支持导出 HTML
class RichTextEditorWidget extends StatefulWidget {
  const RichTextEditorWidget({
    super.key,
    required this.uploadService,
    required this.uploadBizType,
    this.initialContent,
    this.onContentChanged,
    this.height = 400,
    this.hint = '请输入内容...',
    this.showToolbar = true,
    this.controller,
  });

  /// 上传服务
  final UploadService uploadService;

  /// 上传业务类型（1-作业，2-反馈）
  final UploadBizType uploadBizType;

  /// 初始内容（HTML格式）
  final String? initialContent;

  /// 内容变化回调（返回HTML格式）
  final void Function(String html)? onContentChanged;

  /// 编辑器高度
  final double height;

  /// 提示文本
  final String hint;

  /// 显示工具栏
  final bool showToolbar;

  /// 外部控制器（可选）
  final RichTextEditorController? controller;

  @override
  State<RichTextEditorWidget> createState() => RichTextEditorWidgetState();
}

class RichTextEditorWidgetState extends State<RichTextEditorWidget> {
  late QuillController _quillController;
  late FocusNode _focusNode;
  late ScrollController _scrollController;
  bool _isUploading = false;
  String _uploadProgress = '';

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _scrollController = ScrollController();
    _initQuillController();
    widget.controller?._attach(this);
  }

  void _initQuillController() {
    // 如果有初始HTML内容，转换为Delta
    if (widget.initialContent != null && widget.initialContent!.isNotEmpty) {
      try {
        // 使用 flutter_quill_delta_from_html 将 HTML 转换为 Delta
        final delta = HtmlToDelta().convert(widget.initialContent!);
        final document = Document.fromDelta(delta);
        _quillController = QuillController(
          document: document,
          selection: const TextSelection.collapsed(offset: 0),
        );
      } catch (e) {
        debugPrint('Failed to parse HTML to Delta: $e');
        // 解析失败时，回退到纯文本
        _quillController = QuillController.basic();
        final plainText = _stripHtmlTags(widget.initialContent!);
        if (plainText.isNotEmpty) {
          _quillController.document.insert(0, plainText);
        }
      }
    } else {
      _quillController = QuillController.basic();
    }

    // 监听内容变化
    _quillController.document.changes.listen((event) {
      _notifyContentChanged();
    });
  }

  /// 简单的HTML标签去除
  String _stripHtmlTags(String html) {
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<p[^>]*>', caseSensitive: false), '')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .trim();
  }

  void _notifyContentChanged() {
    if (widget.onContentChanged != null) {
      final html = getHtml();
      widget.onContentChanged!(html);
    }
  }

  @override
  void dispose() {
    widget.controller?._detach();
    _quillController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// 获取当前HTML内容
  String getHtml() {
    final delta = _quillController.document.toDelta();
    final converter = QuillDeltaToHtmlConverter(
      delta.toJson().cast<Map<String, dynamic>>(),
      ConverterOptions(
        converterOptions: OpConverterOptions(
          inlineStylesFlag: true,
        ),
      ),
    );
    return converter.convert();
  }

  /// 获取纯文本内容
  String getPlainText() {
    return _quillController.document.toPlainText();
  }

  /// 设置HTML内容
  void setHtml(String html) {
    final plainText = _stripHtmlTags(html);
    _quillController.clear();
    if (plainText.isNotEmpty) {
      _quillController.document.insert(0, plainText);
    }
  }

  /// 清空内容
  void clear() {
    _quillController.clear();
  }

  /// 插入图片
  void insertImage(String imageUrl) {
    final index = _quillController.selection.baseOffset;
    _quillController.document.insert(index, BlockEmbed.image(imageUrl));
    _quillController.updateSelection(
      TextSelection.collapsed(offset: index + 1),
      ChangeSource.local,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        border: Border.all(
          color: colors.outline.withValues(alpha: 0.3),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Column(
          children: [
            // 工具栏
            if (widget.showToolbar) _buildToolbar(context),
            // 分隔线
            if (widget.showToolbar)
              Divider(height: 1, color: colors.outline.withValues(alpha: 0.2)),
            // 编辑器
            Expanded(
              child: Stack(
                children: [
                  // Quill 编辑器
                  QuillEditor(
                    controller: _quillController,
                    focusNode: _focusNode,
                    scrollController: _scrollController,
                    config: QuillEditorConfig(
                      placeholder: widget.hint,
                      padding: const EdgeInsets.all(16),
                      expands: true,
                      autoFocus: false,
                      // 添加嵌入构建器以支持图片显示
                      embedBuilders: [
                        _ConstrainedImageEmbedBuilder(),
                        // 保留视频等其他嵌入构建器
                        ...((kIsWeb
                                ? FlutterQuillEmbeds.editorWebBuilders()
                                : FlutterQuillEmbeds.editorBuilders())
                            .where((b) => b.key != BlockEmbed.imageType)),
                      ],
                    ),
                  ),
                  // 上传进度提示
                  if (_isUploading)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        color: colors.primaryContainer,
                        child: Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _uploadProgress,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建工具栏
  Widget _buildToolbar(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: QuillSimpleToolbar(
        controller: _quillController,
        config: QuillSimpleToolbarConfig(
          showBoldButton: true,
          showItalicButton: true,
          showUnderLineButton: true,
          showStrikeThrough: false,
          // TODO: 颜色选择功能在保存后重新加载时不生效，暂时隐藏
          // HtmlToDelta 无法正确解析 span style 中的 color 属性
          showColorButton: false,
          showBackgroundColorButton: false,
          showClearFormat: true,
          showAlignmentButtons: true,
          showHeaderStyle: true,
          showListNumbers: true,
          showListBullets: true,
          showListCheck: false,
          showCodeBlock: false,
          showQuote: true,
          showIndent: false,
          showLink: true,
          showUndo: true,
          showRedo: true,
          showSearchButton: false,
          showSubscript: false,
          showSuperscript: false,
          showSmallButton: false,
          showDividers: true,
          showFontFamily: false,
          showFontSize: true,
          showInlineCode: false,
          showClipboardCut: false,
          showClipboardCopy: false,
          showClipboardPaste: false,
          multiRowsDisplay: false,
          customButtons: [
            // 图片上传按钮
            QuillToolbarCustomButtonOptions(
              icon: const Icon(Icons.image, size: 20),
              tooltip: '插入图片',
              onPressed: _handleImageUpload,
            ),
          ],
        ),
      ),
    );
  }

  /// 处理图片上传
  Future<void> _handleImageUpload() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );

      if (result == null || result.files.isEmpty) {
        return;
      }

      final file = File(result.files.first.path!);
      final imageUrl = await _uploadImage(file);
      if (imageUrl != null && mounted) {
        // 使用 postFrameCallback 确保 widget 树稳定后再插入图片
        // 解决键盘动画期间 _elements.contains(element) 断言失败问题
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            insertImage(imageUrl);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '图片上传失败: ${e.toString()}');
      }
    }
  }

  /// 上传图片
  Future<String?> _uploadImage(File imageFile) async {
    if (mounted) {
      setState(() {
        _isUploading = true;
        _uploadProgress = '准备上传...';
      });
    }

    try {
      final result = await widget.uploadService.uploadImage(
        imageFile,
        bizType: widget.uploadBizType,
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _uploadProgress = '上传中 ${(progress * 100).toStringAsFixed(0)}%';
            });
          }
        },
      );

      if (result.success) {
        if (mounted) {
          AppToast.success(context, '图片上传成功');
        }
        return result.url;
      } else {
        if (mounted) {
          AppToast.error(context, result.error ?? '上传失败');
        }
        return null;
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _uploadProgress = '';
        });
      }
    }
  }
}

/// 富文本编辑器控制器
///
/// 提供外部控制编辑器的方法
class RichTextEditorController {
  RichTextEditorWidgetState? _state;

  void _attach(RichTextEditorWidgetState state) {
    _state = state;
  }

  void _detach() {
    _state = null;
  }

  /// 获取HTML内容
  String getHtml() {
    if (_state == null) {
      throw Exception('RichTextEditorController is not attached to any widget');
    }
    return _state!.getHtml();
  }

  /// 获取纯文本内容
  String getPlainText() {
    if (_state == null) {
      throw Exception('RichTextEditorController is not attached to any widget');
    }
    return _state!.getPlainText();
  }

  /// 设置HTML内容
  void setHtml(String html) {
    if (_state == null) {
      throw Exception('RichTextEditorController is not attached to any widget');
    }
    _state!.setHtml(html);
  }

  /// 清空内容
  void clear() {
    if (_state == null) {
      throw Exception('RichTextEditorController is not attached to any widget');
    }
    _state!.clear();
  }

  /// 插入图片
  void insertImage(String imageUrl) {
    if (_state == null) {
      throw Exception('RichTextEditorController is not attached to any widget');
    }
    _state!.insertImage(imageUrl);
  }
}

/// 自定义图片嵌入构建器 - 限制图片最大尺寸
///
/// 解决默认构建器图片全屏显示导致无法继续编辑的问题
class _ConstrainedImageEmbedBuilder extends EmbedBuilder {
  /// 图片最大宽度（相对于编辑器宽度的比例）
  static const double maxWidthRatio = 0.8;

  /// 图片最大高度
  static const double maxHeight = 300.0;

  @override
  String get key => BlockEmbed.imageType;

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final imageUrl = embedContext.node.value.data;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth * maxWidthRatio;

        return Container(
          constraints: BoxConstraints(
            maxWidth: maxWidth,
            maxHeight: maxHeight,
          ),
          margin: const EdgeInsets.symmetric(vertical: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              imageUrl,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return Container(
                  width: 200,
                  height: 150,
                  color: Colors.grey[200],
                  child: Center(
                    child: CircularProgressIndicator(
                      value: loadingProgress.expectedTotalBytes != null
                          ? loadingProgress.cumulativeBytesLoaded /
                              loadingProgress.expectedTotalBytes!
                          : null,
                      strokeWidth: 2,
                    ),
                  ),
                );
              },
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  width: 200,
                  height: 100,
                  color: Colors.grey[300],
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.broken_image, color: Colors.grey, size: 32),
                      SizedBox(height: 4),
                      Text('图片加载失败', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
