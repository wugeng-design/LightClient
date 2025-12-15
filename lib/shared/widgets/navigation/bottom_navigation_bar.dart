import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/themes/themes.dart';
import 'bottom_navigation_item.dart';

/// 底部导航栏组件
///
/// 功能职责：
/// - 显示底部导航标签页
/// - 支持选中状态切换
/// - 支持徽章显示
/// - 支持自定义导航项
///
/// 设计规范：
/// - 高度：56px
/// - 背景：白色
/// - 顶部分隔线：#F2F2F2
/// - 选中状态：蓝色图标 + 蓝色文字
/// - 未选中状态：灰色图标 + 灰色文字
class AppBottomNavigationBar extends ConsumerWidget {
  const AppBottomNavigationBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  /// 当前选中的索引
  final int currentIndex;

  /// 点击回调
  final ValueChanged<int> onTap;

  /// 导航项列表
  final List<BottomNavigationItemData> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);

    return Container(
      height: AppDimensions.bottomNavHeight,
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border(
          top: BorderSide(
            color: theme.divider,
            width: 1,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(
          items.length,
          (index) => Expanded(
            child: BottomNavigationItem(
              data: items[index],
              isSelected: currentIndex == index,
              onTap: () => onTap(index),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部导航项数据
class BottomNavigationItemData {
  const BottomNavigationItemData({
    required this.icon,
    required this.label,
    this.badgeCount,
    this.showBadgeDot = false,
  });

  /// 图标
  final IconData icon;

  /// 标签文字
  final String label;

  /// 徽章数量（如果大于0则显示数字徽章）
  final int? badgeCount;

  /// 是否显示红点徽章
  final bool showBadgeDot;
}
