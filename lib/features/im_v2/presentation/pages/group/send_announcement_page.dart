/// 发送群公告页
///
/// 功能：
/// - 输入公告内容（最大5000字符）
/// - 发送群公告（调用 API）
/// - 标题自动取内容第一行或前30字符
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../data/features/groups/services/group_operation_service_provider.dart';
import '../../theme/im_design_tokens.dart';

/// 发送群公告页
class SendAnnouncementPage extends ConsumerStatefulWidget {
  const SendAnnouncementPage({
    super.key,
    required this.groupBareJid,
  });

  /// 群 JID
  final String groupBareJid;

  @override
  ConsumerState<SendAnnouncementPage> createState() =>
      _SendAnnouncementPageState();
}

class _SendAnnouncementPageState extends ConsumerState<SendAnnouncementPage> {
  late TextEditingController _contentController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _contentController = TextEditingController();
    _contentController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _contentController.removeListener(_onTextChanged);
    _contentController.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {});
  }

  bool get _canSend => _contentController.text.trim().isNotEmpty;

  /// 从内容自动生成标题（取第一行或前30字符）
  String _generateTitle(String content) {
    final trimmed = content.trim();
    // 取第一行
    final firstLine = trimmed.split('\n').first.trim();
    // 限制长度为30字符
    if (firstLine.length <= 30) {
      return firstLine;
    }
    return '${firstLine.substring(0, 30)}...';
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close, color: colors.textPrimary),
          onPressed: () => _onCancel(l10n),
        ),
        title: Text(
          l10n.groupAnnouncement,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _canSend && !_isLoading ? () => _onSend(l10n) : null,
            child: _isLoading
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.primary,
                    ),
                  )
                : Text(
                    l10n.send,
                    style: TextStyle(
                      color: _canSend ? colors.primary : colors.textTertiary,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
        ],
      ),
      body: Container(
        color: colors.surface,
        child: TextField(
          controller: _contentController,
          maxLines: null,
          expands: true,
          maxLength: 5000,
          textAlignVertical: TextAlignVertical.top,
          decoration: InputDecoration(
            hintText: l10n.announcementHint,
            hintStyle: TextStyle(color: colors.textTertiary),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.all(16),
            counterStyle: TextStyle(color: colors.textTertiary),
          ),
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 16,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  /// 取消编辑
  void _onCancel(AppLocalizations l10n) {
    final hasContent = _contentController.text.trim().isNotEmpty;

    if (hasContent) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.discardChanges),
          content: Text(l10n.discardChangesConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
              child: Text(
                l10n.discard,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ),
      );
    } else {
      Navigator.pop(context);
    }
  }

  /// 发送群公告
  Future<void> _onSend(AppLocalizations l10n) async {
    if (_isLoading || !_canSend) return;

    setState(() => _isLoading = true);

    final content = _contentController.text.trim();
    final title = _generateTitle(content);

    final service = ref.read(groupOperationServiceProvider);
    final result = await service.sendAnnouncement(
      roomBareJid: widget.groupBareJid,
      title: title,
      content: content,
    );

    if (!mounted) return;

    setState(() => _isLoading = false);

    if (result.success) {
      Navigator.pop(context, true);
      AppToast.success(context, l10n.announcementSent);
    } else {
      AppToast.error(context, result.errorMessage ?? l10n.operationFailed);
    }
  }
}
