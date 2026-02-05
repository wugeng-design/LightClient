/// 加入群聊对话框
///
/// Phase 15.3: 管理员功能 - 通过群ID加入群聊
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/config/im_config.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../domain/usecases/group/join_group_usecase.dart';
import '../../services/im_navigation_service.dart';
import '../../theme/im_design_tokens.dart';

/// 显示加入群聊对话框
///
/// [context] - 上下文
/// [ref] - Riverpod ref（用于导航）
/// [colors] - 颜色方案
/// [config] - IM 配置
/// [joinGroupUseCase] - 加入群聊用例
/// [defaultNickname] - 默认昵称
/// [mucDomain] - MUC 服务域名（从 ImSession.mucDomain 获取）
void showJoinGroupDialog({
  required BuildContext context,
  required WidgetRef ref,
  required ImColorScheme colors,
  required ImConfig config,
  required JoinGroupUseCase joinGroupUseCase,
  required String defaultNickname,
  required String mucDomain,
}) {
  final controller = TextEditingController();

  showDialog(
    context: context,
    builder: (dialogContext) => JoinGroupDialogContent(
      colors: colors,
      controller: controller,
      config: config,
      joinGroupUseCase: joinGroupUseCase,
      defaultNickname: defaultNickname,
      mucDomain: mucDomain,
      parentContext: context,
      ref: ref,
    ),
  );
}

/// 加入群聊对话框内容
class JoinGroupDialogContent extends StatefulWidget {
  final ImColorScheme colors;
  final TextEditingController controller;
  final ImConfig config;
  final JoinGroupUseCase joinGroupUseCase;
  final String defaultNickname;

  /// MUC 服务域名（从 ImSession.mucDomain 获取）
  final String mucDomain;

  final BuildContext parentContext;
  final WidgetRef ref;

  const JoinGroupDialogContent({
    super.key,
    required this.colors,
    required this.controller,
    required this.config,
    required this.joinGroupUseCase,
    required this.defaultNickname,
    required this.mucDomain,
    required this.parentContext,
    required this.ref,
  });

  @override
  State<JoinGroupDialogContent> createState() => _JoinGroupDialogContentState();
}

class _JoinGroupDialogContentState extends State<JoinGroupDialogContent> {
  bool _isLoading = false;
  String? _errorText;

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  Future<void> _handleJoinGroup() async {
    final l10n = AppLocalizations.of(context);
    final groupId = widget.controller.text.trim();
    if (groupId.isEmpty) {
      setState(() => _errorText = l10n.enterGroupId);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    // 构建完整的群 JID: groupId@mucDomain
    final groupBareJid = JidHelper.buildFullJid(
      jidLocalpart: groupId,
      jidDomain: widget.mucDomain,
    );

    final result = await widget.joinGroupUseCase.execute(
      JoinGroupRequest(
        groupBareJid: groupBareJid,
        nickname: widget.defaultNickname,
      ),
    );

    if (!mounted) return;

    setState(() => _isLoading = false);

    if (result.success) {
      Navigator.pop(context);
      if (widget.parentContext.mounted) {
        final successL10n = AppLocalizations.of(widget.parentContext);
        AppToast.success(widget.parentContext, successL10n.joinedGroup(result.group?.name ?? groupId));
        // 跳转到群聊页面
        await ImNavigationService.openGroupChat(
          context: widget.parentContext,
          ref: widget.ref,
          groupBareJid: groupBareJid,
          groupName: result.group?.name ?? groupId,
        );
      }
    } else {
      setState(() => _errorText = result.errorMessage ?? l10n.joinGroupFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      elevation: 0,
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40),
      child: SizedBox(
        width: 284,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 标题
              Text(
                l10n.joinGroup,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: textDark,
                  height: 1.375,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              // 输入框
              TextField(
                controller: widget.controller,
                autofocus: true,
                enabled: !_isLoading,
                decoration: InputDecoration(
                  hintText: l10n.groupIdHint,
                  helperText: l10n.groupIdHelperText,
                  helperStyle: const TextStyle(
                    color: textSecondary,
                    fontSize: 12,
                  ),
                  hintStyle: const TextStyle(color: textSecondary),
                  errorText: _errorText,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: primaryBlue),
                  ),
                ),
                style: const TextStyle(color: textDark),
                onSubmitted: (_) => _handleJoinGroup(),
              ),
              if (_isLoading) ...[
                const SizedBox(height: 16),
                const CircularProgressIndicator(),
              ],
              const SizedBox(height: 16),
              // 按钮行
              Row(
                children: [
                  // 取消按钮
                  Expanded(
                    child: GestureDetector(
                      onTap: _isLoading ? null : () => Navigator.pop(context),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        child: Text(
                          l10n.cancel,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: _isLoading ? textSecondary : primaryBlue,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // 加入按钮
                  Expanded(
                    child: GestureDetector(
                      onTap: _isLoading ? null : _handleJoinGroup,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        child: Text(
                          l10n.join,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: _isLoading ? textSecondary : primaryBlue,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
