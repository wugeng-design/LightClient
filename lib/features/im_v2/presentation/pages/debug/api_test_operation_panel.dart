/// API 测试操作面板
///
/// 显示可用的 API 操作按钮和参数输入表单。
library;

import 'package:flutter/material.dart';

import 'api_test_models.dart';

/// 操作面板
class ApiTestOperationPanel extends StatefulWidget {
  const ApiTestOperationPanel({
    super.key,
    required this.selectedConversation,
    required this.selectedMember,
    required this.onExecute,
    this.isExecuting = false,
  });

  final ApiConversationDto? selectedConversation;
  final ApiMemberDto? selectedMember;
  final void Function(ApiOperation operation, Map<String, dynamic> params)
      onExecute;
  final bool isExecuting;

  @override
  State<ApiTestOperationPanel> createState() => _ApiTestOperationPanelState();
}

class _ApiTestOperationPanelState extends State<ApiTestOperationPanel> {
  ApiOperation? _selectedOperation;
  final Map<String, dynamic> _params = {};
  final Map<String, TextEditingController> _controllers = {};

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _selectOperation(ApiOperation operation) {
    setState(() {
      _selectedOperation = operation;
      _params.clear();
      // 清除旧的 controllers
      for (final controller in _controllers.values) {
        controller.dispose();
      }
      _controllers.clear();

      // 初始化参数默认值
      final operationParams = getOperationParams(operation);
      for (final param in operationParams) {
        if (param.defaultValue != null) {
          _params[param.name] = param.defaultValue;
        }
        // 为文本和数字类型创建 controller
        if (param.type == ParamType.text || param.type == ParamType.number) {
          _controllers[param.name] = TextEditingController(
            text: param.defaultValue?.toString() ?? '',
          );
        }
      }
    });
  }

  void _execute() {
    if (_selectedOperation == null) return;
    widget.onExecute(_selectedOperation!, Map.from(_params));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 头部：选中的会话信息
        _buildHeader(),
        const Divider(height: 1),
        // 操作按钮网格
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildOperationButtons(),
                if (_selectedOperation != null) ...[
                  const SizedBox(height: 16),
                  _buildParamsForm(),
                  const SizedBox(height: 16),
                  _buildExecuteButton(),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    final conv = widget.selectedConversation;
    if (conv == null) {
      return Container(
        padding: const EdgeInsets.all(12),
        color: Colors.grey[100],
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: Colors.grey[600]),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '请先选择一个会话',
                style: TextStyle(color: Colors.grey[600]),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3),
      child: Row(
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  conv.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'ID: ${conv.id} | ${conv.typeName} | ${conv.memberCount}人',
                  style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          // 成员信息
          if (widget.selectedMember != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.purple.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '成员: ${widget.selectedMember!.displayName}',
                style: const TextStyle(fontSize: 10, color: Colors.purple),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOperationButtons() {
    // 分组显示操作按钮
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 全局操作（无需选择会话）
        _buildOperationGroup('全局操作', [
          ApiOperation.getConversations,
          ApiOperation.getConversationByJid,
          ApiOperation.createConversation,
          ApiOperation.getCommunity,
          ApiOperation.getClasses, // 获取班级列表（防止群列表为空时仍可测试）
        ]),
        const SizedBox(height: 12),

        // 会话操作
        if (widget.selectedConversation != null) ...[
          _buildOperationGroup('会话操作', [
            ApiOperation.getConversationById,
            ApiOperation.getMembers,
            ApiOperation.updateConversation,
            ApiOperation.muteAll,
            ApiOperation.addMembers,
            ApiOperation.updateMyNickname,
            ApiOperation.transferOwner,
            ApiOperation.quitGroup,
            ApiOperation.disbandGroup,
          ]),
          const SizedBox(height: 12),
        ],

        // 成员操作
        if (widget.selectedMember != null) ...[
          _buildOperationGroup('成员操作', [
            ApiOperation.removeMember,
            ApiOperation.setMemberRole,
            ApiOperation.muteMember,
          ]),
        ],
      ],
    );
  }

  Widget _buildOperationGroup(String title, List<ApiOperation> operations) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: operations.map((op) => _buildOperationChip(op)).toList(),
        ),
      ],
    );
  }

  Widget _buildOperationChip(ApiOperation operation) {
    final isSelected = _selectedOperation == operation;
    final methodColor = _getMethodColor(operation.method);

    return FilterChip(
      selected: isSelected,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: methodColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(2),
            ),
            child: Text(
              operation.method,
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.bold,
                color: methodColor,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            operation.displayName,
            style: TextStyle(
              fontSize: 11,
              color: operation.isDangerous ? Colors.red : null,
            ),
          ),
        ],
      ),
      onSelected: (_) => _selectOperation(operation),
      backgroundColor: operation.isDangerous
          ? Colors.red.withValues(alpha: 0.05)
          : null,
      selectedColor: Theme.of(context).colorScheme.primaryContainer,
    );
  }

  Color _getMethodColor(String method) {
    switch (method) {
      case 'GET':
        return Colors.green;
      case 'POST':
        return Colors.blue;
      case 'PUT':
        return Colors.orange;
      case 'DELETE':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  Widget _buildParamsForm() {
    final params = getOperationParams(_selectedOperation!);
    if (params.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle_outline, size: 16, color: Colors.green[600]),
            const SizedBox(width: 8),
            Text(
              '此操作无需额外参数',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '参数设置',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.grey[700],
            ),
          ),
          const SizedBox(height: 8),
          ...params.map((param) => _buildParamField(param)),
        ],
      ),
    );
  }

  Widget _buildParamField(OperationParam param) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 80,
            child: Row(
              children: [
                Text(
                  param.label,
                  style: const TextStyle(fontSize: 12),
                ),
                if (param.required)
                  const Text(
                    ' *',
                    style: TextStyle(color: Colors.red, fontSize: 12),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: _buildParamInput(param)),
        ],
      ),
    );
  }

  Widget _buildParamInput(OperationParam param) {
    switch (param.type) {
      case ParamType.text:
      case ParamType.number:
        return TextField(
          controller: _controllers[param.name],
          decoration: InputDecoration(
            hintText: param.hint,
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            border: const OutlineInputBorder(),
          ),
          keyboardType: param.type == ParamType.number
              ? TextInputType.number
              : TextInputType.text,
          style: const TextStyle(fontSize: 12),
          onChanged: (value) {
            if (param.type == ParamType.number) {
              _params[param.name] =
                  value.isEmpty ? null : int.tryParse(value);
            } else {
              _params[param.name] = value.isEmpty ? null : value;
            }
          },
        );

      case ParamType.bool:
        return Row(
          children: [
            Switch(
              value: _params[param.name] ?? param.defaultValue ?? false,
              onChanged: (value) {
                setState(() {
                  _params[param.name] = value;
                });
              },
            ),
            Text(
              _params[param.name] == true ? '是' : '否',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        );

      case ParamType.select:
        return DropdownButton<dynamic>(
          value: _params[param.name] ?? param.defaultValue,
          isDense: true,
          isExpanded: true,
          items: param.options?.map((option) {
            return DropdownMenuItem(
              value: option.value,
              child: Text(option.label, style: const TextStyle(fontSize: 12)),
            );
          }).toList(),
          onChanged: (value) {
            setState(() {
              _params[param.name] = value;
            });
          },
        );

      case ParamType.multiSelect:
        // 简化处理，使用文本输入
        return TextField(
          controller: _controllers[param.name],
          decoration: InputDecoration(
            hintText: param.hint ?? '逗号分隔',
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            border: const OutlineInputBorder(),
          ),
          style: const TextStyle(fontSize: 12),
          onChanged: (value) {
            _params[param.name] = value;
          },
        );
    }
  }

  Widget _buildExecuteButton() {
    final operation = _selectedOperation;
    if (operation == null) return const SizedBox.shrink();

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: widget.isExecuting ? null : _execute,
        style: ElevatedButton.styleFrom(
          backgroundColor:
              operation.isDangerous ? Colors.red : null,
          foregroundColor: operation.isDangerous ? Colors.white : null,
        ),
        icon: widget.isExecuting
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(
                operation.isDangerous ? Icons.warning : Icons.play_arrow,
                size: 18,
              ),
        label: Text(
          widget.isExecuting
              ? '执行中...'
              : operation.isDangerous
                  ? '⚠️ ${operation.displayName}'
                  : '执行 ${operation.displayName}',
        ),
      ),
    );
  }
}
