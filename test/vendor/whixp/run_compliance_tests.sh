#!/bin/bash

################################################################################
# whixp协议合规性测试运行器
#
# 功能：运行所有whixp协议验证器，检查XML输出是否符合XMPP规范
#
# 使用方法：
#   ./run_compliance_tests.sh                    # 运行所有验证器
#   ./run_compliance_tests.sh --connection       # 只运行连接验证器
#   ./run_compliance_tests.sh --messaging        # 只运行消息验证器
#   ./run_compliance_tests.sh --presence         # 只运行Presence验证器
#   ./run_compliance_tests.sh --roster           # 只运行Roster验证器
#   ./run_compliance_tests.sh --discovery        # 只运行Discovery验证器
#   ./run_compliance_tests.sh --report-only      # 只生成报告，不运行测试
#
################################################################################

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# 测试结果目录
RESULTS_DIR="test_results/compliance"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
REPORT_FILE="$RESULTS_DIR/compliance_report_$TIMESTAMP.md"

# 创建结果目录
mkdir -p "$RESULTS_DIR"

# 验证器列表
VALIDATOR_NAMES=(connection messaging presence roster discovery)
VALIDATOR_FILES=(
    "protocol/validate_connection.dart"
    "protocol/validate_messaging.dart"
    "protocol/validate_presence.dart"
    "protocol/validate_roster.dart"
    "protocol/validate_discovery.dart"
)
VALIDATOR_SPECS=(
    "RFC 6120 (XMPP Core)"
    "RFC 6121 Section 5 (Exchanging Messages)"
    "RFC 6121 Section 4 (Exchanging Presence)"
    "RFC 6121 Section 2 (Managing the Roster)"
    "XEP-0030 (Service Discovery)"
)

# 全局统计
TOTAL_VALIDATORS=0
PASSED_VALIDATORS=0
FAILED_VALIDATORS=0

# 获取验证器索引
get_validator_index() {
    local name=$1
    local i=0
    for vname in "${VALIDATOR_NAMES[@]}"; do
        if [ "$vname" = "$name" ]; then
            echo $i
            return 0
        fi
        i=$((i + 1))
    done
    echo -1
}

# 首字母大写
capitalize() {
    local str=$1
    echo "$(echo ${str:0:1} | tr '[:lower:]' '[:upper:]')${str:1}"
}

# 显示帮助信息
show_help() {
    echo "whixp协议合规性测试运行器"
    echo ""
    echo "使用方法:"
    echo "  $0 [选项]"
    echo ""
    echo "选项:"
    echo "  --connection       只运行连接协议验证器"
    echo "  --messaging        只运行消息协议验证器"
    echo "  --presence         只运行Presence协议验证器"
    echo "  --roster           只运行Roster协议验证器"
    echo "  --discovery        只运行Discovery协议验证器"
    echo "  --report-only      只生成报告，不运行测试"
    echo "  --help             显示此帮助信息"
    echo ""
    echo "示例:"
    echo "  $0                              # 运行所有验证器"
    echo "  $0 --connection --messaging     # 只运行连接和消息验证器"
    exit 0
}

# 打印分隔线
print_separator() {
    echo "═══════════════════════════════════════════════════════════════════"
}

# 打印节标题
print_section() {
    echo ""
    print_separator
    echo -e "${BOLD}${CYAN}$1${NC}"
    print_separator
    echo ""
}

# 运行单个验证器
run_validator() {
    local name=$1
    local file=$2
    local spec=$3

    echo -e "${BLUE}📋 运行 ${name} 协议验证器${NC}"
    echo -e "   规范: ${spec}"
    echo -e "   文件: ${file}"
    echo ""

    # 检查文件是否存在
    if [ ! -f "$file" ]; then
        echo -e "${RED}❌ 错误: 验证器文件不存在${NC}"
        echo ""
        FAILED_VALIDATORS=$((FAILED_VALIDATORS + 1))
        return 1
    fi

    # 运行验证器并捕获输出
    local output_file="$RESULTS_DIR/${name}_output_$TIMESTAMP.txt"

    if dart --packages=../../../.dart_tool/package_config.json "$file" > "$output_file" 2>&1; then
        # 分析输出，查找通过/失败的测试
        local passed=$(grep -c "✅ 验证通过" "$output_file" 2>/dev/null || echo "0")
        local failed=$(grep -c "❌ 验证失败" "$output_file" 2>/dev/null || echo "0")
        local total=$((passed + failed))

        echo -e "${GREEN}✅ ${name} 验证器运行成功${NC}"
        echo -e "   测试用例: ${total} 个"
        echo -e "   通过: ${passed} 个"

        if [ "$failed" -gt 0 ]; then
            echo -e "   ${YELLOW}失败: ${failed} 个${NC}"
        else
            echo -e "   失败: ${failed} 个"
        fi

        echo -e "   输出保存到: ${output_file}"
        echo ""

        PASSED_VALIDATORS=$((PASSED_VALIDATORS + 1))
        return 0
    else
        echo -e "${RED}❌ ${name} 验证器运行失败${NC}"
        echo -e "   错误日志: ${output_file}"
        echo ""

        # 显示错误信息的前10行
        echo -e "${YELLOW}错误详情:${NC}"
        head -n 10 "$output_file"
        echo ""

        FAILED_VALIDATORS=$((FAILED_VALIDATORS + 1))
        return 1
    fi
}

# 生成报告
generate_report() {
    echo -e "${CYAN}📝 生成合规性报告...${NC}"

    cat > "$REPORT_FILE" <<EOF
# whixp协议合规性测试报告

**生成时间**: $(date +"%Y-%m-%d %H:%M:%S")

## 测试概览

- **总验证器数**: ${TOTAL_VALIDATORS}
- **通过**: ${PASSED_VALIDATORS}
- **失败**: ${FAILED_VALIDATORS}
- **通过率**: $(awk "BEGIN {printf \"%.1f\", ($PASSED_VALIDATORS/$TOTAL_VALIDATORS)*100}")%

## 验证器详情

EOF

    # 为每个验证器添加详细信息
    local i=0
    for name in "${VALIDATOR_NAMES[@]}"; do
        local file="${VALIDATOR_FILES[$i]}"
        local spec="${VALIDATOR_SPECS[$i]}"
        local output_file="$RESULTS_DIR/${name}_output_$TIMESTAMP.txt"

        if [ -f "$output_file" ]; then
            local passed=$(grep -c "✅ 验证通过" "$output_file" 2>/dev/null || echo "0")
            local failed=$(grep -c "❌ 验证失败" "$output_file" 2>/dev/null || echo "0")
            local total=$((passed + failed))
            local status="✅ 通过"

            if grep -q "错误" "$output_file" 2>/dev/null || grep -q "Unhandled exception" "$output_file" 2>/dev/null; then
                status="❌ 失败（运行错误）"
            elif [ "$failed" -gt 0 ]; then
                status="⚠️ 部分通过"
            fi

            local cap_name=$(capitalize "$name")

            cat >> "$REPORT_FILE" <<EOF
### ${cap_name} 协议验证

- **规范**: ${spec}
- **状态**: ${status}
- **测试用例**: ${total}
- **通过**: ${passed}
- **失败**: ${failed}
- **验证器文件**: \`${file}\`

EOF

            # 如果有失败的测试，添加详细信息
            if [ "$failed" -gt 0 ] || grep -q "错误" "$output_file" 2>/dev/null; then
                echo "**失败详情**:" >> "$REPORT_FILE"
                echo '```' >> "$REPORT_FILE"
                grep -A 5 "❌\|ERROR\|错误" "$output_file" 2>/dev/null | head -n 30 >> "$REPORT_FILE" || echo "无详细错误信息" >> "$REPORT_FILE"
                echo '```' >> "$REPORT_FILE"
                echo "" >> "$REPORT_FILE"
            fi
        fi

        i=$((i + 1))
    done

    # 添加协议合规性总结
    cat >> "$REPORT_FILE" <<EOF

## 协议合规性总结

### 已验证的XMPP功能

EOF

    i=0
    for name in "${VALIDATOR_NAMES[@]}"; do
        local spec="${VALIDATOR_SPECS[$i]}"
        local cap_name=$(capitalize "$name")
        echo "- **${cap_name}**: ${spec}" >> "$REPORT_FILE"
        i=$((i + 1))
    done

    cat >> "$REPORT_FILE" <<EOF

### 合规性评估

EOF

    if [ "$FAILED_VALIDATORS" -eq 0 ]; then
        cat >> "$REPORT_FILE" <<EOF
✅ **所有协议验证器通过**

whixp库生成的XML完全符合相关XMPP规范。所有验证的协议功能都正确实现了规范要求。

EOF
    elif [ "$PASSED_VALIDATORS" -gt "$FAILED_VALIDATORS" ]; then
        cat >> "$REPORT_FILE" <<EOF
⚠️ **大部分协议验证器通过**

whixp库在大多数协议功能上符合XMPP规范，但在某些验证器中发现了问题。建议查看失败的验证器详情并修复相关问题。

EOF
    else
        cat >> "$REPORT_FILE" <<EOF
❌ **多个协议验证器失败**

whixp库在多个协议功能上存在合规性问题。强烈建议查看所有失败的验证器，并优先修复这些协议合规性问题。

EOF
    fi

    cat >> "$REPORT_FILE" <<EOF
### 下一步建议

1. 查看失败的验证器输出，了解具体的合规性问题
2. 修复whixp库中不符合规范的XML生成逻辑
3. 在实际XMPP操作中捕获XML，使用验证器进行验证
4. 定期运行合规性测试，确保持续符合XMPP规范

## 相关文件

- **协议验证器目录**: \`test/vendor/whixp/protocol/\`
- **测试结果目录**: \`${RESULTS_DIR}\`
- **详细输出文件**: \`${RESULTS_DIR}/*_output_${TIMESTAMP}.txt\`

---

*此报告由 \`run_compliance_tests.sh\` 自动生成*
EOF

    echo -e "${GREEN}✅ 报告已生成: ${REPORT_FILE}${NC}"
    echo ""
}

# 显示最终结果
show_summary() {
    print_section "测试总结"

    echo -e "${BOLD}总验证器数:${NC} ${TOTAL_VALIDATORS}"
    echo -e "${GREEN}${BOLD}通过:${NC} ${PASSED_VALIDATORS}"

    if [ "$FAILED_VALIDATORS" -gt 0 ]; then
        echo -e "${RED}${BOLD}失败:${NC} ${FAILED_VALIDATORS}"
    else
        echo -e "${BOLD}失败:${NC} ${FAILED_VALIDATORS}"
    fi

    local pass_rate=$(awk "BEGIN {printf \"%.1f\", ($PASSED_VALIDATORS/$TOTAL_VALIDATORS)*100}")
    echo -e "${BOLD}通过率:${NC} ${pass_rate}%"
    echo ""

    if [ "$FAILED_VALIDATORS" -eq 0 ]; then
        echo -e "${GREEN}${BOLD}🎉 所有协议验证器通过！${NC}"
    else
        echo -e "${YELLOW}${BOLD}⚠️  部分验证器失败，请查看报告了解详情${NC}"
    fi

    echo ""
    print_separator
}

# 主函数
main() {
    # 解析命令行参数
    local selected_validators=()
    local run_all=true
    local report_only=false

    while [[ $# -gt 0 ]]; do
        case $1 in
            --help|-h)
                show_help
                ;;
            --connection)
                selected_validators+=("connection")
                run_all=false
                shift
                ;;
            --messaging)
                selected_validators+=("messaging")
                run_all=false
                shift
                ;;
            --presence)
                selected_validators+=("presence")
                run_all=false
                shift
                ;;
            --roster)
                selected_validators+=("roster")
                run_all=false
                shift
                ;;
            --discovery)
                selected_validators+=("discovery")
                run_all=false
                shift
                ;;
            --report-only)
                report_only=true
                shift
                ;;
            *)
                echo -e "${RED}错误: 未知选项 $1${NC}"
                echo ""
                show_help
                ;;
        esac
    done

    # 如果运行所有验证器，填充列表
    if [ "$run_all" = true ]; then
        selected_validators=("${VALIDATOR_NAMES[@]}")
    fi

    TOTAL_VALIDATORS=${#selected_validators[@]}

    # 打印头部
    print_section "whixp 协议合规性测试"

    echo "此脚本运行所有whixp协议验证器，检查XML输出是否符合XMPP规范"
    echo ""
    echo "将运行的验证器: ${TOTAL_VALIDATORS} 个"
    for name in "${selected_validators[@]}"; do
        local idx=$(get_validator_index "$name")
        if [ "$idx" -ge 0 ]; then
            echo "  • ${name} - ${VALIDATOR_SPECS[$idx]}"
        fi
    done
    echo ""

    if [ "$report_only" = false ]; then
        # 运行所有选定的验证器
        print_section "运行协议验证器"

        for name in "${selected_validators[@]}"; do
            local idx=$(get_validator_index "$name")
            if [ "$idx" -ge 0 ]; then
                run_validator "$name" "${VALIDATOR_FILES[$idx]}" "${VALIDATOR_SPECS[$idx]}"
            fi
        done
    else
        echo -e "${YELLOW}⏭️  跳过测试运行（--report-only模式）${NC}"
        echo ""
    fi

    # 生成报告
    print_section "生成报告"
    generate_report

    # 显示总结
    show_summary

    # 返回适当的退出码
    if [ "$FAILED_VALIDATORS" -gt 0 ]; then
        exit 1
    else
        exit 0
    fi
}

# 运行主函数
main "$@"
