/// 群公告编辑页
///
/// 群聊功能增强 Phase 3
///
/// 功能：
/// - 编辑群公告内容
/// - 清空公告
/// - 保存后返回并刷新
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../data/features/groups/services/group_operation_service_provider.dart';
import '../../providers/group/group_members_provider.dart';
import '../../theme/im_design_tokens.dart';

/// 群公告编辑页
class AnnouncementEditPage extends ConsumerStatefulWidget {
  const AnnouncementEditPage({
    super.key,
    required this.groupBareJid,
    this.currentAnnouncement,
  });

  /// 群 JID
  final String groupBareJid;

  /// 当前公告内容（用于回显）
  final String? currentAnnouncement;

  @override
  ConsumerState<AnnouncementEditPage> createState() =>
      _AnnouncementEditPageState();
}

class _AnnouncementEditPageState extends ConsumerState<AnnouncementEditPage> {
  late TextEditingController _controller;
  bool _isLoading = false;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentAnnouncement ?? '');
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final hasChanges = _controller.text != (widget.currentAnnouncement ?? '');
    if (hasChanges != _hasChanges) {
      setState(() => _hasChanges = hasChanges);
    }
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
          l10n.editAnnouncement,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _hasChanges && !_isLoading ? () => _onSave(l10n) : null,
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
                    l10n.save,
                    style: TextStyle(
                      color: _hasChanges ? colors.primary : colors.textTertiary,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          // 输入区域
          Expanded(
            child: Container(
              color: colors.surface,
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _controller,
                maxLines: null,
                expands: true,
                maxLength: 500,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: l10n.announcementHint,
                  hintStyle: TextStyle(color: colors.textTertiary),
                  border: InputBorder.none,
                  counterStyle: TextStyle(color: colors.textTertiary),
                ),
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16,
                  height: 1.5,
                ),
              ),
            ),
          ),
          // 清空按钮
          if (_controller.text.isNotEmpty)
            Container(
              color: colors.surface,
              width: double.infinity,
              child: TextButton(
                onPressed: _isLoading ? null : _onClear,
                child: Text(
                  l10n.clearAnnouncement,
                  style: TextStyle(
                    color: colors.error,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  /// 取消编辑
  void _onCancel(AppLocalizations l10n) {
    if (_hasChanges) {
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

  /// 清空公告
  void _onClear() {
    _controller.clear();
  }

  /// 保存公告
  ///
  /// v2.10: 使用 GroupOperationService，根据 DataSourceMode 自动选择实现：
  /// - apiIncremental: API (PATCH /api/v2/im/conversations/:id)
  /// - xmpp: XMPP (XEP-0045 room config)
  Future<void> _onSave(AppLocalizations l10n) async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    final service = ref.read(groupOperationServiceProvider);
    final result = await service.setAnnouncement(
      roomBareJid: widget.groupBareJid,
      announcement: _controller.text.trim(),
    );

    if (!mounted) return;

    setState(() => _isLoading = false);

    if (result.success) {
      // 刷新群信息
      ref.invalidate(groupInfoProvider(widget.groupBareJid));
      Navigator.pop(context, true); // 返回 true 表示有修改
      AppToast.success(context, l10n.announcementSaved);
    } else {
      AppToast.error(context, result.errorMessage ?? l10n.operationFailed);
    }
  }
}
