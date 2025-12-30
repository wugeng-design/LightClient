#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# GitHub Actions Secrets 生成器
# ═══════════════════════════════════════════════════════════════════════════════
#
# 用法:
#   ./scripts/ci/generate_secrets.sh ios      # 生成 iOS secrets
#   ./scripts/ci/generate_secrets.sh android  # 生成 Android secrets
#   ./scripts/ci/generate_secrets.sh macos    # 生成 macOS secrets
#   ./scripts/ci/generate_secrets.sh all      # 生成所有 secrets
#
# ═══════════════════════════════════════════════════════════════════════════════

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

OUTPUT_DIR="./ci_secrets_output"

print_header() {
    echo ""
    echo -e "${BLUE}═══════════════════════════════════════════════════════════════════${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}═══════════════════════════════════════════════════════════════════${NC}"
    echo ""
}

print_step() {
    echo -e "${GREEN}▶ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

# ─────────────────────────────────────────────────────────────────────────────
# iOS Secrets
# ─────────────────────────────────────────────────────────────────────────────
generate_ios_secrets() {
    print_header "生成 iOS Secrets"

    mkdir -p "$OUTPUT_DIR"

    # 证书
    print_step "请输入 Distribution 证书路径 (.p12):"
    read -r P12_PATH

    if [[ ! -f "$P12_PATH" ]]; then
        print_error "文件不存在: $P12_PATH"
        exit 1
    fi

    print_step "正在生成 IOS_P12_CERTIFICATE_BASE64..."
    base64 -i "$P12_PATH" > "$OUTPUT_DIR/IOS_P12_CERTIFICATE_BASE64.txt"
    print_success "已保存到: $OUTPUT_DIR/IOS_P12_CERTIFICATE_BASE64.txt"

    # Profile
    print_step "请输入 Provisioning Profile 路径 (.mobileprovision):"
    read -r PROFILE_PATH

    if [[ ! -f "$PROFILE_PATH" ]]; then
        print_error "文件不存在: $PROFILE_PATH"
        exit 1
    fi

    print_step "正在生成 IOS_PROVISION_PROFILE_BASE64..."
    base64 -i "$PROFILE_PATH" > "$OUTPUT_DIR/IOS_PROVISION_PROFILE_BASE64.txt"
    print_success "已保存到: $OUTPUT_DIR/IOS_PROVISION_PROFILE_BASE64.txt"

    # 提取 Team ID
    print_step "正在从 Profile 提取 Team ID..."
    TEAM_ID=$(/usr/libexec/PlistBuddy -c "Print :TeamIdentifier:0" /dev/stdin <<< $(security cms -D -i "$PROFILE_PATH" 2>/dev/null) 2>/dev/null || echo "")

    if [[ -n "$TEAM_ID" ]]; then
        echo "$TEAM_ID" > "$OUTPUT_DIR/APPLE_TEAM_ID.txt"
        print_success "Team ID: $TEAM_ID"
        print_success "已保存到: $OUTPUT_DIR/APPLE_TEAM_ID.txt"
    else
        print_warning "无法自动提取 Team ID，请手动从 developer.apple.com 获取"
    fi

    echo ""
    print_warning "请手动记录证书密码并配置为 IOS_P12_PASSWORD"
}

# ─────────────────────────────────────────────────────────────────────────────
# Android Secrets
# ─────────────────────────────────────────────────────────────────────────────
generate_android_secrets() {
    print_header "生成 Android Secrets"

    mkdir -p "$OUTPUT_DIR"

    print_step "请输入 Keystore 文件路径 (.jks 或 .keystore):"
    read -r KEYSTORE_PATH

    if [[ ! -f "$KEYSTORE_PATH" ]]; then
        print_error "文件不存在: $KEYSTORE_PATH"
        exit 1
    fi

    print_step "正在生成 ANDROID_KEYSTORE_BASE64..."
    base64 -i "$KEYSTORE_PATH" > "$OUTPUT_DIR/ANDROID_KEYSTORE_BASE64.txt"
    print_success "已保存到: $OUTPUT_DIR/ANDROID_KEYSTORE_BASE64.txt"

    echo ""
    print_warning "请手动配置以下 Secrets:"
    echo "  - ANDROID_KEYSTORE_PASSWORD: keystore 密码"
    echo "  - ANDROID_KEY_ALIAS: key 别名"
    echo "  - ANDROID_KEY_PASSWORD: key 密码"
}

# ─────────────────────────────────────────────────────────────────────────────
# macOS Secrets
# ─────────────────────────────────────────────────────────────────────────────
generate_macos_secrets() {
    print_header "生成 macOS Secrets"

    mkdir -p "$OUTPUT_DIR"

    print_step "请输入 Developer ID Application 证书路径 (.p12):"
    read -r P12_PATH

    if [[ ! -f "$P12_PATH" ]]; then
        print_error "文件不存在: $P12_PATH"
        exit 1
    fi

    print_step "正在生成 MACOS_CERTIFICATE_BASE64..."
    base64 -i "$P12_PATH" > "$OUTPUT_DIR/MACOS_CERTIFICATE_BASE64.txt"
    print_success "已保存到: $OUTPUT_DIR/MACOS_CERTIFICATE_BASE64.txt"

    echo ""
    print_warning "请手动记录证书密码并配置为 MACOS_CERTIFICATE_PASSWORD"
}

# ─────────────────────────────────────────────────────────────────────────────
# 显示使用帮助
# ─────────────────────────────────────────────────────────────────────────────
show_help() {
    echo "GitHub Actions Secrets 生成器"
    echo ""
    echo "用法:"
    echo "  $0 ios      生成 iOS secrets"
    echo "  $0 android  生成 Android secrets"
    echo "  $0 macos    生成 macOS secrets"
    echo "  $0 all      生成所有平台 secrets"
    echo "  $0 help     显示帮助"
    echo ""
    echo "输出目录: $OUTPUT_DIR"
}

# ─────────────────────────────────────────────────────────────────────────────
# 显示最终摘要
# ─────────────────────────────────────────────────────────────────────────────
show_summary() {
    print_header "配置摘要"

    echo "生成的文件位于: $OUTPUT_DIR/"
    echo ""

    if [[ -d "$OUTPUT_DIR" ]]; then
        ls -la "$OUTPUT_DIR"
    fi

    echo ""
    echo -e "${YELLOW}下一步操作:${NC}"
    echo "1. 进入 GitHub 仓库 → Settings → Secrets and variables → Actions"
    echo "2. 点击 'New repository secret'"
    echo "3. 将每个 .txt 文件的内容复制到对应的 Secret"
    echo ""
    print_warning "完成后请删除 $OUTPUT_DIR 目录，不要提交到 Git!"
}

# ─────────────────────────────────────────────────────────────────────────────
# 主逻辑
# ─────────────────────────────────────────────────────────────────────────────
case "${1:-help}" in
    ios)
        generate_ios_secrets
        show_summary
        ;;
    android)
        generate_android_secrets
        show_summary
        ;;
    macos)
        generate_macos_secrets
        show_summary
        ;;
    all)
        generate_ios_secrets
        generate_android_secrets
        generate_macos_secrets
        show_summary
        ;;
    help|*)
        show_help
        ;;
esac
