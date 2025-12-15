import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/core.dart';

/// 主题切换按钮
class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final isDark = AppTheme.isDark(ref);

    return IconButton(
      icon: Icon(
        isDark ? Icons.dark_mode : Icons.light_mode,
        color: theme.textPrimary,
      ),
      tooltip: '切换主题',
      onPressed: () => AppTheme.toggle(ref),
    );
  }
}
