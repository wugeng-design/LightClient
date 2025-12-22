# Monkey测试 - 快速开始

## 什么是Monkey测试？

Monkey测试通过向应用发送**大量随机操作**（点击、滑动、输入等）来测试应用的稳定性。

## 3步开始

### 1️⃣ 准备环境

```bash
# 连接Android设备或启动模拟器
adb devices

# 安装应用
flutter install
```

### 2️⃣ 运行设置

```bash
cd test/monkey
./setup.sh
```

这个向导会：
- ✅ 检测设备和应用
- ✅ 自动配置包名
- ✅ 一键完成设置

### 3️⃣ 开始测试

```bash
# 快速测试（5分钟）
./monkey_test_basic.sh

# 或者完整测试（30分钟，包含详细分析）
./monkey_test_advanced.sh
```

## 查看结果

测试完成后会显示：
- ✅ 崩溃数量
- ✅ ANR（无响应）数量  
- ✅ 稳定性评分

## 更多信息

- 📖 完整文档: [README.md](README.md)
- 🔧 配置选项: 编辑 `monkey_test_*.sh` 脚本
- 📊 日志分析: `./analyze_monkey_logs.sh logs/logcat_*.log`

---

**首次使用推荐**: 先运行 `./setup.sh` 然后 `./monkey_test_basic.sh`
