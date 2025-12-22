# Pre-Release: IM Account Mapping

## Summary

发布前必须完成：从后端 API 获取业务系统用户到 IM 账号的映射，替换当前的调试模式硬编码。

## Why

当前 `auth_im_mapper.dart` 中的 IM 账号映射是硬编码的调试数据：
- 只在 Debug 模式下工作
- 无法映射真实用户
- 生产环境无法正常登录 IM

## Current State

```dart
// auth_im_mapper.dart
// TODO: 从后端 API 获取 IM 账号映射
// 当前仅 Debug 模式，硬编码测试账号
```

## What Changes

### 1. 后端 API 对接
- 调用后端接口获取当前用户的 IM 账号信息
- 接口可能返回: `{ imJid: "user@xmpp.domain", imPassword: "xxx" }`
- 或通过 token 交换机制获取

### 2. AuthImMapper 重构
- 移除硬编码的测试账号
- 实现真实的 API 调用
- 缓存映射结果（避免重复请求）

### 3. 错误处理
- API 失败时的降级策略
- 用户提示（无法连接 IM）

## Impact

- **改动范围**: 小 (~50-100 行)
- **风险**: 中（影响 IM 登录流程）
- **依赖**: 需要后端提供 API

## Pre-Conditions

- [ ] 确认后端 API 接口规范
- [ ] 确认 IM 账号分配策略（自动创建 or 预分配）

## Acceptance Criteria

- [ ] 生产环境用户可正常登录 IM
- [ ] 移除所有调试硬编码
- [ ] API 失败有友好提示
