#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# 检查和验证函数
# ═══════════════════════════════════════════════════════════════════════════════
#
# 依赖变量:
#   - PROJECT_DIR, BUILD_DIR
#   - BUILD_MODE, SERVER_ENV, DIST_CHANNEL
#   - FORCE_DIST, FORCE_DEVID, AUTO_INCREMENT, SYNC_BUILD_NUM
#   - 颜色变量 (RED, GREEN, YELLOW, BLUE, CYAN, NC)
#
# 依赖函数:
#   - get_build_number_from_file (lib/version.sh)
#
# ═══════════════════════════════════════════════════════════════════════════════

# ─────────────────────────────────────────────────────────────────────────────
# 构建前快速检查 (显示支持的设备)
# ─────────────────────────────────────────────────────────────────────────────
pre_build_check() {
    local platform=$1
    local mode=$2

    cd "$PROJECT_DIR"

    # Android 只显示版本号（不检查签名）
    if [[ "$platform" == "android" ]]; then
        local version=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f1)
        local build_num=""

        # 使用统一构建号或从文件读取
        if [[ -n "$SYNC_BUILD_NUM" ]]; then
            build_num="$SYNC_BUILD_NUM"
        elif [[ "$AUTO_INCREMENT" == "true" ]]; then
            local current=$(get_build_number_from_file "$platform")
            build_num=$((current + 1))
        else
            build_num=$(get_build_number_from_file "$platform")
            [[ -z "$build_num" ]] && build_num=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f2)
        fi

        echo ""
        echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "${BLUE}  构建前检查: $platform ($mode)${NC}"
        echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        if [[ -n "$SYNC_BUILD_NUM" ]]; then
            echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num} ${CYAN}(全平台统一)${NC}"
        else
            echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num}"
        fi
        echo ""
        return 0
    fi

    local profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    local bundle_id="ai.walkinlight.light"
    local devices=""
    local profile_type=""
    local profile_path=""

    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}  构建前检查: $platform ($mode)${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

    # 显示版本号和构建号
    local version=$(grep 'version:' "$PROJECT_DIR/pubspec.yaml" | sed 's/version: //' | cut -d'+' -f1)
    local build_num=""
    if [[ -n "$SYNC_BUILD_NUM" ]]; then
        build_num="$SYNC_BUILD_NUM"
        echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num} ${CYAN}(全平台统一)${NC}"
    elif [[ "$AUTO_INCREMENT" == "true" ]]; then
        local current=$(get_build_number_from_file "$platform")
        build_num=$((current + 1))
        echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num} ${CYAN}(构建号将从 ${current} 递增)${NC}"
    else
        build_num=$(get_build_number_from_file "$platform")
        echo -e "  ${YELLOW}版本号:${NC} ${version}+${build_num}"
    fi

    # 根据平台和模式确定需要的 Profile 类型
    if [[ "$platform" == "ios" ]]; then
        local ext="mobileprovision"

        if [[ "$mode" == "debug" ]]; then
            profile_type="Development"
            echo -e "  ${CYAN}签名:${NC} Development (仅开发设备)"
        elif [[ -n "$FORCE_DIST" ]]; then
            case "$FORCE_DIST" in
                "adhoc")
                    profile_type="Ad Hoc"
                    echo -e "  ${CYAN}签名:${NC} Ad Hoc (限注册设备)"
                    ;;
                "appstore")
                    profile_type="App Store"
                    echo -e "  ${CYAN}签名:${NC} App Store / TestFlight"
                    echo -e "  ${GREEN}✅ 不限设备数量${NC}"
                    ;;
            esac
        else
            local method="ad-hoc"
            if [[ -f "ios/ExportOptions.plist" ]]; then
                method=$(grep -A1 "<key>method</key>" ios/ExportOptions.plist | tail -1 | sed 's/<[^>]*>//g' | xargs)
            fi
            case "$method" in
                "app-store"|"app-store-connect")
                    profile_type="App Store"
                    echo -e "  ${CYAN}签名:${NC} App Store / TestFlight"
                    ;;
                "ad-hoc")
                    profile_type="Ad Hoc"
                    echo -e "  ${CYAN}签名:${NC} Ad Hoc (限注册设备)"
                    ;;
                *)
                    profile_type="Development"
                    echo -e "  ${CYAN}签名:${NC} Development"
                    ;;
            esac
        fi
    else
        # macOS
        local ext="provisionprofile"
        if [[ "$mode" == "debug" ]]; then
            profile_type="Development"
            echo -e "  ${CYAN}签名:${NC} Development (仅开发设备)"
        elif [[ "$FORCE_DEVID" == "true" || "$mode" == "release" ]]; then
            local devid=$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application")
            if [[ -n "$devid" ]]; then
                echo -e "  ${CYAN}签名:${NC} Developer ID"
                echo -e "  ${GREEN}✅ 任何人可安装${NC}"
                echo ""
                return 0
            elif [[ "$FORCE_DEVID" == "true" ]]; then
                echo -e "  ${RED}❌ 未找到 Developer ID 证书${NC}"
                echo ""
                return 1
            fi
        fi
        profile_type="Development"
        echo -e "  ${CYAN}签名:${NC} Development (仅开发设备)"
    fi

    # 查找匹配的 Profile 并提取设备
    if [[ -d "$profile_dir" ]]; then
        for profile in "$profile_dir"/*.$ext; do
            [[ ! -f "$profile" ]] && continue

            local info=$(security cms -D -i "$profile" 2>/dev/null)
            local app_id=$(echo "$info" | grep -A1 "<key>application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)

            if [[ "$app_id" == *"$bundle_id"* ]]; then
                local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
                local has_get_task_allow=$(echo "$info" | grep -A1 "get-task-allow" | grep -q "true" && echo "yes" || echo "no")

                local this_type=""
                if [[ "$has_get_task_allow" == "yes" ]]; then
                    this_type="Development"
                elif [[ "$has_devices" == "yes" ]]; then
                    this_type="Ad Hoc"
                else
                    this_type="App Store"
                fi

                if [[ "$this_type" == "$profile_type" ]]; then
                    profile_path="$profile"
                    if [[ "$has_devices" == "yes" ]]; then
                        devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)
                    fi
                    break
                fi
            fi
        done
    fi

    # 显示设备信息
    if [[ "$profile_type" == "App Store" ]]; then
        echo -e "  ${GREEN}✅ TestFlight/App Store 不限设备数量${NC}"
        echo ""
        return 0
    fi

    if [[ -z "$devices" ]]; then
        echo -e "  ${RED}❌ 未找到匹配的 $profile_type Profile${NC}"
        echo -e "  ${YELLOW}   构建可能失败，建议先运行: ./scripts/ci/quick_build.sh check${NC}"
        echo ""
        return 1
    fi

    local device_count=$(echo "$devices" | wc -w | xargs)
    echo -e "  ${GREEN}✅ 支持设备: ${device_count} 台${NC}"

    if [[ "$device_count" -le 10 ]]; then
        echo ""
        echo "$devices" | tr ' ' '\n' | grep -v '^$' | nl -w2 -s'. '  | sed 's/^/    /'
    else
        echo ""
        echo -e "  ${YELLOW}设备数量较多 ($device_count 台)，如何查看？${NC}"
        echo "    1) 显示全部"
        echo "    2) 导出到文件"
        echo "    3) 打开 Profile 所在目录"
        echo "    4) 跳过，继续构建"
        echo ""
        read -p "  选择 [1-4，默认4]: " view_choice

        case "$view_choice" in
            1)
                echo ""
                echo "$devices" | tr ' ' '\n' | grep -v '^$' | nl -w2 -s'. ' | sed 's/^/    /'
                ;;
            2)
                local export_file="$BUILD_DIR/devices_${platform}_${profile_type// /_}.txt"
                mkdir -p "$BUILD_DIR"
                {
                    echo "# $platform $profile_type 已注册设备 ($(date))"
                    echo "# Profile: $(basename "$profile_path")"
                    echo ""
                    echo "$devices" | tr ' ' '\n' | grep -v '^$' | nl -w2 -s'. '
                } > "$export_file"
                echo -e "  ${GREEN}✅ 已导出到: $export_file${NC}"
                ;;
            3)
                echo -e "  ${CYAN}Profile 位置:${NC}"
                echo -e "    $profile_path"
                echo ""
                echo -e "  ${YELLOW}在 Finder 中打开...${NC}"
                open -R "$profile_path" 2>/dev/null || echo "    $profile_dir"
                ;;
            *)
                ;;
        esac
    fi

    echo ""
    return 0
}

# ─────────────────────────────────────────────────────────────────────────────
# 签名环境检查 (构建前预检)
# ─────────────────────────────────────────────────────────────────────────────
check_signing() {
    echo ""
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  签名环境检查                                                     ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    cd "$PROJECT_DIR"

    # 获取所有签名证书
    local certs=$(security find-identity -v -p codesigning 2>/dev/null)
    local dev_cert=$(echo "$certs" | grep "Apple Development" | head -1)
    local dist_cert=$(echo "$certs" | grep "Apple Distribution" | head -1)
    local ios_dist=$(echo "$certs" | grep "iPhone Distribution" | head -1)
    local devid_cert=$(echo "$certs" | grep "Developer ID Application" | head -1)

    local profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    local bundle_id="ai.walkinlight.light"

    local found_dev=false found_adhoc=false found_appstore=false
    local dev_devices="" adhoc_devices=""

    # ═══════════════════════════════════════════════════════════════════════
    # 1. 证书总览
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${CYAN}[证书总览]${NC}"
    if [[ -n "$dev_cert" ]]; then
        echo -e "  ${GREEN}✅${NC} Apple Development      → iOS/macOS 开发调试"
    else
        echo -e "  ${RED}❌${NC} Apple Development"
    fi
    if [[ -n "$dist_cert" || -n "$ios_dist" ]]; then
        echo -e "  ${GREEN}✅${NC} Apple Distribution     → iOS App Store / Ad Hoc"
    else
        echo -e "  ${RED}❌${NC} Apple Distribution"
    fi
    if [[ -n "$devid_cert" ]]; then
        echo -e "  ${GREEN}✅${NC} Developer ID           → macOS 分发 (任何人可安装)"
    else
        echo -e "  ${YELLOW}⚠️${NC}  Developer ID           → macOS 分发需要"
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 2. Android
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${CYAN}[Android]${NC}"
    if [[ -f "android/key.properties" ]]; then
        local keystore_path=$(grep "storeFile=" android/key.properties 2>/dev/null | cut -d'=' -f2)
        if [[ -n "$keystore_path" && -f "android/$keystore_path" ]]; then
            echo -e "  ${GREEN}✅${NC} Keystore 已配置 → 可构建签名 APK"
        else
            echo -e "  ${YELLOW}⚠️${NC}  Keystore 文件未找到 → 仅未签名 APK"
        fi
    else
        echo -e "  ${YELLOW}⚠️${NC}  未配置 key.properties → 仅未签名 APK"
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 3. iOS (Profiles + 设备 + ExportOptions 合并)
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${CYAN}[iOS]${NC}"

    local dev_profile_info="" adhoc_profile_info="" appstore_profile_info=""
    local dev_profile_path="" adhoc_profile_path=""
    if [[ -d "$profile_dir" ]]; then
        for profile in "$profile_dir"/*.mobileprovision; do
            [[ ! -f "$profile" ]] && continue
            local info=$(security cms -D -i "$profile" 2>/dev/null)
            local profile_name=$(echo "$info" | grep -A1 "<key>Name</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            local app_id=$(echo "$info" | grep -A1 "<key>application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            local exp_date=$(echo "$info" | grep -A1 "<key>ExpirationDate</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)

            [[ "$app_id" != *"$bundle_id"* ]] && continue

            local exp_ts=$(date -j -f "%Y-%m-%dT%H:%M:%SZ" "$exp_date" "+%s" 2>/dev/null || echo "0")
            local now_ts=$(date "+%s")
            [[ "$exp_ts" -lt "$now_ts" ]] && continue

            local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
            local has_get_task_allow=$(echo "$info" | grep -A1 "get-task-allow" | grep -q "true" && echo "yes" || echo "no")
            local devices=""
            [[ "$has_devices" == "yes" ]] && devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)
            local device_count=$(echo "$devices" | wc -w | xargs)

            if [[ "$has_get_task_allow" == "yes" ]]; then
                dev_profile_info="$profile_name (${device_count} 台设备)"
                dev_profile_path="$profile"
                found_dev=true
                dev_devices="$devices"
            elif [[ "$has_devices" == "yes" ]]; then
                adhoc_profile_info="$profile_name (${device_count} 台设备)"
                adhoc_profile_path="$profile"
                found_adhoc=true
                adhoc_devices="$devices"
            else
                appstore_profile_info="$profile_name"
                found_appstore=true
            fi
        done
    fi

    [[ -n "$dev_profile_info" ]] && echo -e "  ${GREEN}✅${NC} Development: $dev_profile_info"
    [[ -n "$adhoc_profile_info" ]] && echo -e "  ${GREEN}✅${NC} Ad Hoc: $adhoc_profile_info"
    [[ -n "$appstore_profile_info" ]] && echo -e "  ${GREEN}✅${NC} App Store/TestFlight: $appstore_profile_info (不限设备)"

    [[ "$found_dev" == "false" && "$found_adhoc" == "false" && "$found_appstore" == "false" ]] && \
        echo -e "  ${RED}❌${NC} 未找到 $bundle_id 的有效 Profile"

    local all_ios_devices=""
    [[ -n "$dev_devices" ]] && all_ios_devices="$dev_devices"
    [[ -n "$adhoc_devices" ]] && all_ios_devices="$all_ios_devices $adhoc_devices"
    local unique_ios=$(echo "$all_ios_devices" | tr ' ' '\n' | sort -u | grep -v '^$')
    local ios_count=$(echo "$unique_ios" | grep -c . || echo 0)

    if [[ "$ios_count" -gt 0 ]]; then
        echo ""
        if [[ "$ios_count" -le 6 ]]; then
            echo -e "  ${YELLOW}已注册设备 ($ios_count 台):${NC}"
            echo "$unique_ios" | nl -w2 -s'. ' | sed 's/^/    /'
        else
            echo -e "  ${YELLOW}已注册设备: $ios_count 台${NC}"
            [[ -n "$adhoc_profile_path" ]] && echo -e "     查看详情: ${CYAN}$adhoc_profile_path${NC}"
            [[ -z "$adhoc_profile_path" && -n "$dev_profile_path" ]] && echo -e "     查看详情: ${CYAN}$dev_profile_path${NC}"
        fi
        echo ""
        echo -e "  ${YELLOW}💡 添加设备: developer.apple.com → Devices → 添加 UDID → 重新下载 Profile${NC}"
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 4. macOS
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${CYAN}[macOS]${NC}"

    if [[ -n "$devid_cert" ]]; then
        echo -e "  ${GREEN}✅${NC} Developer ID 签名可用 → ${GREEN}--release 可分发给任何人${NC}"
    else
        echo -e "  ${YELLOW}⚠️${NC}  无 Developer ID → 仅本机可运行"
    fi

    local macos_dev_devices="" macos_profile_path=""
    if [[ -d "$profile_dir" ]]; then
        for profile in "$profile_dir"/*.provisionprofile; do
            [[ ! -f "$profile" ]] && continue
            local info=$(security cms -D -i "$profile" 2>/dev/null)
            local app_id=$(echo "$info" | grep -A1 "<key>com.apple.application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            if [[ "$app_id" == *"$bundle_id"* ]]; then
                macos_profile_path="$profile"
                local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
                [[ "$has_devices" == "yes" ]] && macos_dev_devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)
                break
            fi
        done
    fi

    echo -e "  ${GREEN}✅${NC} --debug → 已注册开发机可运行 ${YELLOW}(需安装 Profile)${NC}"
    if [[ -n "$macos_profile_path" ]]; then
        echo -e "     ${CYAN}$macos_profile_path${NC}"
    fi

    if [[ -n "$macos_dev_devices" ]]; then
        local macos_count=$(echo "$macos_dev_devices" | wc -w | xargs)
        echo ""
        if [[ "$macos_count" -le 6 ]]; then
            echo -e "  ${YELLOW}已注册 Mac ($macos_count 台):${NC}"
            echo "$macos_dev_devices" | tr ' ' '\n' | grep -v '^$' | nl -w2 -s'. ' | sed 's/^/    /'
        else
            echo -e "  ${YELLOW}已注册 Mac: $macos_count 台${NC}"
            echo -e "     查看详情: ${CYAN}$macos_profile_path${NC}"
        fi
    fi
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 5. 可构建包类型
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  可构建包类型                                                     ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    [[ -f "android/key.properties" ]] && echo -e "  ${GREEN}✅${NC} Android APK (签名)" || echo -e "  ${YELLOW}⚠️${NC}  Android APK (未签名)"
    echo -e "  ${GREEN}✅${NC} iOS .app (Debug) - 模拟器"
    [[ -n "$dev_cert" && "$found_dev" == "true" ]] && echo -e "  ${GREEN}✅${NC} iOS .app (Development) - 开发设备" || echo -e "  ${RED}❌${NC} iOS .app (Development)"
    [[ ( -n "$dist_cert" || -n "$ios_dist" ) && "$found_adhoc" == "true" ]] && echo -e "  ${GREEN}✅${NC} iOS IPA (Ad Hoc) - 内测" || echo -e "  ${RED}❌${NC} iOS IPA (Ad Hoc)"
    [[ ( -n "$dist_cert" || -n "$ios_dist" ) && "$found_appstore" == "true" ]] && echo -e "  ${GREEN}✅${NC} iOS IPA (App Store)" || echo -e "  ${YELLOW}⚠️${NC}  iOS IPA (App Store)"
    echo -e "  ${GREEN}✅${NC} macOS .app (开发机运行)"
    [[ -n "$devid_cert" ]] && echo -e "  ${GREEN}✅${NC} macOS DMG (Developer ID) - 分发" || echo -e "  ${YELLOW}⚠️${NC}  macOS DMG (无签名)"
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 6. 兼容性矩阵
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  构建模式 vs 分发渠道                                             ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${CYAN}【iOS】${NC}         App Store  TestFlight  Ad Hoc  Development"
    echo -e "  ────────────────────────────────────────────────────────"
    echo -e "  --debug          ${RED}❌${NC}          ${RED}❌${NC}         ${RED}❌${NC}       ${GREEN}✅${NC}"
    [[ "$found_appstore" == "true" ]] && \
        echo -e "  --release        ${GREEN}✅${NC}          ${GREEN}✅${NC}         ${GREEN}✅${NC}       ${GREEN}✅${NC}" || \
        echo -e "  --release        ${YELLOW}⚠️${NC}          ${YELLOW}⚠️${NC}         ${GREEN}✅${NC}       ${GREEN}✅${NC}"
    echo ""
    echo -e "  ${CYAN}【macOS】${NC}        签名类型       公证    谁能安装"
    echo -e "  ────────────────────────────────────────────────────────"
    echo -e "  --debug          Development     无     仅已注册开发机 (需 Profile)"
    if [[ -n "$devid_cert" ]]; then
        echo -e "  --devid          Developer ID    无     ${YELLOW}macOS 13+ 可能被阻止${NC}"
        echo -e "  --notarize       Developer ID    ${GREEN}✅${NC}     ${GREEN}任何人可安装${NC}"
    else
        echo -e "  --devid          ${RED}无证书${NC}          -      ${RED}不可用${NC}"
        echo -e "  --notarize       ${RED}无证书${NC}          -      ${RED}不可用${NC}"
    fi
    echo ""
    echo -e "  ${YELLOW}💡 macOS 13+ 强制公证，仅签名的包可能无法运行${NC}"
    echo ""

    # ═══════════════════════════════════════════════════════════════════════
    # 7. 推荐命令
    # ═══════════════════════════════════════════════════════════════════════
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  推荐构建命令                                                     ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    [[ "$found_adhoc" == "true" ]] && \
        echo -e "  ${GREEN}Ad Hoc 内测:${NC}   ./scripts/ci/quick_build.sh ios --release → 限 $(echo $adhoc_devices | wc -w | xargs) 台设备"
    [[ "$found_appstore" == "true" ]] && \
        echo -e "  ${GREEN}TestFlight:${NC}    ./scripts/ci/quick_build.sh ios --release --prod --increment"
    [[ -n "$devid_cert" ]] && \
        echo -e "  ${GREEN}macOS 分发:${NC}    ./scripts/ci/quick_build.sh macos --release --notarize"
    echo ""
}

# ─────────────────────────────────────────────────────────────────────────────
# 设备检查 (快速检查设备能否安装)
# ─────────────────────────────────────────────────────────────────────────────
check_device() {
    local search_udid="$1"
    cd "$PROJECT_DIR"

    local profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    local bundle_id="ai.walkinlight.light"

    local ios_devices="" found_dev=false found_adhoc=false found_appstore=false
    if [[ -d "$profile_dir" ]]; then
        for profile in "$profile_dir"/*.mobileprovision; do
            [[ ! -f "$profile" ]] && continue
            local info=$(security cms -D -i "$profile" 2>/dev/null)
            local app_id=$(echo "$info" | grep -A1 "<key>application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
            [[ "$app_id" != *"$bundle_id"* ]] && continue

            local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
            local has_get_task_allow=$(echo "$info" | grep -A1 "get-task-allow" | grep -q "true" && echo "yes" || echo "no")
            local devices=""
            [[ "$has_devices" == "yes" ]] && devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)

            if [[ "$has_get_task_allow" == "yes" ]]; then
                found_dev=true
                ios_devices="$ios_devices $devices"
            elif [[ "$has_devices" == "yes" ]]; then
                found_adhoc=true
                ios_devices="$ios_devices $devices"
            else
                found_appstore=true
            fi
        done
    fi
    local unique_ios=$(echo "$ios_devices" | tr ' ' '\n' | sort -u | grep -v '^$')

    local macos_devices=""
    for profile in "$profile_dir"/*.provisionprofile; do
        [[ ! -f "$profile" ]] && continue
        local info=$(security cms -D -i "$profile" 2>/dev/null)
        local app_id=$(echo "$info" | grep -A1 "<key>com.apple.application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
        if [[ "$app_id" == *"$bundle_id"* ]]; then
            local has_devices=$(echo "$info" | grep -q "ProvisionedDevices" && echo "yes" || echo "no")
            [[ "$has_devices" == "yes" ]] && macos_devices=$(echo "$info" | awk '/<key>ProvisionedDevices<\/key>/,/<\/array>/' | grep -E "^\s*<string>" | sed 's/<[^>]*>//g' | xargs)
            break
        fi
    done

    local devid_cert=$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application" | head -1)

    echo ""
    echo -e "  设备: ${CYAN}$search_udid${NC}"
    echo ""

    if echo "$unique_ios" | grep -qi "$search_udid"; then
        echo -e "  ${GREEN}✅ iOS 可安装${NC}"
        [[ "$found_dev" == "true" ]] && echo -e "     • Development (Xcode 直接部署)"
        [[ "$found_adhoc" == "true" ]] && echo -e "     • Ad Hoc (IPA 内测分发)"
        [[ "$found_appstore" == "true" ]] && echo -e "     • TestFlight / App Store"
    else
        echo -e "  ${RED}❌ iOS 未注册${NC} → developer.apple.com 添加设备"
    fi

    if echo "$macos_devices" | grep -qi "$search_udid"; then
        echo -e "  ${GREEN}✅ macOS 可安装${NC}"
        echo -e "     • debug (需安装 Profile)"
        [[ -n "$devid_cert" ]] && echo -e "     • release Developer ID"
    else
        if [[ -n "$devid_cert" ]]; then
            echo -e "  ${GREEN}✅ macOS 可安装${NC} (Developer ID)"
            echo -e "     • release → 任何人可安装"
        else
            echo -e "  ${RED}❌ macOS 未注册${NC} 且无 Developer ID"
        fi
    fi
    echo ""
}

# ─────────────────────────────────────────────────────────────────────────────
# 快速验证 (只编译，不打包)
# ─────────────────────────────────────────────────────────────────────────────
quick_verify() {
    echo -e "${BLUE}🔍 快速验证所有平台...${NC}"
    echo ""

    cd "$PROJECT_DIR"

    echo -e "${CYAN}[1/4] flutter pub get${NC}"
    flutter pub get

    echo -e "${CYAN}[2/4] flutter analyze${NC}"
    flutter analyze --no-fatal-infos || true

    echo -e "${CYAN}[3/4] Android 编译检查${NC}"
    flutter build apk --debug --target-platform android-arm64 2>&1 | tail -5

    echo -e "${CYAN}[4/4] iOS 编译检查${NC}"
    flutter build ios --debug --no-codesign --simulator 2>&1 | tail -5

    echo ""
    echo -e "${GREEN}✅ 验证完成${NC}"
}
