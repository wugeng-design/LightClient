# Pre-Release: Disable Debug Mode

## Summary

发布前必须完成：关闭 IM 模块的调试权限绕过开关，确保生产环境安全。

## Why

当前 `im_permission_provider.dart` 中有调试开关：
```dart
const kImDebugBypassPermissions = true; // 发布前改为 false
```

此开关为 `true` 时：
- 绕过所有权限检查
- 可能暴露敏感功能
- 存在安全风险

## What Changes

### 1. 关闭调试开关
```dart
// Before
const kImDebugBypassPermissions = true;

// After
const kImDebugBypassPermissions = false;
```

### 2. 检查其他调试代码
- 搜索所有 `kDebug` / `kImDebug` 相关常量
- 确保无其他调试后门
- 移除或禁用调试日志

### 3. 条件编译（可选）
```dart
// 更安全的方式
const kImDebugBypassPermissions = kDebugMode; // 仅 debug 构建生效
```

## Impact

- **改动范围**: 极小 (1-5 行)
- **风险**: 低（但遗漏风险高）
- **必须**: 发布前 checklist 必检项

## Acceptance Criteria

- [ ] `kImDebugBypassPermissions = false`
- [ ] 无其他调试后门
- [ ] Release 构建测试通过
