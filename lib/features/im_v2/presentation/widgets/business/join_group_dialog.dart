/// 加入群聊对话框
///
/// Phase 15.3: 管理员功能 - 通过群ID加入群聊
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    final groupId = widget.controller.text.trim();
    if (groupId.isEmpty) {
      setState(() => _errorText = '请输入群ID');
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
        AppToast.success(widget.parentContext, '已加入群聊: ${result.group?.name ?? groupId}');
        // 跳转到群聊页面
        await ImNavigationService.openGroupChat(
          context: widget.parentContext,
          ref: widget.ref,
          groupBareJid: groupBareJid,
          groupName: result.group?.name ?? groupId,
        );
      }
    } else {
      setState(() => _errorText = result.errorMessage ?? '加入群聊失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: widget.colors.surface,
      title: Text(
        '加入群聊',
        style: TextStyle(color: widget.colors.textPrimary),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: widget.controller,
            autofocus: true,
            enabled: !_isLoading,
            decoration: InputDecoration(
              hintText: '输入群名称 (如: testing_ange)',
              helperText: '只需输入群名称，无需完整地址',
              helperStyle: TextStyle(
                color: widget.colors.textTertiary,
                fontSize: 12,
              ),
              hintStyle: TextStyle(color: widget.colors.textTertiary),
              errorText: _errorText,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: widget.colors.primary),
              ),
            ),
            style: TextStyle(color: widget.colors.textPrimary),
            onSubmitted: (_) => _handleJoinGroup(),
          ),
          if (_isLoading) ...[
            const SizedBox(height: 16),
            const CircularProgressIndicator(),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.pop(context),
          child: Text(
            '取消',
            style: TextStyle(color: widget.colors.textSecondary),
          ),
        ),
        TextButton(
          onPressed: _isLoading ? null : _handleJoinGroup,
          child: Text(
            '加入',
            style: TextStyle(
              color: _isLoading ? widget.colors.textTertiary : widget.colors.primary,
            ),
          ),
        ),
      ],
    );
  }
}
