import 'package:flutter/material.dart';

import '../../../../../core/core.dart';

/// 表单标签组件
class FeedbackFormLabel extends StatelessWidget {
  const FeedbackFormLabel({
    super.key,
    required this.text,
    required this.theme,
    this.isRequired = false,
  });

  final String text;
  final AppThemeExtension theme;
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (isRequired)
          Text(
            '*',
            style: AppTypography.bodySmall.copyWith(
              color: theme.error,
              fontWeight: FontWeight.w500,
            ),
          ),
        if (isRequired) const SizedBox(width: 4),
        Text(
          text,
          style: AppTypography.labelSmall.copyWith(
            color: theme.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// 问题类型选择器组件
class FeedbackTypeSelector extends StatelessWidget {
  const FeedbackTypeSelector({
    super.key,
    required this.selectedType,
    required this.placeholder,
    required this.types,
    required this.onTypeSelected,
    required this.theme,
  });

  final String? selectedType;
  final String placeholder;
  final List<String> types;
  final void Function(String type) onTypeSelected;
  final AppThemeExtension theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.border, width: 1)),
      ),
      child: InkWell(
        onTap: () => _showTypeBottomSheet(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                selectedType ?? placeholder,
                style: AppTypography.bodyMedium.copyWith(
                  color: selectedType != null
                      ? theme.textPrimary
                      : theme.textSecondary,
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down,
                color: theme.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTypeBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: types
              .map(
                (type) => ListTile(
                  title: Text(
                    type,
                    style: AppTypography.bodyMedium.copyWith(
                      color: theme.textPrimary,
                    ),
                  ),
                  trailing: selectedType == type
                      ? Icon(Icons.check, color: theme.primary)
                      : null,
                  onTap: () {
                    onTypeSelected(type);
                    Navigator.pop(context);
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

/// 日志附带选项组件
class FeedbackLogOption extends StatelessWidget {
  const FeedbackLogOption({
    super.key,
    required this.includeLog,
    required this.onChanged,
    required this.labelText,
    required this.theme,
  });

  final bool includeLog;
  final void Function(bool value) onChanged;
  final String labelText;
  final AppThemeExtension theme;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!includeLog),
      child: Row(
        children: [
          Checkbox(
            value: includeLog,
            onChanged: (value) => onChanged(value ?? false),
          ),
          Expanded(
            child: Text(
              labelText,
              style: AppTypography.bodySmall.copyWith(
                color: theme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
