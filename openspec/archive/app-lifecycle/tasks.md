# App 业务生命周期 - 前端任务

> 更新: 2026-01-09
> 范围: 纯前端
> Track: B (独立功能)
> **状态: ✅ 已归档**

> **注意**: IM 相关任务已拆分到 `im-lifecycle` (Track A)

---

## Phase 1: Token 登录 (P1)
- [x] Token 登录流程
- [x] Token 刷新机制
- [x] Token 过期处理
- [x] Token 安全存储

## Phase 2: 业务数据治理 (P1)
- [x] 登录时业务数据初始化
- [x] 登出时业务数据清理
- [x] 用户切换数据隔离

## Phase 3: 缓存管理 (P1)
- [x] 业务缓存定期清理
- [x] 缓存大小限制
- [x] 手动清理入口（设置页）

## Phase 4: 多环境配置 (P1)
- [x] 开发/测试/生产环境配置
- [x] 环境切换机制
- [x] 配置分发

## Phase 5: 测试
- [x] Token 登录测试
- [x] 数据清理测试
- [x] 缓存管理测试
- [x] 多环境切换测试

---

## Dependencies (非我方任务)

| 依赖项 | 负责方 | 状态 |
|--------|--------|------|
| Token 登录 API | 后端 | ✅ 已完成 |
| 环境配置服务 | 运维 | ✅ 已配置 |

---

## 实现文件索引

### 认证模块
- `lib/features/auth/presentation/providers/auth_provider.dart` - AuthNotifier
- `lib/features/auth/domain/usecases/login_usecase.dart` - 登录
- `lib/features/auth/domain/usecases/refresh_token_usecase.dart` - Token刷新
- `lib/core/http/auth/auth_interceptor.dart` - 智能认证拦截器
- `lib/core/storage/secure_storage_service.dart` - 安全存储

### 配置模块
- `lib/core/config/app_settings.dart` - 多环境配置
- `lib/shared/debug/env_switch_page.dart` - 环境切换UI

### 缓存模块
- `lib/core/cache/user_cache_manager.dart` - 业务缓存管理
- `lib/core/storage/storage_manager.dart` - 目录隔离
- `lib/features/im_v2/data/services/file_cache_service.dart` - 文件缓存

---

## 归档检查

- [x] ✅ 所有功能任务已完成
- [x] ✅ 测试任务已完成
- [x] ✅ 代码已合并到主分支
- [x] ✅ 归档日期: 2026-01-09
