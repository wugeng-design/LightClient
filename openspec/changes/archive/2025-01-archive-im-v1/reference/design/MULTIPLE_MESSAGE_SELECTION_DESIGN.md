# 多选消息模式技术方案

> **最后更新**：2025-11-11  
> **状态**：✅ 已实现（使用chatMessageBuilder方案）

---

## 🎯 功能需求

1. **多选模式切换**：进入/退出多选模式
2. **消息选择**：选择/取消选择消息，显示选中状态
3. **批量操作**：批量转发、批量删除

---

## ✅ 当前实现（chatMessageBuilder方案）

### 实现方式

使用 `flutter_chat_core` 的 `Builders.chatMessageBuilder` 包装消息，在多选模式下显示复选框和背景色。

**关键代码**（`im_chat_detail_page.dart:587-669`）：

```dart
chatMessageBuilder: _isSelectionMode
  ? (context, message, index, animation, child, {isRemoved, required isSentByMe, groupStatus}) {
      final isSelected = _selectedMessageIds.contains(message.id);

      return Stack(
        children: [
          // 消息内容：保持原始对齐，左侧留出checkbox空间
          Padding(
            padding: const EdgeInsets.only(left: 48),
            child: Align(
              alignment: isSentByMe
                  ? AlignmentDirectional.centerEnd
                  : AlignmentDirectional.centerStart,
              child: GestureDetector(
                onTap: () => _toggleMessageSelection(message.id),
                child: Stack(
                  children: [
                    child, // 原始消息气泡
                    // 选中时叠加半透明背景
                    if (isSelected)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: theme.primary.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Checkbox固定在左侧
          Positioned(
            left: 4,
            top: 12,
            child: Checkbox(
              value: isSelected,
              onChanged: (value) => _toggleMessageSelection(message.id),
            ),
          ),
        ],
      );
    }
  : null,
```

### 功能特性

- ✅ **复选框显示**：多选模式下，每条消息左侧显示复选框
- ✅ **背景色反馈**：选中的消息显示半透明背景色
- ✅ **点击交互**：点击消息或复选框都可以切换选中状态
- ✅ **长按支持**：长按消息也可以切换选中状态
- ✅ **触觉反馈**：选择/取消选择时提供震动反馈
- ✅ **对齐保持**：保持原始消息对齐方式（左对齐/右对齐）

### 状态管理

```dart
class _ImChatDetailPageState extends ConsumerState<ImChatDetailPage> {
  bool _isSelectionMode = false;
  Set<String> _selectedMessageIds = {};

  void _toggleSelectionMode() {
    setState(() {
      _isSelectionMode = !_isSelectionMode;
      if (!_isSelectionMode) {
        _selectedMessageIds.clear();
      }
    });
  }

  void _toggleMessageSelection(String messageId) {
    setState(() {
      if (_selectedMessageIds.contains(messageId)) {
        _selectedMessageIds.remove(messageId);
      } else {
        _selectedMessageIds.add(messageId);
      }
    });
    HapticFeedback.selectionClick();
  }
}
```

### AppBar工具栏

```dart
AppBar(
  actions: [
    if (!_isSelectionMode)
      IconButton(icon: Icon(Icons.checklist), onPressed: _toggleSelectionMode)
    else ...[
      // 显示选中数量
      Center(child: Text('已选择 ${_selectedMessageIds.length} 条')),
      // 批量转发
      IconButton(icon: Icon(Icons.forward), onPressed: _forwardSelectedMessages),
      // 批量删除
      IconButton(icon: Icon(Icons.delete_outline), onPressed: _deleteSelectedMessages),
      // 取消多选
      IconButton(icon: Icon(Icons.close), onPressed: _toggleSelectionMode),
    ],
  ],
)
```

---

## 📊 方案优势

| 特性 | chatMessageBuilder方案 |
|------|----------------------|
| 实现难度 | ⭐⭐ 简单 |
| 用户体验 | ⭐⭐⭐⭐⭐ 极佳 |
| 维护成本 | ⭐⭐⭐⭐⭐ 极低 |
| 是否需要Fork | ❌ 否（官方API） |
| 视觉反馈 | ✅ 复选框 + 背景色 |
| 交互方式 | ✅ 点击/长按都支持 |

---

## 🔧 技术要点

### 1. 对齐逻辑处理

**问题**：`child` 只是消息内容，不包含对齐逻辑。

**解决**：使用 `Align` widget 手动实现对齐：
- 自己发送的消息：`AlignmentDirectional.centerEnd`（右对齐）
- 接收的消息：`AlignmentDirectional.centerStart`（左对齐）

### 2. Checkbox位置

**方案**：使用 `Positioned` 固定在左侧，统一对齐，方便用户勾选。

### 3. 背景色叠加

**方案**：使用 `Stack` + `Positioned.fill` 在消息气泡上叠加半透明背景色。

---

## 📝 相关代码

- `im_chat_detail_page.dart` - 聊天详情页面（多选模式实现）
- `im_provider.dart` - `forwardMessages()` 方法（批量转发逻辑）
- `im_forward_target_page.dart` - 转发目标选择页面

---

## 📚 相关文档

- [多条消息选择实现经验](../implementation/experience/multiple_message_selection.md) - 实现细节、状态管理、批量操作
- [聊天详情实现经验](../implementation/experience/chat_detail.md) - flutter_chat_ui集成、多选模式集成

---

## 🎯 未来优化建议

1. **全选/反选功能**：在AppBar添加全选按钮
2. **动画效果**：选中/取消选中时添加缩放动画
3. **性能优化**：大量消息时优化渲染性能

---

**最后更新**：2025-11-11  
**维护者**：项目团队
