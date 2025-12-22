# Tasks

## Implementation

- [ ] **关闭主开关**
  - 文件: `im_permission_provider.dart`
  - 修改: `kImDebugBypassPermissions = false`

- [ ] **搜索其他调试代码**
  - 搜索 `kDebug`, `kImDebug`, `debugMode` 相关
  - 确认无其他绕过逻辑

- [ ] **检查日志级别**
  - 确保敏感信息不输出到 Release 日志
  - 检查 `im_logger.dart` 配置

## Verification

- [ ] Debug 构建：调试功能正常
- [ ] Release 构建：调试功能禁用
- [ ] 权限检查生效
- [ ] 无敏感日志输出

## Release Checklist Item

```markdown
## 发布前检查
- [ ] IM 调试模式已关闭 (kImDebugBypassPermissions = false)
- [ ] IM 账号映射已对接后端 API
```
