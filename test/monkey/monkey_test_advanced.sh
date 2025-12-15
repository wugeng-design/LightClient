#!/bin/bash
# Android Monkey测试 - 高级版本
# 包含详细日志、崩溃检测、结果分析

# ============================================
# 配置区域
# ============================================

# 应用包名（必须修改）
PACKAGE_NAME="com.example.arise_edx"  # ⚠️ 请修改为实际包名

# 测试配置
EVENT_COUNT=5000          # 事件数量（高级测试增加到5000）
THROTTLE=300              # 事件间隔(毫秒)
SEED=""                   # 随机种子（留空则随机，设置后可重现测试）

# 事件类型分布（总和应为100%）
PCT_TOUCH=40              # 触摸事件百分比
PCT_MOTION=30             # 滑动/拖拽事件
PCT_TRACKBALL=0           # 轨迹球事件
PCT_NAV=10                # 导航事件(返回/菜单等)
PCT_MAJORNAV=8            # 主要导航事件
PCT_SYSKEYS=2             # 系统按键(Home/Back等)
PCT_APPSWITCH=5           # 应用切换
PCT_ANYEVENT=5            # 其他事件

# 日志配置
TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
LOG_DIR="test/monkey/logs"
LOG_FILE="$LOG_DIR/monkey_test_$TIMESTAMP.log"
LOGCAT_FILE="$LOG_DIR/logcat_$TIMESTAMP.log"
CRASH_LOG="$LOG_DIR/crashes_$TIMESTAMP.log"

# ============================================
# 准备工作
# ============================================

# 创建日志目录
mkdir -p "$LOG_DIR"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}=========================================="
echo "AriseEdx Monkey测试 - 高级版"
echo -e "==========================================${NC}"
echo "包名: $PACKAGE_NAME"
echo "事件数量: $EVENT_COUNT"
echo "事件间隔: ${THROTTLE}ms"
echo "日志文件: $LOG_FILE"
echo -e "${BLUE}==========================================${NC}\n"

# ============================================
# 预检查
# ============================================

echo -e "${YELLOW}📋 执行预检查...${NC}"

# 检查设备
echo "  📱 检查设备连接..."
if ! adb devices | grep -q "device$"; then
    echo -e "${RED}  ❌ 没有检测到设备${NC}"
    exit 1
fi
DEVICE_NAME=$(adb shell getprop ro.product.model)
ANDROID_VERSION=$(adb shell getprop ro.build.version.release)
echo -e "  ${GREEN}✅ 设备: $DEVICE_NAME (Android $ANDROID_VERSION)${NC}"

# 检查应用
echo "  📦 检查应用..."
if ! adb shell pm list packages | grep -q "$PACKAGE_NAME"; then
    echo -e "${RED}  ❌ 应用未安装${NC}"
    exit 1
fi
echo -e "  ${GREEN}✅ 应用已安装${NC}"

# 清理旧日志
echo "  🧹 清理设备日志..."
adb logcat -c
echo -e "  ${GREEN}✅ 日志已清理${NC}\n"

# ============================================
# 启动日志收集
# ============================================

echo -e "${YELLOW}📝 启动日志收集...${NC}"

# 后台收集logcat
adb logcat -v time > "$LOGCAT_FILE" 2>&1 &
LOGCAT_PID=$!
echo -e "  ${GREEN}✅ Logcat收集已启动 (PID: $LOGCAT_PID)${NC}\n"

# ============================================
# 启动应用
# ============================================

echo -e "${YELLOW}🚀 启动应用...${NC}"
adb shell monkey -p "$PACKAGE_NAME" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 3
echo -e "  ${GREEN}✅ 应用已启动${NC}\n"

# ============================================
# 执行Monkey测试
# ============================================

echo -e "${BLUE}=========================================="
echo "🐵 开始Monkey测试"
echo -e "==========================================${NC}"
echo "开始时间: $(date '+%Y-%m-%d %H:%M:%S')"
echo ""

# 构建Monkey命令
MONKEY_CMD="adb shell monkey -p $PACKAGE_NAME"
MONKEY_CMD="$MONKEY_CMD --throttle $THROTTLE"
MONKEY_CMD="$MONKEY_CMD --pct-touch $PCT_TOUCH"
MONKEY_CMD="$MONKEY_CMD --pct-motion $PCT_MOTION"
MONKEY_CMD="$MONKEY_CMD --pct-trackball $PCT_TRACKBALL"
MONKEY_CMD="$MONKEY_CMD --pct-nav $PCT_NAV"
MONKEY_CMD="$MONKEY_CMD --pct-majornav $PCT_MAJORNAV"
MONKEY_CMD="$MONKEY_CMD --pct-syskeys $PCT_SYSKEYS"
MONKEY_CMD="$MONKEY_CMD --pct-appswitch $PCT_APPSWITCH"
MONKEY_CMD="$MONKEY_CMD --pct-anyevent $PCT_ANYEVENT"

# 添加随机种子（如果设置）
if [ ! -z "$SEED" ]; then
    MONKEY_CMD="$MONKEY_CMD -s $SEED"
    echo "使用随机种子: $SEED"
fi

# 添加详细日志
MONKEY_CMD="$MONKEY_CMD -v -v -v"

# 忽略崩溃和ANR继续测试（可选）
# MONKEY_CMD="$MONKEY_CMD --ignore-crashes --ignore-timeouts --ignore-security-exceptions"

# 添加事件数量
MONKEY_CMD="$MONKEY_CMD $EVENT_COUNT"

# 执行测试并保存日志
echo "执行命令: $MONKEY_CMD"
echo ""

eval $MONKEY_CMD 2>&1 | tee "$LOG_FILE"

EXIT_CODE=${PIPESTATUS[0]}

echo ""
echo "结束时间: $(date '+%Y-%m-%d %H:%M:%S')"

# ============================================
# 停止日志收集
# ============================================

echo ""
echo -e "${YELLOW}🛑 停止日志收集...${NC}"
kill $LOGCAT_PID 2>/dev/null
wait $LOGCAT_PID 2>/dev/null
echo -e "  ${GREEN}✅ Logcat收集已停止${NC}\n"

# ============================================
# 分析结果
# ============================================

echo -e "${BLUE}=========================================="
echo "📊 分析测试结果"
echo -e "==========================================${NC}\n"

# 检查崩溃
echo "🔍 检查崩溃和错误..."
grep -E "(CRASH|ANR|Exception|Error)" "$LOGCAT_FILE" > "$CRASH_LOG" 2>/dev/null

CRASH_COUNT=$(wc -l < "$CRASH_LOG" 2>/dev/null || echo "0")

if [ "$CRASH_COUNT" -gt 0 ]; then
    echo -e "${RED}  ❌ 检测到 $CRASH_COUNT 个潜在问题${NC}"
    echo "  详细信息: $CRASH_LOG"
    echo ""
    echo "  前10个错误:"
    head -10 "$CRASH_LOG" | sed 's/^/    /'
else
    echo -e "${GREEN}  ✅ 未检测到明显崩溃或错误${NC}"
    rm -f "$CRASH_LOG"
fi

echo ""

# 统计信息
echo "📈 测试统计:"
echo "  - 执行事件数: $EVENT_COUNT"
echo "  - 日志文件大小: $(du -h "$LOG_FILE" | cut -f1)"
echo "  - Logcat大小: $(du -h "$LOGCAT_FILE" | cut -f1)"
echo ""

# ============================================
# 生成报告
# ============================================

REPORT_FILE="$LOG_DIR/report_$TIMESTAMP.txt"

cat > "$REPORT_FILE" << EOF
========================================
AriseEdx Monkey测试报告
========================================

测试信息:
  时间: $TIMESTAMP
  包名: $PACKAGE_NAME
  设备: $DEVICE_NAME (Android $ANDROID_VERSION)

测试配置:
  事件数量: $EVENT_COUNT
  事件间隔: ${THROTTLE}ms
  随机种子: ${SEED:-随机}

事件分布:
  触摸: ${PCT_TOUCH}%
  滑动: ${PCT_MOTION}%
  导航: ${PCT_NAV}%
  系统键: ${PCT_SYSKEYS}%
  应用切换: ${PCT_APPSWITCH}%
  其他: ${PCT_ANYEVENT}%

测试结果:
  退出码: $EXIT_CODE
  潜在问题: $CRASH_COUNT 个

日志文件:
  Monkey日志: $LOG_FILE
  系统日志: $LOGCAT_FILE
  错误日志: ${CRASH_LOG:-无}

========================================
EOF

echo "📄 测试报告: $REPORT_FILE"
echo ""

# ============================================
# 最终结果
# ============================================

echo -e "${BLUE}=========================================="
if [ $EXIT_CODE -eq 0 ] && [ "$CRASH_COUNT" -eq 0 ]; then
    echo -e "${GREEN}✅ 测试完成 - 未发现问题${NC}"
elif [ "$CRASH_COUNT" -gt 0 ]; then
    echo -e "${YELLOW}⚠️  测试完成 - 发现 $CRASH_COUNT 个潜在问题${NC}"
    echo "请查看错误日志: $CRASH_LOG"
else
    echo -e "${RED}❌ 测试异常结束 (退出码: $EXIT_CODE)${NC}"
fi
echo -e "${BLUE}==========================================${NC}\n"

# 提示后续操作
echo "💡 后续操作:"
echo "  - 查看完整报告: cat $REPORT_FILE"
echo "  - 查看错误日志: cat $CRASH_LOG"
echo "  - 分析日志: ./analyze_monkey_logs.sh $LOGCAT_FILE"
echo ""

exit $EXIT_CODE
