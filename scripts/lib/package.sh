#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# 打包函数 (签名、重命名、创建分发包)
# ═══════════════════════════════════════════════════════════════════════════════
#
# 依赖变量:
#   - PROJECT_DIR, BUILD_DIR
#   - BUILD_MODE, SERVER_ENV, DIST_CHANNEL
#   - FORCE_DIST, FORCE_DEVID, AUTO_UPLOAD, AUTO_NOTARIZE
#   - BUILD_VERSION, BUILD_NUM (由 prepare_build_context 设置)
#
# 依赖函数:
#   - generate_package_name (lib/utils.sh)
#   - get_latest_devid_cert, upload_to_testflight, notarize_macos (lib/signing.sh)
#
# ═══════════════════════════════════════════════════════════════════════════════

# ─────────────────────────────────────────────────────────────────────────────
# Android 打包 (复制并重命名 APK)
# 用法: package_android <apk_src> <mode> <log_file>
# 输出: PACKAGE_OUTPUT_PATH
# ─────────────────────────────────────────────────────────────────────────────
package_android() {
    local apk_src=$1
    local mode=$2
    local log_file=$3

    # 检测签名类型
    local android_sign="unsigned"
    if [[ -f "$PROJECT_DIR/android/key.properties" ]]; then
        android_sign="signed"
    fi

    local pkg_name=$(generate_package_name "android" "$mode" "$SERVER_ENV" "$android_sign")
    PACKAGE_OUTPUT_PATH="$BUILD_DIR/${pkg_name}.apk"

    cp "$apk_src" "$PACKAGE_OUTPUT_PATH" 2>> "$log_file"
    echo "[$(date +%H:%M:%S)] ✅ APK: $PACKAGE_OUTPUT_PATH" >> "$log_file"

    return 0
}

# ─────────────────────────────────────────────────────────────────────────────
# iOS 打包 (复制 IPA 或压缩 .app)
# 用法: package_ios <output_path> <output_type> <mode> <log_file>
# 输出: PACKAGE_OUTPUT_PATH
# ─────────────────────────────────────────────────────────────────────────────
package_ios() {
    local output_path=$1
    local output_type=$2
    local mode=$3
    local log_file=$4

    if [[ "$output_type" == "ipa" ]]; then
        # IPA: 检测签名类型
        local ios_sign="adhoc"
        if [[ -f "$PROJECT_DIR/ios/ExportOptions.plist" ]]; then
            local method
            method=$(grep -A1 "<key>method</key>" "$PROJECT_DIR/ios/ExportOptions.plist" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            case "$method" in
                "app-store"|"app-store-connect") ios_sign="appstore" ;;
                "ad-hoc") ios_sign="adhoc" ;;
                "enterprise") ios_sign="enterprise" ;;
                "development") ios_sign="dev" ;;
                "release-testing") ios_sign="testflight" ;;
                *) ios_sign="signed" ;;
            esac
        fi

        local pkg_name=$(generate_package_name "ios" "$mode" "$SERVER_ENV" "$ios_sign")
        PACKAGE_OUTPUT_PATH="$BUILD_DIR/${pkg_name}.ipa"
        cp "$output_path" "$PACKAGE_OUTPUT_PATH" 2>> "$log_file" || true
        echo "[$(date +%H:%M:%S)] ✅ IPA: $PACKAGE_OUTPUT_PATH" >> "$log_file"

        # 自动上传或提示
        local dist_type="${FORCE_DIST:-adhoc}"
        if [[ "$AUTO_UPLOAD" == "true" && "$dist_type" == "appstore" ]]; then
            upload_to_testflight "$PACKAGE_OUTPUT_PATH" "$log_file"
        elif [[ "$dist_type" == "appstore" ]]; then
            _log_testflight_reminder "$PACKAGE_OUTPUT_PATH" "$log_file"
        fi
    else
        # .app: 压缩
        local pkg_name=$(generate_package_name "ios" "$mode" "$SERVER_ENV" "unsigned")
        PACKAGE_OUTPUT_PATH="$BUILD_DIR/${pkg_name}.app.zip"
        (cd "$(dirname "$output_path")" && zip -r "$PACKAGE_OUTPUT_PATH" "$(basename "$output_path")") >> "$log_file" 2>&1 || true
        echo "[$(date +%H:%M:%S)] ✅ iOS .app: $PACKAGE_OUTPUT_PATH" >> "$log_file"
    fi

    return 0
}

# 内部函数: TestFlight 上传提醒
_log_testflight_reminder() {
    local ipa_path=$1
    local log_file=$2

    echo "" >> "$log_file"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
    echo "📤 下一步: 使用 Transporter 上传到 TestFlight" >> "$log_file"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
    echo "   1. 打开 Transporter (从 App Store 下载)" >> "$log_file"
    echo "   2. 拖入 IPA: $ipa_path" >> "$log_file"
    echo "   3. 点击「交付」上传" >> "$log_file"
    echo "   4. 等待 App Store Connect 处理 (约 10-30 分钟)" >> "$log_file"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
}

# ─────────────────────────────────────────────────────────────────────────────
# macOS 打包 (签名 + 创建 DMG)
# 用法: package_macos <app_path> <mode> <log_file>
# 输出: PACKAGE_OUTPUT_PATH, PACKAGE_SIGN_TYPE
# ─────────────────────────────────────────────────────────────────────────────
package_macos() {
    local app_path=$1
    local mode=$2
    local log_file=$3

    PACKAGE_SIGN_TYPE="unsigned"

    # --xcode 模式: 只编译，跳过签名和 DMG，后续用 Xcode 处理
    if [[ "$XCODE_HANDOFF" == "true" ]]; then
        echo "[$(date +%H:%M:%S)] ✅ 编译完成，跳过签名打包 (--xcode 模式)" >> "$log_file"
        echo "" >> "$log_file"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
        echo "📦 下一步: 使用 Xcode 签名并公证" >> "$log_file"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
        echo "   1. open macos/Runner.xcworkspace" >> "$log_file"
        echo "   2. Product → Archive" >> "$log_file"
        echo "   3. Distribute App → Developer ID → Upload" >> "$log_file"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" >> "$log_file"
        PACKAGE_OUTPUT_PATH="$app_path"
        return 0
    fi

    # 只有 FORCE_DEVID=true 时才签名
    if [[ "$FORCE_DEVID" == "true" ]]; then
        echo "[$(date +%H:%M:%S)] 检查签名证书..." >> "$log_file"

        # 查找 Developer ID 证书
        local cert_count
        cert_count=$(security find-identity -v -p codesigning 2>/dev/null | grep -c "Developer ID Application" 2>/dev/null || true)
        cert_count=${cert_count:-0}
        cert_count=$(echo "$cert_count" | tr -d '[:space:]')
        local cert_sha=""

        if [[ "$cert_count" -gt 1 ]]; then
            echo "[$(date +%H:%M:%S)] 发现 $cert_count 个证书，自动选择最新的..." >> "$log_file"
            cert_sha=$(get_latest_devid_cert "Developer ID Application")
        elif [[ "$cert_count" -eq 1 ]]; then
            cert_sha=$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application" | awk '{print $2}')
        fi

        if [[ -n "$cert_sha" ]]; then
            echo "[$(date +%H:%M:%S)] 使用证书 SHA-1: $cert_sha" >> "$log_file"

            # 选择 entitlements
            local entitlements="$PROJECT_DIR/macos/Runner/Release.entitlements"
            if [[ "$mode" == "debug" ]]; then
                entitlements="$PROJECT_DIR/macos/Runner/DebugProfile.entitlements"
            fi

            if codesign --deep --force --verify --verbose \
                --sign "$cert_sha" \
                --entitlements "$entitlements" \
                --options runtime \
                "$app_path" >> "$log_file" 2>&1; then
                echo "[$(date +%H:%M:%S)] ✅ 签名成功" >> "$log_file"
                PACKAGE_SIGN_TYPE="devid"
            else
                echo "[$(date +%H:%M:%S)] ⚠️ 签名失败，继续无签名打包" >> "$log_file"
            fi
        else
            echo "[$(date +%H:%M:%S)] ⚠️ 未找到 Developer ID 证书，跳过签名" >> "$log_file"
        fi
    else
        echo "[$(date +%H:%M:%S)] 本地调试模式，跳过签名" >> "$log_file"
    fi

    # 创建 DMG
    echo "[$(date +%H:%M:%S)] 创建 DMG..." >> "$log_file"
    local pkg_name=$(generate_package_name "macos" "$mode" "$SERVER_ENV" "$PACKAGE_SIGN_TYPE")
    PACKAGE_OUTPUT_PATH="$BUILD_DIR/${pkg_name}.dmg"

    hdiutil create -volname "AriseEdx" \
        -srcfolder "$app_path" \
        -ov -format UDZO \
        "$PACKAGE_OUTPUT_PATH" >> "$log_file" 2>&1 || true

    echo "[$(date +%H:%M:%S)] ✅ DMG: $PACKAGE_OUTPUT_PATH" >> "$log_file"

    # 自动提交公证 (仅 Developer ID 签名的包)
    if [[ "$AUTO_NOTARIZE" == "true" && "$PACKAGE_SIGN_TYPE" == "devid" ]]; then
        notarize_macos "$PACKAGE_OUTPUT_PATH" "$log_file"
        # 公证是异步的，完成后需手动装订: xcrun stapler staple <dmg>
    elif [[ "$PACKAGE_SIGN_TYPE" == "devid" ]]; then
        echo "[$(date +%H:%M:%S)] 💡 提示: 使用 --notarize 可提交公证" >> "$log_file"
    fi

    return 0
}

# ─────────────────────────────────────────────────────────────────────────────
# 写入构建日志尾部
# ─────────────────────────────────────────────────────────────────────────────
write_build_footer() {
    local start_time=$1
    local log_file=$2

    local end_time=$(date +%s)
    local duration=$((end_time - start_time))

    echo "" >> "$log_file"
    echo "════════════════════════════════════════════════════════" >> "$log_file"
    echo "  构建完成 - 耗时: ${duration}s" >> "$log_file"
    echo "════════════════════════════════════════════════════════" >> "$log_file"

    echo "$duration"
}

# ─────────────────────────────────────────────────────────────────────────────
# 发送构建完成通知
# ─────────────────────────────────────────────────────────────────────────────
send_build_notification() {
    local platform=$1
    local success=$2
    local duration=$3
    local mode=$4

    if [[ "$success" == "true" ]]; then
        if [[ "$platform" == "macos" && "$XCODE_HANDOFF" == "true" ]]; then
            notify "✅ macOS 编译完成" "请用 Xcode Archive 签名公证" "Glass"
        elif [[ "$platform" == "ios" && "$FORCE_DIST" == "appstore" && "$AUTO_UPLOAD" != "true" ]]; then
            notify "✅ iOS 构建成功" "请用 Transporter 上传 TestFlight" "Glass"
        else
            notify "✅ $platform 构建成功" "耗时 ${duration}s | $mode 模式" "Glass"
        fi
    else
        notify "❌ $platform 构建失败" "查看日志: logs $platform" "Basso"
    fi
}
