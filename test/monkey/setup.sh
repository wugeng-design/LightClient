#!/bin/bash
# Monkey测试环境设置向导

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}╔══════════════════════════════════════╗"
echo "║   Monkey测试环境设置向导            ║"
echo -e "╚══════════════════════════════════════╝${NC}\n"

# 1. 检查adb
echo -e "${YELLOW}1️⃣  检查ADB工具...${NC}"
if command -v adb &> /dev/null; then
    echo -e "${GREEN}   ✅ ADB已安装: $(adb version | head -1)${NC}"
else
    echo -e "${RED}   ❌ ADB未安装${NC}"
    echo "   请安装Android SDK Platform Tools"
    echo "   下载: https://developer.android.com/studio/releases/platform-tools"
    exit 1
fi
echo ""

# 2. 检查设备
echo -e "${YELLOW}2️⃣  检查Android设备...${NC}"
DEVICES=$(adb devices | grep -v "List" | grep "device$" | wc -l)

if [ "$DEVICES" -eq 0 ]; then
    echo -e "${RED}   ❌ 未检测到设备${NC}"
    echo "   请确保:"
    echo "   • USB调试已开启"
    echo "   • 设备已连接或模拟器已启动"
    echo "   • 已授权USB调试"
    exit 1
elif [ "$DEVICES" -eq 1 ]; then
    DEVICE_NAME=$(adb shell getprop ro.product.model 2>/dev/null)
    ANDROID_VER=$(adb shell getprop ro.build.version.release 2>/dev/null)
    echo -e "${GREEN}   ✅ 已连接设备: $DEVICE_NAME (Android $ANDROID_VER)${NC}"
else
    echo -e "${YELLOW}   ⚠️  检测到多个设备 ($DEVICES 个)${NC}"
    echo "   请使用 'adb -s <device-id> shell' 指定设备"
    adb devices
fi
echo ""

# 3. 查找应用包名
echo -e "${YELLOW}3️⃣  查找应用包名...${NC}"
echo "   搜索包含 'arise' 的应用包..."

PACKAGES=$(adb shell pm list packages | grep -i "arise" || true)

if [ -z "$PACKAGES" ]; then
    echo -e "${YELLOW}   ⚠️  未找到相关应用${NC}"
    echo "   请先安装应用: flutter install"
    echo ""
    echo "   或手动查找包名:"
    echo "   adb shell pm list packages | grep <关键词>"

    # 提供默认值
    DEFAULT_PACKAGE="com.example.arise_edx"
else
    echo -e "${GREEN}   ✅ 找到以下应用:${NC}"
    echo "$PACKAGES" | sed 's/package:/     • /'
    echo ""

    # 提取第一个包名作为默认值
    DEFAULT_PACKAGE=$(echo "$PACKAGES" | head -1 | sed 's/package://')
fi

echo ""
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${YELLOW}请输入应用包名${NC}"
echo -e "默认: ${GREEN}$DEFAULT_PACKAGE${NC}"
read -p "包名 (直接回车使用默认): " INPUT_PACKAGE

if [ -z "$INPUT_PACKAGE" ]; then
    PACKAGE_NAME="$DEFAULT_PACKAGE"
else
    PACKAGE_NAME="$INPUT_PACKAGE"
fi

echo ""
echo -e "${GREEN}✅ 使用包名: $PACKAGE_NAME${NC}"
echo ""

# 4. 验证应用
echo -e "${YELLOW}4️⃣  验证应用安装...${NC}"
if adb shell pm list packages | grep -q "^package:$PACKAGE_NAME$"; then
    echo -e "${GREEN}   ✅ 应用已安装${NC}"

    # 获取应用信息
    APP_VERSION=$(adb shell dumpsys package "$PACKAGE_NAME" | grep "versionName" | head -1 | sed 's/.*versionName=//' || echo "未知")
    echo "   版本: $APP_VERSION"
else
    echo -e "${RED}   ❌ 应用未安装${NC}"
    echo "   请先安装: flutter install"
    exit 1
fi
echo ""

# 5. 更新脚本配置
echo -e "${YELLOW}5️⃣  更新测试脚本配置...${NC}"

# 更新基础脚本
if [ -f "monkey_test_basic.sh" ]; then
    sed -i.bak "s/PACKAGE_NAME=\".*\"/PACKAGE_NAME=\"$PACKAGE_NAME\"/" monkey_test_basic.sh
    echo -e "${GREEN}   ✅ 已更新 monkey_test_basic.sh${NC}"
fi

# 更新高级脚本
if [ -f "monkey_test_advanced.sh" ]; then
    sed -i.bak "s/PACKAGE_NAME=\".*\"/PACKAGE_NAME=\"$PACKAGE_NAME\"/" monkey_test_advanced.sh
    echo -e "${GREEN}   ✅ 已更新 monkey_test_advanced.sh${NC}"
fi

# 删除备份文件
rm -f *.bak

echo ""

# 6. 完成
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}✅ 设置完成！${NC}"
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo "📝 下一步:"
echo ""
echo "  ${YELLOW}快速测试 (推荐先运行)${NC}"
echo "  ./monkey_test_basic.sh"
echo ""
echo "  ${YELLOW}完整测试 (包含详细日志)${NC}"
echo "  ./monkey_test_advanced.sh"
echo ""
echo "  ${YELLOW}查看帮助文档${NC}"
echo "  cat README.md"
echo ""
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
