#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# 签名相关函数
# ═══════════════════════════════════════════════════════════════════════════════
#
# 依赖变量:
#   - PROJECT_DIR: 项目根目录
#   - ASC_CONFIG_DIR: App Store Connect 配置目录
#   - 颜色变量 (RED, GREEN, YELLOW, BLUE, CYAN, NC)
#
# ═══════════════════════════════════════════════════════════════════════════════

# ─────────────────────────────────────────────────────────────────────────────
# ExportOptions 管理
# ─────────────────────────────────────────────────────────────────────────────

# 准备 ExportOptions.plist (根据分发方式自动选择模板)
# 用法: prepare_export_options <adhoc|appstore>
prepare_export_options() {
    local dist_type=$1
    local export_options="$PROJECT_DIR/ios/ExportOptions.plist"
    local template=""

    case "$dist_type" in
        "adhoc")
            template="$PROJECT_DIR/ios/ExportOptions-adhoc.plist"
            ;;
        "appstore")
            template="$PROJECT_DIR/ios/ExportOptions-appstore.plist"
            ;;
        *)
            # 默认使用 adhoc
            template="$PROJECT_DIR/ios/ExportOptions-adhoc.plist"
            ;;
    esac

    if [[ -f "$template" ]]; then
        cp "$template" "$export_options"
        echo "[ExportOptions] 使用模板: $(basename "$template")"
    else
        echo "[ExportOptions] ⚠️ 模板不存在: $template"
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# App Store Connect API
# ─────────────────────────────────────────────────────────────────────────────

# 检查 App Store Connect API 配置
check_asc_config() {
    local api_key=""
    local api_issuer=""
    local api_key_path=""

    # 优先使用环境变量
    if [[ -n "${ASC_API_KEY:-}" && -n "${ASC_API_ISSUER:-}" && -n "${ASC_API_KEY_PATH:-}" ]]; then
        return 0
    fi

    # 检查配置目录
    if [[ -d "$ASC_CONFIG_DIR" ]]; then
        [[ -f "$ASC_CONFIG_DIR/key_id.txt" ]] && api_key=$(cat "$ASC_CONFIG_DIR/key_id.txt" 2>/dev/null | xargs)
        [[ -f "$ASC_CONFIG_DIR/issuer_id.txt" ]] && api_issuer=$(cat "$ASC_CONFIG_DIR/issuer_id.txt" 2>/dev/null | xargs)
        api_key_path=$(find "$ASC_CONFIG_DIR" -name "AuthKey_*.p8" 2>/dev/null | head -1)

        if [[ -n "$api_key" && -n "$api_issuer" && -n "$api_key_path" ]]; then
            return 0
        fi
    fi

    return 1
}

# 获取 ASC API 配置
get_asc_config() {
    local var_name=$1

    case "$var_name" in
        "key")
            if [[ -n "${ASC_API_KEY:-}" ]]; then
                echo "$ASC_API_KEY"
            elif [[ -f "$ASC_CONFIG_DIR/key_id.txt" ]]; then
                cat "$ASC_CONFIG_DIR/key_id.txt" | xargs
            fi
            ;;
        "issuer")
            if [[ -n "${ASC_API_ISSUER:-}" ]]; then
                echo "$ASC_API_ISSUER"
            elif [[ -f "$ASC_CONFIG_DIR/issuer_id.txt" ]]; then
                cat "$ASC_CONFIG_DIR/issuer_id.txt" | xargs
            fi
            ;;
        "key_path")
            if [[ -n "${ASC_API_KEY_PATH:-}" ]]; then
                echo "$ASC_API_KEY_PATH"
            else
                find "$ASC_CONFIG_DIR" -name "AuthKey_*.p8" 2>/dev/null | head -1
            fi
            ;;
    esac
}

# 上传 IPA 到 TestFlight
# 用法: upload_to_testflight <ipa_path> [log_file]
upload_to_testflight() {
    local ipa_path=$1
    local log_file=${2:-/dev/stdout}

    if [[ ! -f "$ipa_path" ]]; then
        echo "[$(date +%H:%M:%S)] ❌ IPA 文件不存在: $ipa_path" >> "$log_file"
        return 1
    fi

    if ! check_asc_config; then
        echo "[$(date +%H:%M:%S)] ❌ 未配置 App Store Connect API" >> "$log_file"
        echo "[$(date +%H:%M:%S)]    配置方法: ./scripts/ci/quick_build.sh setup-asc" >> "$log_file"
        return 1
    fi

    local api_key=$(get_asc_config "key")
    local api_issuer=$(get_asc_config "issuer")
    local api_key_path=$(get_asc_config "key_path")

    echo "[$(date +%H:%M:%S)] 📤 上传到 TestFlight..." >> "$log_file"
    echo "[$(date +%H:%M:%S)]    IPA: $(basename "$ipa_path")" >> "$log_file"
    echo "[$(date +%H:%M:%S)]    API Key: $api_key" >> "$log_file"

    # 使用 xcrun altool 上传
    if xcrun altool --upload-app \
        --type ios \
        --file "$ipa_path" \
        --apiKey "$api_key" \
        --apiIssuer "$api_issuer" >> "$log_file" 2>&1; then
        echo "[$(date +%H:%M:%S)] ✅ 上传成功！" >> "$log_file"
        echo "[$(date +%H:%M:%S)]    请到 App Store Connect 查看处理状态" >> "$log_file"
        return 0
    else
        echo "[$(date +%H:%M:%S)] ❌ 上传失败" >> "$log_file"
        return 1
    fi
}

# 设置 App Store Connect API
setup_asc_api() {
    echo ""
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  配置 App Store Connect API                                       ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    # 检查是否已配置
    if check_asc_config; then
        echo -e "${GREEN}✅ API 已配置${NC}"
        echo -e "   Key ID: $(get_asc_config 'key')"
        echo -e "   Issuer: $(get_asc_config 'issuer')"
        echo -e "   Key:    $(get_asc_config 'key_path')"
        echo ""
        read -r -p "是否重新配置？[y/N]: " reconfigure
        if [[ "$reconfigure" != "y" && "$reconfigure" != "Y" ]]; then
            return 0
        fi
    fi

    echo -e "${CYAN}步骤 1: 获取 API Key${NC}"
    echo "  1. 打开 https://appstoreconnect.apple.com/access/integrations/api"
    echo "  2. 点击 '+' 创建新 Key (需要 Admin 权限)"
    echo "  3. 下载 .p8 文件 (只能下载一次!)"
    echo "  4. 记录 Key ID 和 Issuer ID"
    echo ""

    # 创建配置目录
    mkdir -p "$ASC_CONFIG_DIR"
    chmod 700 "$ASC_CONFIG_DIR"

    echo -e "${CYAN}步骤 2: 输入配置${NC}"
    read -r -p "  API Key ID: " input_key_id
    read -r -p "  Issuer ID: " input_issuer_id
    read -r -p "  .p8 文件路径: " input_p8_path

    # 验证 .p8 文件
    if [[ ! -f "$input_p8_path" ]]; then
        echo -e "${RED}❌ .p8 文件不存在: $input_p8_path${NC}"
        return 1
    fi

    # 保存配置
    echo "$input_key_id" > "$ASC_CONFIG_DIR/key_id.txt"
    echo "$input_issuer_id" > "$ASC_CONFIG_DIR/issuer_id.txt"
    cp "$input_p8_path" "$ASC_CONFIG_DIR/"
    chmod 600 "$ASC_CONFIG_DIR"/*

    echo ""
    echo -e "${GREEN}✅ 配置已保存到 $ASC_CONFIG_DIR${NC}"
    echo ""

    # 验证配置
    echo -e "${CYAN}验证配置...${NC}"
    if check_asc_config; then
        echo -e "${GREEN}✅ 配置有效${NC}"
    else
        echo -e "${RED}❌ 配置无效，请检查${NC}"
        return 1
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# 证书管理
# ─────────────────────────────────────────────────────────────────────────────

# 获取最新的 Developer ID Application 证书
# 当有多个同类型证书时，自动选择过期时间最晚的
# 输出: SHA-1 (40字符) 或空字符串
get_latest_devid_cert() {
    local cert_type="${1:-Developer ID Application}"
    local tmpdir=$(mktemp -d)
    local best_sha=""
    local best_expiry=0

    # 导出指定类型的证书
    security find-certificate -a -c "$cert_type" -p > "$tmpdir/certs.pem" 2>/dev/null

    # 解析每个证书的 SHA-1 和过期时间
    local current_cert=""
    while IFS= read -r line; do
        if [[ "$line" == "-----BEGIN CERTIFICATE-----" ]]; then
            current_cert="$line"$'\n'
        elif [[ -n "$current_cert" ]]; then
            current_cert+="$line"$'\n'
            if [[ "$line" == "-----END CERTIFICATE-----" ]]; then
                # 获取证书信息
                local sha=$(echo "$current_cert" | openssl x509 -noout -fingerprint -sha1 2>/dev/null | cut -d= -f2 | tr -d ':')
                local expiry_str=$(echo "$current_cert" | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)

                if [[ -n "$sha" && -n "$expiry_str" ]]; then
                    # 转换过期时间为时间戳
                    local expiry_ts=$(date -j -f "%b %d %H:%M:%S %Y %Z" "$expiry_str" "+%s" 2>/dev/null || echo "0")

                    # 选择过期时间最晚的
                    if [[ "$expiry_ts" -gt "$best_expiry" ]]; then
                        best_expiry="$expiry_ts"
                        best_sha="$sha"
                    fi
                fi
                current_cert=""
            fi
        fi
    done < "$tmpdir/certs.pem"

    rm -rf "$tmpdir"
    echo "$best_sha"
}

# ─────────────────────────────────────────────────────────────────────────────
# macOS 公证 (Notarization)
# ─────────────────────────────────────────────────────────────────────────────

# Keychain 中的公证凭据标识
NOTARY_KEYCHAIN_PROFILE="AriseEdx-Notary"

# 检查公证配置
# 返回: 0=已配置, 1=未配置
check_notarization_config() {
    # 尝试用 profile 获取历史记录验证凭据是否有效
    if xcrun notarytool history --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

# 配置公证凭据 (存储到 Keychain)
# 用法: setup_notarization
setup_notarization() {
    echo ""
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║  配置 macOS 公证凭据                                              ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "${CYAN}说明:${NC}"
    echo -e "  公证需要 Apple ID 和 App 专用密码"
    echo -e "  凭据将安全存储在 macOS Keychain 中"
    echo ""
    echo -e "${YELLOW}获取 App 专用密码:${NC}"
    echo -e "  1. 访问 https://appleid.apple.com/account/manage"
    echo -e "  2. 登录 → 安全 → App 专用密码 → 生成"
    echo ""

    # 检查是否已配置
    if check_notarization_config; then
        echo -e "${GREEN}✅ 已配置公证凭据${NC}"
        echo ""
        read -p "是否重新配置? (y/N): " confirm
        [[ "$confirm" != "y" && "$confirm" != "Y" ]] && return 0
    fi

    # 交互式输入凭据
    read -p "Apple ID (邮箱): " apple_id
    [[ -z "$apple_id" ]] && echo -e "${RED}❌ 未输入 Apple ID${NC}" && return 1

    read -p "Team ID (10位): " team_id
    [[ -z "$team_id" ]] && echo -e "${RED}❌ 未输入 Team ID${NC}" && return 1

    echo -n "App 专用密码: "
    read -s app_password
    echo ""
    [[ -z "$app_password" ]] && echo -e "${RED}❌ 未输入密码${NC}" && return 1

    # 存储到 Keychain
    echo ""
    echo -e "${CYAN}正在存储凭据到 Keychain...${NC}"

    if xcrun notarytool store-credentials "$NOTARY_KEYCHAIN_PROFILE" \
        --apple-id "$apple_id" \
        --team-id "$team_id" \
        --password "$app_password" 2>&1; then
        echo ""
        echo -e "${GREEN}✅ 公证凭据配置成功${NC}"
        echo -e "   Profile: $NOTARY_KEYCHAIN_PROFILE"
        return 0
    else
        echo -e "${RED}❌ 凭据存储失败${NC}"
        return 1
    fi
}

# 公证 macOS 应用 (异步提交，不等待)
# 用法: notarize_macos <dmg_path> <log_file>
# 返回: 0=已提交, 1=失败
# 输出: NOTARY_SUBMISSION_ID (提交 ID)
notarize_macos() {
    local dmg_path=$1
    local log_file=$2

    echo "[$(date +%H:%M:%S)] 提交公证..." >> "$log_file"

    # 检查配置
    if ! check_notarization_config; then
        echo "[$(date +%H:%M:%S)] ⚠️ 未配置公证凭据，跳过公证" >> "$log_file"
        echo "[$(date +%H:%M:%S)]    运行: ./scripts/ci/quick_build.sh setup-notary" >> "$log_file"
        return 1
    fi

    # 提交公证 (不等待)
    local notary_output
    notary_output=$(xcrun notarytool submit "$dmg_path" \
        --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" 2>&1)
    local notary_result=$?

    echo "$notary_output" >> "$log_file"

    # 提取 Submission ID
    NOTARY_SUBMISSION_ID=$(echo "$notary_output" | grep -o 'id: [a-f0-9-]*' | head -1 | cut -d' ' -f2)

    if [[ $notary_result -eq 0 && -n "$NOTARY_SUBMISSION_ID" ]]; then
        echo "[$(date +%H:%M:%S)] ✅ 已提交公证" >> "$log_file"
        echo "[$(date +%H:%M:%S)]    Submission ID: $NOTARY_SUBMISSION_ID" >> "$log_file"
        echo "[$(date +%H:%M:%S)]    查看状态: ./scripts/ci/quick_build.sh notary-status" >> "$log_file"
        echo "[$(date +%H:%M:%S)]    公证完成后运行: xcrun stapler staple \"$dmg_path\"" >> "$log_file"
        return 0
    else
        echo "[$(date +%H:%M:%S)] ❌ 公证提交失败" >> "$log_file"
        return 1
    fi
}

# 检查公证状态
# 用法: check_notarization_status <submission_id>
check_notarization_status() {
    local submission_id=$1

    if ! check_notarization_config; then
        echo -e "${RED}❌ 未配置公证凭据${NC}"
        return 1
    fi

    echo -e "${CYAN}查询公证状态: $submission_id${NC}"
    xcrun notarytool info "$submission_id" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE"
}
