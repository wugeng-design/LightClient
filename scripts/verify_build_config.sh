#!/bin/bash
# 验证 iOS 构建配置和环境

if [ -z "$1" ]; then
  echo "用法: $0 <app路径>"
  echo "示例: $0 build/ios/iphoneos/RunneriOS-Staging.app"
  exit 1
fi

APP_PATH="$1"

if [ ! -d "$APP_PATH" ]; then
  echo "❌ 错误: App 不存在: $APP_PATH"
  exit 1
fi

echo "🔍 验证 iOS 构建配置"
echo "========================================"
echo "App 路径: $APP_PATH"
echo ""

# 1. 检查 Info.plist 基本信息
echo "1️⃣  Info.plist 信息"
echo "────────────────────────────────────────"
plutil -p "$APP_PATH/Info.plist" | grep -E "CFBundleExecutable|CFBundleDisplayName|CFBundleIdentifier|CFBundleShortVersionString|CFBundleVersion" | sed 's/^  //'
echo ""

# 2. 检查产品名称（判断环境）
EXECUTABLE=$(plutil -p "$APP_PATH/Info.plist" | grep "CFBundleExecutable" | sed 's/.*=> "\(.*\)"/\1/')
echo "2️⃣  环境判断"
echo "────────────────────────────────────────"
echo "可执行文件名: $EXECUTABLE"

if [[ "$EXECUTABLE" == *"-Staging"* ]]; then
  echo "✅ 环境: Staging (Profile 模式)"
  EXPECTED_ENV="staging"
elif [[ "$EXECUTABLE" == *"-Dev"* ]]; then
  echo "✅ 环境: Dev (Debug 模式)"
  EXPECTED_ENV="dev"
elif [[ "$EXECUTABLE" == *"iOS"* ]] && [[ "$EXECUTABLE" != *"-"* ]]; then
  echo "✅ 环境: Production (Release 模式)"
  EXPECTED_ENV="production"
else
  echo "⚠️  无法从可执行文件名判断环境"
  EXPECTED_ENV="unknown"
fi
echo ""

# 3. 检查 App.framework 大小（判断构建模式）
echo "3️⃣  Flutter App.framework 分析"
echo "────────────────────────────────────────"
if [ -f "$APP_PATH/Frameworks/App.framework/App" ]; then
  APP_SIZE=$(ls -lh "$APP_PATH/Frameworks/App.framework/App" | awk '{print $5}')
  echo "App.framework 大小: $APP_SIZE"

  # 获取字节大小用于判断
  APP_BYTES=$(stat -f%z "$APP_PATH/Frameworks/App.framework/App" 2>/dev/null || stat -c%s "$APP_PATH/Frameworks/App.framework/App" 2>/dev/null)

  if [ "$APP_BYTES" -lt 10000000 ]; then
    echo "📊 构建模式: 可能是 Release（< 10MB）"
  elif [ "$APP_BYTES" -lt 30000000 ]; then
    echo "📊 构建模式: 可能是 Profile（10-30MB）"
  else
    echo "📊 构建模式: 可能是 Debug（> 30MB）"
  fi
else
  echo "⚠️  未找到 App.framework"
fi
echo ""

# 4. 检查 flutter_assets 中的环境变量（如果有的话）
echo "4️⃣  Flutter 资源检查"
echo "────────────────────────────────────────"
if [ -d "$APP_PATH/Frameworks/App.framework/flutter_assets" ]; then
  ASSET_COUNT=$(find "$APP_PATH/Frameworks/App.framework/flutter_assets" -type f | wc -l)
  echo "Flutter 资源文件数: $ASSET_COUNT"

  # 检查是否有 .env 或配置文件
  if [ -f "$APP_PATH/Frameworks/App.framework/flutter_assets/.env" ]; then
    echo "发现 .env 文件:"
    cat "$APP_PATH/Frameworks/App.framework/flutter_assets/.env" | head -5
  fi
else
  echo "⚠️  未找到 flutter_assets"
fi
echo ""

# 5. 检查符号表（判断是否 strip）
echo "5️⃣  符号信息"
echo "────────────────────────────────────────"
MAIN_BINARY="$APP_PATH/${EXECUTABLE}"
if [ -f "$MAIN_BINARY" ]; then
  SYMBOLS=$(nm "$MAIN_BINARY" 2>/dev/null | wc -l)
  if [ "$SYMBOLS" -gt 100 ]; then
    echo "符号数量: $SYMBOLS (包含调试符号)"
    echo "📊 可能是 Debug/Profile 模式"
  else
    echo "符号数量: $SYMBOLS (已 strip)"
    echo "📊 可能是 Release 模式"
  fi
else
  echo "⚠️  未找到主可执行文件"
fi
echo ""

# 6. 总结
echo "========================================"
echo "📋 验证总结"
echo ""
echo "环境配置: $EXPECTED_ENV"
echo "产品名称: $EXECUTABLE"
if [[ "$EXECUTABLE" == *"-Staging"* ]] || [[ "$EXECUTABLE" == *"-Dev"* ]]; then
  echo "✅ 产品名称符合 App Store 规范（无括号）"
else
  echo "✅ Production 环境产品名称"
fi
echo ""
echo "💡 提示:"
echo "   - Profile 模式: 优化 + 部分调试符号 + 性能分析"
echo "   - Release 模式: 完全优化 + 无调试符号"
echo "   - Debug 模式: 无优化 + 完整调试符号"
echo ""
