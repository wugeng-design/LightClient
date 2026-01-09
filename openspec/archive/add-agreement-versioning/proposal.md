# Proposal: Add Agreement Versioning

## Summary

实现用户协议和隐私政策的版本管理功能，支持协议更新时重新获取用户同意，满足 App Store 合规要求。

## Motivation

当前实现存在以下问题：

1. **无版本追踪**：协议内容更新后，已同意过的用户不会再次看到新协议
2. **无同意记录**：未记录用户同意的具体版本，无法满足合规审计需求
3. **无强制更新机制**：重大条款变更时无法强制用户重新同意

## Goals

- [ ] 服务端返回协议版本信息
- [ ] 客户端存储已同意的版本号
- [ ] 版本不同时触发重新同意流程
- [ ] 上报同意记录到服务端
- [ ] 支持强制/非强制更新模式

## Non-Goals

- 不涉及协议内容的编辑后台
- 不涉及协议内容的多语言版本管理
- 不涉及协议内容的 diff 展示

## Design Reference

完整 API 设计文档：[`docs/api/agreement-version-api-design.md`](../../../docs/api/agreement-version-api-design.md)

## Affected Capabilities

| Capability | Change Type |
|------------|-------------|
| `app-compliance` | ADDED (新建) |

## Dependencies

- 服务端需先完成 API 开发
- 依赖现有 `agreement_dialog.dart` 组件
- 依赖现有 `AppConfigStorage` 存储机制

## Risks

| Risk | Mitigation |
|------|------------|
| 网络错误导致无法检查版本 | 降级策略：已同意过的用户可离线进入 |
| 频繁弹窗影响体验 | `force_agree` 控制是否强制 |
