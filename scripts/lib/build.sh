#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# Flutter 编译函数
# ═══════════════════════════════════════════════════════════════════════════════
#
# 依赖变量:
#   - PROJECT_DIR, BUILD_DIR, LOG_DIR, PID_DIR
#   - BUILD_MODE, SERVER_ENV, DIST_CHANNEL
#   - FORCE_DIST, FORCE_DEVID, AUTO_INCREMENT, AUTO_UPLOAD
#   - SYNC_BUILD_NUM
#
# 依赖函数:
#   - get_commit_hash, get_git_branch (lib/utils.sh)
#   - increment_build_number, get_build_number_from_file (lib/version.sh)
#   - prepare_export_options (lib/signing.sh)
#
# ═══════════════════════════════════════════════════════════════════════════════

# ─────────────────────────────────────────────────────────────────────────────
# 准备构建参数
# 用法: prepare_build_context <platform> <mode>
# 输出: 设置全局变量 BUILD_VERSION, BUILD_NUM, BUILD_COMMIT, BUILD_DART_DEFINES
# ─────────────────────────────────────────────────────────────────────────────
prepare_build_context() {
    local platform=$1
    local mode=$2
    local log_file=$3

    cd "$PROJECT_DIR"

    # 版本信息
    BUILD_VERSION=$(grep 'version:' pubspec.yaml | sed 's/version: //' | cut -d'+' -f1)
    BUILD_NUM=$(grep 'version:' pubspec.yaml | sed 's/version: //' | cut -d'+' -f2)
    BUILD_COMMIT=$(get_commit_hash)
    local git_branch=$(get_git_branch)

    # 统一构建号处理 (all 模式同步)
    if [[ -n "$SYNC_BUILD_NUM" ]]; then
        BUILD_NUM="$SYNC_BUILD_NUM"
    elif [[ "$AUTO_INCREMENT" == "true" ]]; then
        # 从 .buildnumber 读取并递增构建号（所有平台统一）
        BUILD_NUM=$(increment_build_number "$platform")
        if [[ $? -ne 0 || -z "$BUILD_NUM" ]]; then
            echo "[$(date +%H:%M:%S)] ❌ 构建号递增失败" >> "$log_file"
            return 1
        fi
    else
        # 尝试从 .buildnumber 读取当前构建号
        local current_build=$(get_build_number_from_file "$platform")
        if [[ -n "$current_build" ]]; then
            BUILD_NUM="$current_build"
        fi
    fi

    # Dart defines
    BUILD_DART_DEFINES="--dart-define=SERVER_ENV=$SERVER_ENV"
    BUILD_DART_DEFINES="$BUILD_DART_DEFINES --dart-define=DIST=$DIST_CHANNEL"
    BUILD_DART_DEFINES="$BUILD_DART_DEFINES --dart-define=GIT_COMMIT=$BUILD_COMMIT"
    if [[ "$mode" != "release" ]]; then
        BUILD_DART_DEFINES="$BUILD_DART_DEFINES --dart-define=GIT_BRANCH=$git_branch"
    fi

    return 0
}

# ─────────────────────────────────────────────────────────────────────────────
# 写入构建日志头部
# ─────────────────────────────────────────────────────────────────────────────
write_build_header() {
    local platform=$1
    local mode=$2
    local log_file=$3

    echo "════════════════════════════════════════════════════════" > "$log_file"
    echo "  $platform 构建开始 - $(date)" >> "$log_file"
    echo "  版本: $BUILD_VERSION+$BUILD_NUM ($BUILD_COMMIT)" >> "$log_file"
    echo "  分发: $DIST_CHANNEL | 环境: $SERVER_ENV" >> "$log_file"
    echo "  构建模式: $mode | 服务器环境: $SERVER_ENV" >> "$log_file"
    [[ "$AUTO_INCREMENT" == "true" ]] && echo "  自动递增: ✅ 已启用" >> "$log_file"
    echo "════════════════════════════════════════════════════════" >> "$log_file"
}

# ─────────────────────────────────────────────────────────────────────────────
# Android 编译
# 用法: flutter_build_android <mode> <log_file>
# 返回: 0=成功, 1=失败
# 输出: BUILD_OUTPUT_PATH (apk 路径)
# ─────────────────────────────────────────────────────────────────────────────
flutter_build_android() {
    local mode=$1
    local log_file=$2

    echo "[$(date +%H:%M:%S)] 构建 APK (ENV=$SERVER_ENV)..." >> "$log_file"

    if flutter build apk --$mode \
        $BUILD_DART_DEFINES \
        --build-name="$BUILD_VERSION" \
        --build-number="$BUILD_NUM" >> "$log_file" 2>&1; then

        BUILD_OUTPUT_PATH="$PROJECT_DIR/build/app/outputs/flutter-apk/app-$mode.apk"
        return 0
    else
        echo "[$(date +%H:%M:%S)] ❌ APK 构建失败" >> "$log_file"
        return 1
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# iOS 编译
# 用法: flutter_build_ios <mode> <log_file>
# 返回: 0=成功, 1=失败
# 输出: BUILD_OUTPUT_PATH, BUILD_OUTPUT_TYPE (ipa/app)
# ─────────────────────────────────────────────────────────────────────────────
flutter_build_ios() {
    local mode=$1
    local log_file=$2

    # Pod install
    echo "[$(date +%H:%M:%S)] 安装 CocoaPods..." >> "$log_file"
    cd "$PROJECT_DIR/ios" && pod install >> "$log_file" 2>&1 || true
    cd "$PROJECT_DIR"

    echo "[$(date +%H:%M:%S)] 构建 iOS ($mode)..." >> "$log_file"

    # 决定是否构建 IPA
    local build_ipa=false
    if [[ -n "$FORCE_DIST" ]]; then
        # flutter build ipa 只支持 release/profile，不支持 debug
        if [[ "$mode" == "debug" ]]; then
            echo "[$(date +%H:%M:%S)] ❌ 错误: debug 模式不支持分发 ($FORCE_DIST)" >> "$log_file"
            echo "[$(date +%H:%M:%S)]    请使用 --release 或移除 --adhoc/--appstore 参数" >> "$log_file"
            return 1
        fi
        build_ipa=true
        echo "[$(date +%H:%M:%S)] 分发模式: $FORCE_DIST (Flutter: $mode)" >> "$log_file"
    elif [[ "$mode" != "debug" ]]; then
        build_ipa=true
    fi

    if [[ "$build_ipa" == "true" ]]; then
        # 准备 ExportOptions.plist
        local dist_type="${FORCE_DIST:-adhoc}"
        prepare_export_options "$dist_type" >> "$log_file"

        # 构建 IPA
        if flutter build ipa --$mode \
            $BUILD_DART_DEFINES \
            --build-name="$BUILD_VERSION" \
            --build-number="$BUILD_NUM" >> "$log_file" 2>&1; then

            BUILD_OUTPUT_PATH=$(find "$PROJECT_DIR/build/ios/ipa" -name "*.ipa" 2>/dev/null | head -1)
            BUILD_OUTPUT_TYPE="ipa"
            return 0
        else
            echo "[$(date +%H:%M:%S)] ⚠️ IPA 失败，尝试无签名 .app..." >> "$log_file"
        fi
    fi

    # 构建 .app (无签名)
    if flutter build ios --$mode --no-codesign \
        $BUILD_DART_DEFINES >> "$log_file" 2>&1; then

        BUILD_OUTPUT_PATH="$PROJECT_DIR/build/ios/iphoneos/Runner.app"
        BUILD_OUTPUT_TYPE="app"
        return 0
    fi

    return 1
}

# ─────────────────────────────────────────────────────────────────────────────
# macOS 编译
# 用法: flutter_build_macos <mode> <log_file>
# 返回: 0=成功, 1=失败
# 输出: BUILD_OUTPUT_PATH (.app 路径)
# ─────────────────────────────────────────────────────────────────────────────
flutter_build_macos() {
    local mode=$1
    local log_file=$2

    echo "[$(date +%H:%M:%S)] 构建 macOS..." >> "$log_file"

    # Pod install
    cd "$PROJECT_DIR/macos" && pod install >> "$log_file" 2>&1 || true
    cd "$PROJECT_DIR"

    if flutter build macos --$mode \
        $BUILD_DART_DEFINES \
        --build-name="$BUILD_VERSION" \
        --build-number="$BUILD_NUM" >> "$log_file" 2>&1; then

        BUILD_OUTPUT_PATH=$(find "$PROJECT_DIR/build/macos" -name "*.app" -type d 2>/dev/null | head -1)
        return 0
    else
        echo "[$(date +%H:%M:%S)] ❌ macOS 构建失败" >> "$log_file"
        return 1
    fi
}
