# Tasks: Add Agreement Versioning

> **状态: 📋 已归档 (移交甲方)**
> 归档日期: 2026-01-09
>
> 此功能需要服务端 API 支持，已移交甲方处理。
> 相关 API 设计文档: `docs/brand/agreements/agreement-version-api-design.md`

---

## Prerequisites

- [ ] 服务端完成 `GET /api/v1/agreement/versions` API
- [ ] 服务端完成 `GET /api/v1/agreement/{type}?format=json` API
- [ ] 服务端完成 `POST /api/v1/agreement/consent` API

## Phase 1: Data Models (客户端)

- [ ] 创建 `lib/core/models/agreement_version.dart`
  - [ ] `AgreementVersion` - 版本信息
  - [ ] `AgreementVersionsResponse` - 版本列表响应
  - [ ] `AgreementContent` - 协议内容
  - [ ] `AgreementConsentItem` - 同意项
- [ ] 运行 `build_runner` 生成 freezed 代码

## Phase 2: Local Storage (客户端)

- [ ] 扩展 `lib/core/storage/app_config_storage.dart`
  - [ ] `saveUserAgreementVersion()` / `getUserAgreementVersion()`
  - [ ] `savePrivacyPolicyVersion()` / `getPrivacyPolicyVersion()`
  - [ ] `saveAgreementConsentTime()` / `getAgreementConsentTime()`
  - [ ] `clearAgreementRecords()` (测试用)

## Phase 3: Agreement Service (客户端)

- [ ] 创建 `lib/core/services/agreement_service.dart`
  - [ ] `getVersions()` - 获取版本列表
  - [ ] `getContent()` - 获取协议内容 (JSON)
  - [ ] `getHtmlContent()` - 获取协议内容 (HTML)
  - [ ] `submitConsent()` - 提交同意记录
  - [ ] `checkNeedConsent()` - 检查是否需要同意
- [ ] 创建 `AgreementCheckResult` 结果类

## Phase 4: State Management (客户端)

- [ ] 更新 `lib/shared/providers/agreement_provider.dart`
  - [ ] `agreementServiceProvider`
  - [ ] `agreementCheckProvider` (替换原有 `agreementAcceptedProvider`)
  - [ ] `refreshAgreementStatus()`

## Phase 5: UI Integration (客户端)

- [ ] 更新 `lib/shared/widgets/common/agreement_dialog.dart`
  - [ ] 支持传入 `AgreementVersion` 参数
  - [ ] 显示更新摘要 (`summary`)
  - [ ] 调用 `submitConsent()` 提交记录
- [ ] 更新 `lib/app/app.dart` 启动检查逻辑
  - [ ] 使用 `agreementCheckProvider` 替代旧逻辑
  - [ ] 处理 `forceConsent` 和 `needConsent`

## Phase 6: Testing

- [ ] 单元测试：`AgreementService.checkNeedConsent()`
- [ ] 单元测试：版本比较逻辑
- [ ] Widget 测试：协议弹窗显示
- [ ] 集成测试：完整同意流程

## Phase 7: Documentation

- [ ] 更新 `docs/todo/app-compliance-todo.md` 状态
- [ ] 归档 OpenSpec change

## Validation

- [ ] 首次安装显示协议弹窗
- [ ] 同意后正常进入 App
- [ ] 协议更新后重新弹窗
- [ ] 离线时已同意用户可进入
- [ ] 同意记录正确上报服务器
