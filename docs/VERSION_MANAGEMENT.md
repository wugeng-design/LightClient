# 版本号管理规范（多平台独立）

> AriseEdx 多平台多环境 Build 号管理系统
> iOS 和 macOS 独立管理，Git commit hash 追踪代码版本

## Build 号规则

通过 **Build 号位数** 区分环境，**平台独立管理**：

| 环境 | Build 号范围 | 位数 | 构建模式 | Bundle ID |
|------|-------------|------|----------|-----------|
| **Production** | 100-999 | 3 位 | Release | com.light.v1 |
| **Staging** | 1000-9999 | 4 位 | Profile | com.light.v1.staging |
| **Dev** | 10000-99999 | 5 位 | Debug | com.light.v1.dev |

**平台独立**：iOS 和 macOS 各自维护 Build 号，发布互不影响。

## 判断相同代码

虽然 iOS 和 macOS 的 Build 号独立，但通过 **Git commit hash** 判断是否相同代码：

```
iOS:   版本 1.0.0 (1001) - Commit: 9ab1f15
macOS: 版本 1.0.0 (1002) - Commit: 9ab1f15
                           ^^^^^^^^
                           相同 commit = 相同代码
```

## 快速开始

### 构建应用

```bash
# iOS Staging 环境
scripts/build_with_version.sh ios staging

# macOS Production 环境
scripts/build_with_version.sh macos production

# iOS Dev 环境
scripts/build_with_version.sh ios dev
```

### 查看 Build 号

```bash
# iOS Staging
scripts/get_build_number.sh ios staging

# macOS Production
scripts/get_build_number.sh macos production
```

### 手动递增 Build 号

```bash
# iOS Staging
scripts/increment_build_number.sh ios staging

# macOS Production
scripts/increment_build_number.sh macos production
```

## 工作流程示例

### Staging 环境（TestFlight 内测）

**场景 1: iOS 和 macOS 同步发布**

```bash
# 1. iOS 构建
scripts/build_with_version.sh ios staging
# Build: 1001, Commit: 9ab1f15

# 2. macOS 构建
scripts/build_with_version.sh macos staging
# Build: 1002, Commit: 9ab1f15

# 3. 提交 Build 号
git add .buildnumber
git commit -m "chore: bump staging builds (iOS: 1001, macOS: 1002) - commit 9ab1f15"

# 4. 两个平台分别 Archive 上传
```

**场景 2: 只发布 iOS**

```bash
# 1. 只构建 iOS
scripts/build_with_version.sh ios staging
# Build: 1001, Commit: 9ab1f15

# 2. 提交 Build 号
git add .buildnumber
git commit -m "chore: bump iOS staging build to 1001"

# 3. 只 Archive iOS
# macOS Build 号保持不变
```

### Production 环境（正式发布）

```bash
# 1. 切换到 main 分支
git checkout main && git pull

# 2. iOS 构建
scripts/build_with_version.sh ios production
# Build: 100, Commit: a1b2c3d

# 3. macOS 构建
scripts/build_with_version.sh macos production
# Build: 100, Commit: a1b2c3d

# 4. 提交并打标签
git add .buildnumber
git commit -m "chore: bump production builds (iOS: 100, macOS: 100)"

VERSION="1.0.0"
GIT_HASH=$(git rev-parse --short HEAD)
git tag -a "v${VERSION}+ios100+macos100" -m "Release v${VERSION} (${GIT_HASH})"
git push && git push --tags
```

## .buildnumber 文件格式

```properties
# iOS Build 号
ios_production=100
ios_staging=1001
ios_dev=10000

# macOS Build 号
macos_production=100
macos_staging=1002
macos_dev=10000

# 最后更新时间（格式: 平台_环境=时间戳,git_commit）
last_update_ios_staging=2025-12-23 17:43:05,9ab1f15
last_update_macos_staging=2025-12-23 17:45:12,9ab1f15
```

## Git Commit Hash 使用

### 在 Flutter 代码中访问

构建时会通过 `--dart-define` 传递：

```dart
// 在 Flutter 代码中获取
const gitCommit = String.fromEnvironment('GIT_COMMIT', defaultValue: 'unknown');
const gitBranch = String.fromEnvironment('GIT_BRANCH', defaultValue: 'unknown');

// 在关于页显示
Text('版本 $version ($buildNumber)')
Text('平台: $platform')
Text('Commit: $gitCommit')
Text('分支: $gitBranch')
```

### 在关于页显示

```
版本 1.0.0 (1001)
iOS
环境: Staging
Commit: 9ab1f15
分支: feature/appstore-review
构建时间: 2025-12-23 17:43
```

### 对比不同平台构建

```bash
# 查看 .buildnumber 文件
cat .buildnumber

# iOS Staging:  Build 1001, Commit 9ab1f15
# macOS Staging: Build 1002, Commit 9ab1f15
# → 相同 commit，说明代码一致
```

## FAQ

### Q: 为什么 iOS 和 macOS 的 Build 号不同？
**A**: 
- 独立管理更灵活，可以单独发布某个平台
- 例如只修复 iOS 的 bug，不需要重新构建 macOS
- 符合 App Store Connect 的独立提交机制

### Q: 如何判断两个平台是否相同代码？
**A**: 
- 查看 `.buildnumber` 文件中的 `git_commit`
- 相同的 commit hash = 相同的代码
- 在 App 关于页也会显示 commit hash

### Q: 如果忘记 macOS 的 Build 号怎么办？
**A**:
```bash
# 查看当前 Build 号
scripts/get_build_number.sh macos staging

# 查看最后更新信息
grep "macos_staging" .buildnumber
```

### Q: CI/CD 如何集成？
**A**:
```yaml
# GitHub Actions 示例
- name: Build iOS Staging
  run: |
    scripts/increment_build_number.sh ios staging
    BUILD_NUM=$(scripts/get_build_number.sh ios staging)
    flutter build ios --profile --build-number=$BUILD_NUM

- name: Commit Build Number
  run: |
    git add .buildnumber
    git commit -m "chore: bump iOS staging build [skip ci]"
    git push
```

## 版本号示例

### 同步发布（相同代码）

```
版本 1.0.0:
├─ iOS:   1.0.0 (100)  Commit: a1b2c3d  → Production
├─ macOS: 1.0.0 (100)  Commit: a1b2c3d  → Production
                       ^^^^^^^^ 相同代码
```

### 独立发布（不同代码）

```
iOS 修复 bug:
├─ iOS:   1.0.1 (101)  Commit: b2c3d4e  → 修复了 iOS bug
├─ macOS: 1.0.0 (100)  Commit: a1b2c3d  → 未修改
                       ^^^^^^^^ 代码不同
```

## 文件和脚本

| 文件/脚本 | 用途 |
|----------|------|
| `.buildnumber` | 存储所有平台的 Build 号和 commit |
| `scripts/build_with_version.sh` | 自动递增并构建（带 commit hash）|
| `scripts/increment_build_number.sh` | 递增 Build 号（记录 commit）|
| `scripts/get_build_number.sh` | 获取当前 Build 号 |
| `scripts/verify_build_config.sh` | 验证构建配置 |

---

**核心优势**: iOS 和 macOS 独立发布 + Git commit hash 精确追踪代码版本
