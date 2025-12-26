# Capability: App Compliance

用户协议与隐私政策的合规管理能力。

## ADDED Requirements

### Requirement: Agreement Version Check

The system MUST check agreement versions at startup. When the server version differs from the locally stored version, the system SHALL trigger a re-consent flow.

#### Scenario: First Launch

**Given** 用户首次安装应用
**When** 应用启动
**Then** 显示协议弹窗，要求用户同意

#### Scenario: Version Mismatch with Force

**Given** 用户已同意版本 1.0.0
**And** 服务端最新版本为 2.0.0 且 `force_agree=true`
**When** 应用启动
**Then** 显示协议更新弹窗，阻断使用直到同意

#### Scenario: Version Mismatch without Force

**Given** 用户已同意版本 1.0.0
**And** 服务端最新版本为 1.0.1 且 `force_agree=false`
**When** 应用启动
**Then** 可选择提示用户协议有更新，但不阻断使用

#### Scenario: Version Match

**Given** 用户已同意版本 1.0.0
**And** 服务端最新版本为 1.0.0
**When** 应用启动
**Then** 直接进入应用，不显示弹窗

---

### Requirement: Consent Record Submission

The system MUST submit consent records to the server after the user agrees to the agreements. The submission SHALL include version info, timestamp, and device info.

#### Scenario: Submit Consent Successfully

**Given** 用户在协议弹窗中点击"同意"
**When** 系统调用 `POST /api/v1/agreement/consent`
**Then** 服务端记录同意信息
**And** 本地存储更新版本号

#### Scenario: Submit Consent Offline

**Given** 用户在协议弹窗中点击"同意"
**And** 网络不可用
**When** 系统尝试上报
**Then** 本地存储更新版本号
**And** 后续重试上报（可选）

---

### Requirement: Offline Degradation

The system MUST provide graceful degradation when network is unavailable. Users who have previously consented SHALL be allowed to proceed offline.

#### Scenario: Offline with Previous Consent

**Given** 用户之前已同意协议
**And** 网络不可用
**When** 应用启动
**Then** 允许用户进入应用

#### Scenario: Offline without Previous Consent

**Given** 用户从未同意协议
**And** 网络不可用
**When** 应用启动
**Then** 阻断使用，提示检查网络连接

---

### Requirement: Local Version Storage

The system MUST persistently store the agreed agreement version locally. The storage SHALL include version numbers for both user agreement and privacy policy.

#### Scenario: Store Version After Consent

**Given** 用户同意用户协议 v1.2.0 和隐私政策 v1.1.0
**When** 同意流程完成
**Then** 本地存储 `agreement_user_version=1.2.0`
**And** 本地存储 `agreement_privacy_version=1.1.0`
**And** 本地存储 `agreement_consent_time` 为当前时间

#### Scenario: Clear Version for Testing

**Given** 测试需要重置协议状态
**When** 调用 `clearAgreementRecords()`
**Then** 清除所有协议相关存储项
