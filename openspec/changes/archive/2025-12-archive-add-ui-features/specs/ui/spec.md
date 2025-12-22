# UI Capability - Delta Specs

## ADDED Requirements

### Requirement: User Repository

系统 SHALL 提供用户数据访问接口，支持获取和更新用户信息。

#### Scenario: Get current user
- **WHEN** 应用需要显示当前用户信息
- **THEN** 调用 `UserRepository.getCurrentUser()`
- **AND** 返回用户实体（头像、昵称、角色）

#### Scenario: Update user profile
- **WHEN** 用户修改个人信息并保存
- **THEN** 调用 `UserRepository.updateUser()`
- **AND** 成功后刷新本地缓存

---

### Requirement: Feedback Repository

系统 SHALL 提供问题反馈提交接口。

#### Scenario: Submit feedback
- **WHEN** 用户在反馈页面提交问题
- **THEN** 调用 `FeedbackRepository.submit()`
- **AND** 包含：问题类型、描述、截图（可选）
- **AND** 成功后显示提交成功提示

---

### Requirement: Draft Auto-Save

系统 SHALL 支持作业页面草稿自动保存。

#### Scenario: Auto-save draft
- **WHEN** 用户在创建作业页面编辑内容
- **AND** 停止输入 3 秒后
- **THEN** 自动保存草稿到本地存储

#### Scenario: Restore draft
- **WHEN** 用户重新进入创建作业页面
- **AND** 存在未提交的草稿
- **THEN** 提示是否恢复草稿
- **AND** 用户确认后恢复内容

---

### Requirement: Desktop Sidebar

系统 SHALL 在桌面端提供侧边栏导航。

#### Scenario: Show sidebar on desktop
- **WHEN** 应用窗口宽度 ≥840dp
- **THEN** 显示左侧 NavigationRail
- **AND** 隐藏底部 Tab 导航

#### Scenario: Sidebar items
- **WHEN** 侧边栏显示
- **THEN** 包含与底部 Tab 相同的导航项
- **AND** 支持展开/收起

---

## MODIFIED Requirements

### Requirement: Navigation Structure

系统 SHALL 提供响应式导航结构，移动端使用底部 Tab，桌面端使用侧边栏。

#### Scenario: Mobile navigation
- **WHEN** 应用在移动端运行 (<840dp)
- **THEN** 显示底部 Tab 导航
- **AND** 包含: 首页、学习/工作台、消息、我的

#### Scenario: Desktop navigation
- **WHEN** 应用在桌面端运行 (≥840dp)
- **THEN** 显示侧边栏导航 (NavigationRail)
- **AND** 侧边栏显示用户头像和版本号
