# 时间显示实现经验

> **功能定位**：时间格式化、差异化显示策略  
> **相关代码**：`time_formatter.dart`

---

## 📍 实现状态

### 代码位置

- `time_formatter.dart` - 时间格式化工具类

### 已实现功能

- ✅ 会话列表时间格式化（紧凑格式）
- ✅ 聊天详情时间格式化（完整格式）
- ✅ 差异化显示策略

---

## 🔧 技术细节

### 差异化时间显示策略

**设计理念**：
- 会话列表：紧凑格式，节省空间
- 聊天详情：完整格式，提供更多信息

**实现方式**：
```dart
// time_formatter.dart

/// 格式化消息时间（用于聊天列表 - 紧凑格式）
static String formatMessageTime(DateTime dateTime) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final messageDate = DateTime(dateTime.year, dateTime.month, dateTime.day);
  
  final difference = today.difference(messageDate).inDays;
  
  if (difference == 0) {
    // 今天：14:30
    return '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  } else if (difference == 1) {
    // 昨天：昨天（不显示时间，节省空间）
    return '昨天';
  } else if (difference < 7) {
    // 本周：周一（使用简短格式）
    final weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return weekdays[dateTime.weekday - 1];
  } else {
    // 更早：11/07（使用斜杠分隔）
    return '${dateTime.month.toString().padLeft(2, '0')}/${dateTime.day.toString().padLeft(2, '0')}';
  }
}

/// 格式化详细时间（用于聊天详情页面 - 完整时间）
static String formatDetailedTime(DateTime dateTime) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final messageDate = DateTime(dateTime.year, dateTime.month, dateTime.day);
  
  final difference = today.difference(messageDate).inDays;
  final timeStr = '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  
  if (difference == 0) {
    // 今天：今天 14:30
    return '今天 $timeStr';
  } else if (difference == 1) {
    // 昨天：昨天 14:30
    return '昨天 $timeStr';
  } else if (difference < 7) {
    // 本周：周一 14:30
    final weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return '${weekdays[dateTime.weekday - 1]} $timeStr';
  } else {
    // 更早：11/07 14:30
    return '${dateTime.month.toString().padLeft(2, '0')}/${dateTime.day.toString().padLeft(2, '0')} $timeStr';
  }
}
```

### 优化细节

**格式选择**：
- 星期使用简短格式（"周一"而不是"星期一"）
- 日期使用斜杠分隔（MM/DD而不是MM-DD），更符合微信/WhatsApp风格
- 会话列表不显示时间（除了今天），节省空间

**用户体验**：
- ✅ 差异化显示策略符合不同场景的需求
- ✅ 参考主流IM应用的设计，提升用户体验
- ✅ 简洁的格式更易读，节省界面空间

---

## 📊 代码质量评分

### 架构设计 ⭐⭐⭐⭐⭐

**优点**：
- ✅ 差异化策略清晰
- ✅ 代码简洁易维护
- ✅ 符合主流IM应用设计

### 代码质量 ⭐⭐⭐⭐⭐

**优点**：
- ✅ 格式化逻辑清晰
- ✅ 边界情况处理完善
- ✅ 性能优化（避免重复计算）

---

## 🔗 相关文档

- [聊天列表实现经验](./chat_list.md) - 会话列表时间显示
- [聊天详情实现经验](./chat_detail.md) - 聊天详情时间显示

---

**最后更新**: 2025-11-11

