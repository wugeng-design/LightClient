import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/themes/themes.dart';

/// 红点徽章组件
///
/// 功能职责：
/// - 显示小红点徽章
/// - 用于消息提示等场景
///
/// 设计规范：
/// - 尺寸：6×6
/// - 颜色：#FD5D60
/// - 边框：1px 白色
class BadgeDot extends ConsumerWidget {
  const BadgeDot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);

    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: theme.accentRed,
        shape: BoxShape.circle,
        border: Border.all(
          color: theme.surface,
          width: 1,
        ),
      ),
    );
  }
}
