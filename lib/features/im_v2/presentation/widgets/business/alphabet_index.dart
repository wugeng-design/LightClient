/// 字母索引组件 - Phase 16.1
///
/// 用于联系人列表页面的右侧快速跳转索引
import 'package:flutter/material.dart';

import '../../theme/im_design_tokens.dart';

/// 字母索引
class AlphabetIndex extends StatelessWidget {
  const AlphabetIndex({
    super.key,
    required this.letters,
    required this.onLetterTap,
  });

  /// 可用字母列表
  final List<String> letters;

  /// 字母点击回调
  final void Function(String letter) onLetterTap;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: letters.map((letter) {
            return GestureDetector(
              onTap: () => onLetterTap(letter),
              child: Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                child: Text(
                  letter,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.primary,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
