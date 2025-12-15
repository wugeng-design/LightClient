#!/bin/bash
# Monkey测试日志分析工具
# 用于分析logcat日志，识别崩溃、ANR和异常

# ============================================
# 配置
# ============================================

LOG_FILE="$1"

if [ -z "$LOG_FILE" ]; then
    echo "用法: $0 <logcat日志文件>"
    echo "示例: $0 test/monkey/logs/logcat_20250113_123456.log"
    exit 1
fi

if [ ! -f "$LOG_FILE" ]; then
    echo "错误: 文件不存在: $LOG_FILE"
    exit 1
fi

# 颜色
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# ============================================
# 分析函数
# ============================================

analyze_crashes() {
    echo -e "${RED}🔥 崩溃分析${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    local crash_count=$(grep -c "FATAL EXCEPTION" "$LOG_FILE")

    if [ $crash_count -eq 0 ]; then
        echo -e "${GREEN}✅ 未检测到崩溃${NC}"
    else
        echo -e "${RED}❌ 检测到 $crash_count 个崩溃${NC}\n"

        # 提取崩溃信息
        grep -A 20 "FATAL EXCEPTION" "$LOG_FILE" | head -50
    fi
    echo ""
}

analyze_anr() {
    echo -e "${YELLOW}⏰ ANR (应用无响应) 分析${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    local anr_count=$(grep -c "ANR in" "$LOG_FILE")

    if [ $anr_count -eq 0 ]; then
        echo -e "${GREEN}✅ 未检测到ANR${NC}"
    else
        echo -e "${YELLOW}⚠️  检测到 $anr_count 个ANR${NC}\n"

        grep -B 5 -A 10 "ANR in" "$LOG_FILE" | head -30
    fi
    echo ""
}

analyze_exceptions() {
    echo -e "${CYAN}⚡ 异常分析${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # 统计不同类型的异常
    echo "异常类型分布:"
    grep -oE "[A-Za-z]+Exception" "$LOG_FILE" | sort | uniq -c | sort -rn | head -10

    echo ""
    echo "高频异常详情:"

    # NullPointerException
    local npe_count=$(grep -c "NullPointerException" "$LOG_FILE")
    if [ $npe_count -gt 0 ]; then
        echo -e "  ${RED}• NullPointerException: $npe_count 次${NC}"
        grep -B 2 "NullPointerException" "$LOG_FILE" | grep "at" | head -5 | sed 's/^/    /'
    fi

    # IllegalStateException
    local ise_count=$(grep -c "IllegalStateException" "$LOG_FILE")
    if [ $ise_count -gt 0 ]; then
        echo -e "  ${YELLOW}• IllegalStateException: $ise_count 次${NC}"
        grep -B 2 "IllegalStateException" "$LOG_FILE" | grep "at" | head -5 | sed 's/^/    /'
    fi

    echo ""
}

analyze_errors() {
    echo -e "${RED}🐛 错误分析${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # 统计Error级别日志
    local error_count=$(grep -E " E/" "$LOG_FILE" | wc -l)
    echo "Error级别日志: $error_count 条"

    if [ $error_count -gt 0 ]; then
        echo ""
        echo "高频错误消息 (Top 10):"
        grep -E " E/" "$LOG_FILE" | cut -d':' -f2- | sort | uniq -c | sort -rn | head -10 | sed 's/^/  /'
    fi

    echo ""
}

analyze_warnings() {
    echo -e "${YELLOW}⚠️  警告分析${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    local warning_count=$(grep -E " W/" "$LOG_FILE" | wc -l)
    echo "Warning级别日志: $warning_count 条"

    if [ $warning_count -gt 0 ]; then
        echo ""
        echo "高频警告消息 (Top 5):"
        grep -E " W/" "$LOG_FILE" | cut -d':' -f2- | sort | uniq -c | sort -rn | head -5 | sed 's/^/  /'
    fi

    echo ""
}

analyze_memory() {
    echo -e "${BLUE}💾 内存分析${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # GC事件
    local gc_count=$(grep -c "GC_" "$LOG_FILE")
    echo "GC事件: $gc_count 次"

    # 内存警告
    local low_memory=$(grep -c "Low memory" "$LOG_FILE")
    if [ $low_memory -gt 0 ]; then
        echo -e "${RED}⚠️  低内存警告: $low_memory 次${NC}"
    fi

    # OOM
    local oom_count=$(grep -c "OutOfMemoryError" "$LOG_FILE")
    if [ $oom_count -gt 0 ]; then
        echo -e "${RED}❌ 内存溢出: $oom_count 次${NC}"
    fi

    echo ""
}

analyze_flutter_specific() {
    echo -e "${CYAN}🎯 Flutter特定问题${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # Flutter错误
    local flutter_error=$(grep -c "flutter.*error" "$LOG_FILE")
    if [ $flutter_error -gt 0 ]; then
        echo "Flutter错误: $flutter_error 次"
        grep -i "flutter.*error" "$LOG_FILE" | head -5 | sed 's/^/  /'
    fi

    # Widget错误
    local widget_error=$(grep -c "WidgetError\|Widget build" "$LOG_FILE")
    if [ $widget_error -gt 0 ]; then
        echo "Widget错误: $widget_error 次"
    fi

    # 渲染问题
    local render_error=$(grep -c "RenderBox\|RenderObject" "$LOG_FILE")
    if [ $render_error -gt 0 ]; then
        echo "渲染问题: $render_error 次"
    fi

    echo ""
}

generate_summary() {
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "📊 总结报告"
    echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"

    local crash_count=$(grep -c "FATAL EXCEPTION" "$LOG_FILE")
    local anr_count=$(grep -c "ANR in" "$LOG_FILE")
    local exception_count=$(grep -cE "[A-Za-z]+Exception" "$LOG_FILE")
    local error_count=$(grep -cE " E/" "$LOG_FILE")
    local warning_count=$(grep -cE " W/" "$LOG_FILE")

    echo "统计信息:"
    echo "  崩溃 (FATAL): $crash_count"
    echo "  ANR: $anr_count"
    echo "  异常: $exception_count"
    echo "  错误日志: $error_count"
    echo "  警告日志: $warning_count"
    echo ""

    # 评分
    local score=100
    score=$((score - crash_count * 20))
    score=$((score - anr_count * 10))
    score=$((score - exception_count / 10))

    if [ $score -lt 0 ]; then
        score=0
    fi

    echo -n "稳定性评分: "
    if [ $score -ge 80 ]; then
        echo -e "${GREEN}$score/100 (优秀)${NC}"
    elif [ $score -ge 60 ]; then
        echo -e "${YELLOW}$score/100 (良好)${NC}"
    else
        echo -e "${RED}$score/100 (需改进)${NC}"
    fi

    echo ""

    # 建议
    echo "🔧 建议:"
    if [ $crash_count -gt 0 ]; then
        echo "  ❗ 优先修复崩溃问题"
    fi
    if [ $anr_count -gt 0 ]; then
        echo "  ❗ 检查主线程耗时操作"
    fi
    if [ $exception_count -gt 50 ]; then
        echo "  ⚠️  异常数量较多，建议进行代码审查"
    fi
    if [ $score -ge 80 ]; then
        echo -e "  ${GREEN}✅ 应用稳定性良好${NC}"
    fi

    echo ""
}

# ============================================
# 主程序
# ============================================

clear
echo -e "${BLUE}╔══════════════════════════════════════╗"
echo "║   Monkey测试日志分析工具            ║"
echo -e "╚══════════════════════════════════════╝${NC}\n"

echo "分析文件: $LOG_FILE"
echo "文件大小: $(du -h "$LOG_FILE" | cut -f1)"
echo "日志行数: $(wc -l < "$LOG_FILE")"
echo ""

# 执行各项分析
analyze_crashes
analyze_anr
analyze_exceptions
analyze_errors
analyze_warnings
analyze_memory
analyze_flutter_specific
generate_summary

echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo "分析完成！"
echo ""
