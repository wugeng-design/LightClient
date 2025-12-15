import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../navigation/navigation_constants.dart';
import '../navigation/tab_navigation.dart';

/// 移动端布局 - 底部Tab导航
///
/// 适用于手机和小屏设备，使用底部Tab导航
/// 支持智能高度调整和字体大小自适应
class MobileLayout extends ConsumerWidget {
  final int currentIndex;
  final ValueChanged<int> onTabChanged;

  const MobileLayout({
    super.key,
    required this.currentIndex,
    required this.onTabChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: IndexedStack(
        index: currentIndex,
        children: NavigationConstants.pages,
      ),
      bottomNavigationBar: TabNavigation(
        currentIndex: currentIndex,
        onTabChanged: onTabChanged,
      ),
    );
  }
}
