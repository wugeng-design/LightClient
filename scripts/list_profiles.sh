#!/bin/bash
# 列出所有 Provisioning Profiles 及其详情

PROFILE_DIR="/Users/ange/Library/Developer/Xcode/UserData/Provisioning Profiles"

echo "╔═══════════════════════════════════════════════════════════════════╗"
echo "║  Provisioning Profiles 列表                                       ║"
echo "╚═══════════════════════════════════════════════════════════════════╝"
echo ""

for f in "$PROFILE_DIR"/*.mobileprovision "$PROFILE_DIR"/*.provisionprofile; do
    if [[ -f "$f" ]]; then
        filename=$(basename "$f")

        # 解析 Profile 信息
        info=$(security cms -D -i "$f" 2>/dev/null)

        name=$(echo "$info" | grep -A1 "<key>Name</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
        exp_date=$(echo "$info" | grep -A1 "<key>ExpirationDate</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)
        app_id=$(echo "$info" | grep -A1 "<key>application-identifier</key>" | tail -1 | sed 's/<[^>]*>//g' | xargs)

        # 判断平台
        if [[ "$filename" == *".provisionprofile" ]]; then
            platform="macOS"
        else
            platform="iOS"
        fi

        # 判断是否过期
        if [[ -n "$exp_date" ]]; then
            exp_timestamp=$(date -j -f "%Y-%m-%dT%H:%M:%SZ" "$exp_date" "+%s" 2>/dev/null || echo "0")
            now_timestamp=$(date "+%s")
            if [[ "$exp_timestamp" -lt "$now_timestamp" ]]; then
                status="❌ 已过期"
            else
                status="✅ 有效"
            fi
        else
            status="❓ 未知"
        fi

        echo "[$platform] $status"
        echo "  文件: $filename"
        echo "  名称: $name"
        echo "  App ID: $app_id"
        echo "  过期: $exp_date"
        echo ""
    fi
done
