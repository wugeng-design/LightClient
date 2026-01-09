# 版本号管理规范（多平台独立）

> AriseEdx 多平台多环境 Build 号管理系统
> iOS 和 macOS 独立管理，Git commit hash 追踪代码版本

---

## ⚠️ 重要更新

**推荐使用 `scripts/quick_build.sh` 进行构建**

quick_build.sh 是新的统一构建工具，提供：
- ✅ 自动管理 Build 号
- ✅ 后台并行构建
- ✅ 完整的签名和上传流程
- ✅ 支持所有平台（iOS/macOS/Android）

快速使用：
```bash
# 交互式构建
scripts/quick_build.sh

# 构建所有平台内测包
scripts/quick_build.sh all --release --internal

# 构建 iOS 正式包
scripts/quick_build.sh ios --release
```

详见 [README.md](../README.md#构建工具说明)

---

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

### 构建应用（使用 quick_build.sh）

```bash
# iOS 内测包
scripts/quick_build.sh ios --release --internal

# macOS 正式包
scripts/quick_build.sh macos --release

# 所有平台内测包（并行构建）
scripts/quick_build.sh all --release --internal

# 查看构建状态
scripts/quick_build.sh status
```

### 查看 Build 号

```bash
# 查看 .buildnumber 文件
cat .buildnumber

# 或查看特定平台
grep "ios_" .buildnumber
grep "macos_" .buildnumber
```

### 手动管理 Build 号

Build 号由 quick_build.sh 自动管理。如需手动修改，直接编辑 `.buildnumber` 文件：

```bash
# 编辑构建号
vim .buildnumber

# 提交更改
git add .buildnumber
git commit -m "chore: update build numbers"
```

## 工作流程示例

### Staging 环境（TestFlight 内测）

**场景 1: iOS 和 macOS 同步发布**

```bash
# 1. 并行构建所有平台（自动递增 Build 号）
scripts/quick_build.sh all --release --internal --upload

# 2. 查看构建状态
scripts/quick_build.sh status

# 3. 提交 Build 号
git add .buildnumber
git commit -m "chore: bump staging builds - commit $(git rev-parse --short HEAD)"
```

**场景 2: 只发布 iOS**

```bash
# 1. 只构建 iOS（自动递增 Build 号）
scripts/quick_build.sh ios --release --internal --upload

# 2. 提交 Build 号
git add .buildnumber
git commit -m "chore: bump iOS staging build"

# macOS Build 号保持不变
```

### Production 环境（正式发布）

```bash
# 1. 切换到 main 分支
git checkout main && git pull

# 2. 构建所有平台正式包
scripts/quick_build.sh all --release

# 3. 验证构建
scripts/verify_build_config.sh build_output/ios/Runner.ipa

# 4. 提交并打标签
git add .buildnumber
git commit -m "chore: bump production builds"

VERSION="1.0.0"
GIT_HASH=$(git rev-parse --short HEAD)
git tag -a "v${VERSION}" -m "Release v${VERSION} (${GIT_HASH})"
git push && git push --tags

# 5. 手动上传到 App Store Connect（或使用 --upload）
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

### Q: 如何查看当前的 Build 号？
**A**:
```bash
# 查看所有 Build 号
cat .buildnumber

# 查看特定平台
grep "macos_staging" .buildnumber
grep "ios_" .buildnumber
```

### Q: CI/CD 如何集成？
**A**:
```yaml
# GitHub Actions 示例
- name: Build iOS Staging
  run: |
    # 使用 quick_build.sh 自动管理构建号
    scripts/quick_build.sh ios --release --internal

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
| `scripts/quick_build.sh` | 统一构建工具（自动管理 Build 号）|
| `scripts/verify_build_config.sh` | 验证构建配置 |
| `scripts/lib/version.sh` | Build 号管理函数库 |

---

**核心优势**: iOS 和 macOS 独立发布 + Git commit hash 精确追踪代码版本
