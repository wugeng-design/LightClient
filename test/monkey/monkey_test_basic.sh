#!/bin/bash
# Android Monkey测试 - 基础版本
# 用于AriseEdx Flutter应用的随机UI测试

# ============================================
# 配置区域 - 请根据实际情况修改
# ============================================

# 应用包名（必须修改为实际的包名）
# 可以通过以下命令获取: adb shell pm list packages | grep arise
PACKAGE_NAME="com.example.arise_edx"  # ⚠️ 请修改为实际包名

# 测试配置
EVENT_COUNT=1000           # 生成的随机事件数量
THROTTLE=300              # 事件间隔(毫秒)

# ============================================
# 测试执行
# ============================================

echo "=========================================="
echo "AriseEdx Monkey测试 - 基础版"
echo "=========================================="
echo "包名: $PACKAGE_NAME"
echo "事件数量: $EVENT_COUNT"
echo "事件间隔: ${THROTTLE}ms"
echo "=========================================="
echo ""

# 检查设备连接
echo "📱 检查设备连接..."
if ! adb devices | grep -q "device$"; then
    echo "❌ 错误: 没有检测到连接的Android设备或模拟器"
    echo "请确保:"
    echo "  1. USB调试已开启"
    echo "  2. 设备已通过USB连接或模拟器已启动"
    echo "  3. 已授权USB调试"
    exit 1
fi
echo "✅ 设备已连接"
echo ""

# 检查应用是否已安装
echo "📦 检查应用安装状态..."
if ! adb shell pm list packages | grep -q "$PACKAGE_NAME"; then
    echo "❌ 错误: 应用 $PACKAGE_NAME 未安装"
    echo "请先安装应用:"
    echo "  flutter install"
    exit 1
fi
echo "✅ 应用已安装"
echo ""

# 启动应用
echo "🚀 启动应用..."
adb shell monkey -p "$PACKAGE_NAME" -c android.intent.category.LAUNCHER 1
sleep 3
echo ""

# 执行Monkey测试
echo "🐵 开始Monkey测试..."
echo "时间: $(date '+%Y-%m-%d %H:%M:%S')"
echo "这可能需要几分钟时间，请耐心等待..."
echo ""

adb shell monkey -p "$PACKAGE_NAME" \
    --throttle "$THROTTLE" \
    -v \
    "$EVENT_COUNT"

# 获取测试结果
EXIT_CODE=$?

echo ""
echo "=========================================="
if [ $EXIT_CODE -eq 0 ]; then
    echo "✅ Monkey测试完成"
    echo "   未检测到崩溃"
else
    echo "❌ Monkey测试检测到问题"
    echo "   退出码: $EXIT_CODE"
fi
echo "=========================================="
echo ""
echo "💡 提示:"
echo "  - 查看详细日志: adb logcat"
echo "  - 运行高级测试: ./monkey_test_advanced.sh"
echo ""
