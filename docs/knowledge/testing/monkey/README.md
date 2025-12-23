# Android Monkey测试指南

AriseEdx应用的Android Monkey自动化压力测试工具套件。

## 📋 目录

- [什么是Monkey测试](#什么是monkey测试)
- [快速开始](#快速开始)
- [测试脚本说明](#测试脚本说明)
- [使用指南](#使用指南)
- [配置说明](#配置说明)
- [结果分析](#结果分析)
- [常见问题](#常见问题)
- [最佳实践](#最佳实践)

## 什么是Monkey测试

Monkey测试是一种**自动化压力测试**方法，通过向应用发送伪随机的用户事件流（如点击、触摸、手势等）来测试应用的稳定性和健壮性。

### 优点

- ✅ **无需编写测试代码** - Android SDK自带工具
- ✅ **发现边界情况** - 模拟用户的随机操作
- ✅ **压力测试** - 长时间高频操作
- ✅ **崩溃检测** - 自动识别ANR和崩溃
- ✅ **可重现** - 支持随机种子回放

### 适用场景

- 🔍 新功能稳定性测试
- 🚀 版本发布前的压力测试
- 🐛 长时间运行稳定性验证
- 💪 异常场景覆盖

## 快速开始

### 前置条件

1. **Android设备/模拟器**
   ```bash
   # 检查设备连接
   adb devices
   ```

2. **应用已安装**
   ```bash
   # 安装应用
   flutter install
   ```

3. **获取应用包名**
   ```bash
   # 方法1: 查看已安装包
   adb shell pm list packages | grep arise

   # 方法2: 从正在运行的应用获取
   adb shell dumpsys window | grep mCurrentFocus
   ```

### 5分钟快速测试

1. **修改包名**
   ```bash
   # 编辑脚本，修改PACKAGE_NAME
   vi test/monkey/monkey_test_basic.sh
   ```

2. **运行基础测试**
   ```bash
   cd test/monkey
   ./monkey_test_basic.sh
   ```

3. **查看结果**
   - 测试会自动运行1000个随机事件
   - 控制台会显示实时进度
   - 测试结束显示是否有崩溃

## 测试脚本说明

### 1. monkey_test_basic.sh

**基础版本** - 适合快速测试

**特点:**
- 🎯 配置简单，开箱即用
- ⚡ 执行1000个随机事件
- 📊 基础的成功/失败判断

**使用场景:**
- 日常开发快速验证
- CI/CD集成
- 快速冒烟测试

**配置项:**
```bash
PACKAGE_NAME="com.example.arise_edx"  # 应用包名
EVENT_COUNT=1000                       # 事件数量
THROTTLE=300                          # 事件间隔(ms)
```

### 2. monkey_test_advanced.sh

**高级版本** - 完整测试套件

**特点:**
- 🔧 高度可配置
- 📝 详细日志记录
- 🔍 自动崩溃检测
- 📊 生成测试报告
- 💾 保存所有日志

**使用场景:**
- 版本发布前测试
- 深度稳定性验证
- 问题调查和复现

**配置项:**
```bash
# 基础配置
PACKAGE_NAME="com.example.arise_edx"
EVENT_COUNT=5000
THROTTLE=300
SEED=""  # 随机种子，用于复现问题

# 事件类型分布
PCT_TOUCH=40      # 触摸
PCT_MOTION=30     # 滑动
PCT_NAV=10        # 导航
PCT_SYSKEYS=2     # 系统键
PCT_APPSWITCH=5   # 应用切换
PCT_ANYEVENT=5    # 其他事件
```

### 3. analyze_monkey_logs.sh

**日志分析工具**

**功能:**
- 📊 崩溃统计和详情
- ⏰ ANR检测
- ⚡ 异常分类分析
- 🐛 错误和警告统计
- 💾 内存问题检测
- 🎯 Flutter特定问题
- 📈 稳定性评分

**使用:**
```bash
./analyze_monkey_logs.sh test/monkey/logs/logcat_20250113_123456.log
```

## 使用指南

### 基础测试流程

```bash
# 1. 确保设备连接
adb devices

# 2. 确保应用已安装并运行
flutter install

# 3. 获取包名（首次使用）
adb shell pm list packages | grep arise

# 4. 修改脚本中的包名
vi monkey_test_basic.sh
# 将 PACKAGE_NAME="com.example.arise_edx" 改为实际包名

# 5. 运行测试
./monkey_test_basic.sh
```

### 高级测试流程

```bash
# 1. 修改配置
vi monkey_test_advanced.sh

# 2. 运行测试（推荐后台运行长时间测试）
nohup ./monkey_test_advanced.sh > monkey.out 2>&1 &

# 3. 查看实时日志
tail -f test/monkey/logs/monkey_test_*.log

# 4. 等待测试完成（5000事件约需25分钟）

# 5. 分析结果
./analyze_monkey_logs.sh test/monkey/logs/logcat_*.log
```

### 复现问题

如果测试发现问题，可以使用相同的随机种子复现：

```bash
# 1. 从日志中找到随机种子
grep "seed" test/monkey/logs/monkey_test_*.log

# 2. 在高级脚本中设置种子
vi monkey_test_advanced.sh
# 设置: SEED="12345678"

# 3. 再次运行，将执行完全相同的操作序列
./monkey_test_advanced.sh
```

## 配置说明

### 事件数量建议

| 测试类型 | 事件数量 | 预计时间 | 说明 |
|---------|---------|---------|------|
| 快速测试 | 500-1000 | 2-5分钟 | 基础功能验证 |
| 日常测试 | 2000-5000 | 10-25分钟 | 常规稳定性测试 |
| 深度测试 | 10000+ | 1小时+ | 版本发布前测试 |
| 压力测试 | 50000+ | 5小时+ | 长时间稳定性验证 |

### 事件间隔说明

```bash
THROTTLE=0      # 最快速度（不推荐，可能导致误判）
THROTTLE=100    # 快速（适合自动化测试）
THROTTLE=300    # 正常（推荐，模拟真实用户）
THROTTLE=1000   # 慢速（便于观察）
```

### 事件类型分布

建议根据应用特点调整：

**聊天类应用（AriseEdx）:**
```bash
PCT_TOUCH=40      # 点击消息、联系人
PCT_MOTION=30     # 滑动消息列表
PCT_NAV=10        # 返回、菜单
PCT_SYSKEYS=2     # Home、Back
PCT_APPSWITCH=5   # 切换应用（测试后台恢复）
PCT_ANYEVENT=13   # 其他随机事件
```

**游戏类应用:**
```bash
PCT_TOUCH=60      # 更多触摸
PCT_MOTION=20     # 较少滑动
PCT_NAV=5
PCT_SYSKEYS=10    # 更多系统键（测试暂停/恢复）
PCT_ANYEVENT=5
```

## 结果分析

### 日志文件说明

测试完成后会在 `test/monkey/logs/` 目录生成以下文件：

```
logs/
├── monkey_test_20250113_123456.log   # Monkey执行日志
├── logcat_20250113_123456.log        # 完整系统日志
├── crashes_20250113_123456.log       # 崩溃和错误摘要
└── report_20250113_123456.txt        # 测试报告
```

### 读懂测试报告

```
========================================
AriseEdx Monkey测试报告
========================================

测试结果:
  退出码: 0          # 0=成功, 非0=失败
  潜在问题: 0 个      # 崩溃/错误数量

稳定性评分: 95/100 (优秀)
```

**评分标准:**
- **90-100**: 优秀 ✅ - 应用非常稳定
- **70-89**: 良好 ⚠️ - 有少量问题，建议修复
- **50-69**: 一般 ⚠️ - 存在较多问题，需要改进
- **<50**: 较差 ❌ - 严重问题，必须修复

### 分析工具使用

```bash
# 完整分析
./analyze_monkey_logs.sh test/monkey/logs/logcat_*.log

# 输出包含:
# 🔥 崩溃分析 - FATAL EXCEPTION
# ⏰ ANR分析 - 应用无响应
# ⚡ 异常分析 - 各类Exception
# 🐛 错误分析 - Error级别日志
# ⚠️  警告分析 - Warning级别日志
# 💾 内存分析 - GC、OOM
# 🎯 Flutter特定问题
# 📊 总结报告和稳定性评分
```

### 常见问题类型

#### 1. 崩溃 (FATAL EXCEPTION)

**严重程度**: 🔴 严重

**示例日志:**
```
FATAL EXCEPTION: main
Process: com.example.arise_edx, PID: 12345
java.lang.NullPointerException: Attempt to invoke virtual method...
```

**处理建议:**
- 立即修复
- 添加空值检查
- 增加防御性编程

#### 2. ANR (Application Not Responding)

**严重程度**: 🟡 严重

**示例日志:**
```
ANR in com.example.arise_edx (com.example.arise_edx/.MainActivity)
PID: 12345
Reason: Input dispatching timed out
```

**处理建议:**
- 将耗时操作移到后台线程
- 检查网络请求超时
- 优化数据库查询

#### 3. 内存问题

**严重程度**: 🟡 中等

**示例日志:**
```
OutOfMemoryError: Failed to allocate...
```

**处理建议:**
- 检查内存泄漏
- 优化图片加载
- 及时释放资源

## 常见问题

### Q1: 找不到包名怎么办？

```bash
# 方法1: 列出所有包
adb shell pm list packages

# 方法2: 查看当前运行的应用
adb shell dumpsys window | grep mCurrentFocus

# 方法3: 从APK获取
aapt dump badging app.apk | grep package
```

### Q2: 设备未授权

```bash
# 重新授权
adb kill-server
adb start-server
adb devices

# 在设备上点击"允许USB调试"
```

### Q3: Monkey测试一直卡住

**可能原因:**
1. 应用崩溃（默认会停止）
2. 对话框阻塞
3. 网络等待

**解决方案:**
```bash
# 添加忽略崩溃选项（继续测试）
adb shell monkey -p com.example.arise_edx \
  --ignore-crashes \
  --ignore-timeouts \
  --ignore-security-exceptions \
  -v 1000
```

### Q4: 如何只测试特定功能？

**使用白名单/黑名单:**
```bash
# 只允许特定Activity
adb shell monkey -p com.example.arise_edx \
  -c android.intent.category.LAUNCHER \
  1000

# 使用脚本限制点击区域（需自定义）
```

### Q5: 测试结果不稳定

**建议:**
1. 增加事件间隔 (THROTTLE)
2. 减少事件数量，多次运行
3. 使用固定随机种子
4. 检查网络环境

## 最佳实践

### 1. 测试前准备

```bash
# ✅ 确保应用是Release版本
flutter build apk --release

# ✅ 清空应用数据
adb shell pm clear com.example.arise_edx

# ✅ 设置稳定的网络环境
# （关闭VPN，使用稳定WiFi）

# ✅ 关闭省电模式
adb shell settings put global low_power 0
```

### 2. 分阶段测试

**阶段1: 快速验证 (5分钟)**
```bash
./monkey_test_basic.sh  # 1000事件
```

**阶段2: 常规测试 (30分钟)**
```bash
# 修改EVENT_COUNT=5000
./monkey_test_advanced.sh
```

**阶段3: 压力测试 (2小时+)**
```bash
# 修改EVENT_COUNT=20000
nohup ./monkey_test_advanced.sh &
```

### 3. CI/CD集成

```yaml
# .github/workflows/monkey-test.yml
name: Monkey Test

on:
  push:
    branches: [ main, develop ]
  pull_request:
    branches: [ main ]

jobs:
  monkey-test:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v2

      - name: Set up Flutter
        uses: subosito/flutter-action@v2

      - name: Build APK
        run: flutter build apk

      - name: Start Emulator
        uses: reactivecircus/android-emulator-runner@v2
        with:
          api-level: 29
          script: |
            flutter install
            cd test/monkey
            ./monkey_test_basic.sh
```

### 4. 定期测试

建议建立测试计划：

- **每日**: 快速测试（1000事件）
- **每周**: 常规测试（5000事件）
- **版本发布前**: 深度测试（20000+事件）
- **重大更新后**: 压力测试（50000+事件）

### 5. 问题跟踪

创建问题跟踪表格：

| 日期 | 版本 | 事件数 | 崩溃 | ANR | 评分 | 状态 |
|-----|------|--------|------|-----|------|------|
| 2025-01-13 | 1.0.0 | 5000 | 0 | 0 | 95 | ✅ |
| 2025-01-14 | 1.0.1 | 5000 | 1 | 0 | 80 | 🔧 |

## 附录

### Monkey命令参考

```bash
# 基础命令
adb shell monkey [options] <event-count>

# 常用选项
-p <package>              # 指定包名
-v                        # 详细日志（可重复-v -v -v）
-s <seed>                 # 随机种子
--throttle <ms>           # 事件间隔

# 事件类型
--pct-touch <percent>     # 触摸事件百分比
--pct-motion <percent>    # 滑动事件
--pct-trackball <percent> # 轨迹球
--pct-nav <percent>       # 导航键
--pct-majornav <percent>  # 主要导航
--pct-syskeys <percent>   # 系统键
--pct-appswitch <percent> # 应用切换
--pct-anyevent <percent>  # 其他事件

# 错误处理
--ignore-crashes          # 忽略崩溃继续测试
--ignore-timeouts         # 忽略超时
--ignore-security-exceptions  # 忽略权限异常
--ignore-native-crashes   # 忽略native崩溃

# 约束
--kill-process-after-error   # 错误后杀死进程
--monitor-native-crashes     # 监控native崩溃
--wait-dbg                   # 等待调试器
```

### 参考资料

- [Android Monkey官方文档](https://developer.android.com/studio/test/monkey)
- [Flutter测试最佳实践](https://docs.flutter.dev/testing)
- [ADB命令大全](https://developer.android.com/studio/command-line/adb)

---

**编写**: AriseEdx测试团队
**更新**: 2025-01-13
**版本**: 1.0.0
