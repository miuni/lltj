#!/usr/bin/env bash
# lltj - VPS traffic statistics
# Usage: ll            open the menu
#        ll --status   print status once (non-interactive)
#        ll --collect  sample interface counters once (used by timer/cron)
#        ll --help     show help
#
# Data model: every minute the RX/TX counters of the main interface are
# sampled; the delta since the previous sample is added to today's row in
# daily.tsv. Counter resets (reboot) are detected and handled.

set -u

VERSION="1.2.1"

# ---------------------------------------------------------------- paths ----
if [ -n "${LLTJ_CONFIG_DIR:-}" ]; then
    CONFIG_DIR="$LLTJ_CONFIG_DIR"
elif [ "$(id -u)" = "0" ]; then
    CONFIG_DIR="/etc/lltj"
else
    CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/lltj"
fi

if [ -n "${LLTJ_DATA_DIR:-}" ]; then
    DATA_DIR="$LLTJ_DATA_DIR"
elif [ "$(id -u)" = "0" ]; then
    DATA_DIR="/var/lib/lltj"
else
    DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/lltj"
fi

CONFIG_FILE="$CONFIG_DIR/config"
DAILY_FILE="$DATA_DIR/daily.tsv"
STATE_FILE="$DATA_DIR/state"
SYS_NET="${LLTJ_SYS_NET:-/sys/class/net}"

# ------------------------------------------------------------- defaults ----
UI_LANG="zh"
START_DATE=""
END_DATE=""
PERIOD_MODE="monthly"  # monthly (simple) | custom
MONTHLY_START_DAY=1    # for monthly mode: cycle starts on this day
TOTAL_BYTES=0          # 0 = unlimited / not set
MODE="both"            # down | up | both
IFACE="auto"

# --------------------------------------------------------------- colors ----
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    C_BOLD=$'\033[1m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
    C_RED=$'\033[31m'; C_CYAN=$'\033[36m'; C_RESET=$'\033[0m'
else
    C_BOLD=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_CYAN=""; C_RESET=""
fi

# ----------------------------------------------------------------- i18n ----
load_lang() {
    if [ "$UI_LANG" = "en" ]; then
        L_TITLE="VPS Traffic Statistics (lltj)"
        L_IFACE="Interface"
        L_AUTO="auto"
        L_PERIOD="Period"
        L_DAYS_LEFT="days left"
        L_PERIOD_DOWN="Period download"
        L_PERIOD_UP="Period upload"
        L_PERIOD_COUNTED="Period counted traffic"
        L_MODE_DOWN="download only"
        L_MODE_UP="upload only"
        L_MODE_BOTH="download + upload"
        L_QUOTA="Quota"
        L_USED="used"
        L_REMAINING="remaining"
        L_UNLIMITED="unlimited"
        L_DAILY_AVG="Daily average"
        L_PROJECTED="Projected at period end"
        L_TODAY="Today"
        L_CUMULATIVE="Cumulative"
        L_CUM_DOWN="Cumulative download"
        L_CUM_UP="Cumulative upload"
        L_CUM_COUNTED="Cumulative counted"
        L_SINCE="(cumulative since statistics started)"
        L_MENU_REFRESH="Refresh"
        L_MENU_SETTINGS="Settings"
        L_MENU_DAILY="Daily details in period"
        L_MENU_RESET="Reset statistics data"
        L_MENU_UPDATE="Update script"
        L_MENU_UNINSTALL="Uninstall"
        L_UPD_CHECKING="Checking for updates..."
        L_UPD_LATEST="Already the latest version"
        L_UPD_NEW="New version available"
        L_UPD_CONFIRM="Update now? (config and data are kept)"
        L_UPD_DONE="Updated. Restarting menu..."
        L_UPD_FAIL="Update failed: could not download the new version."
        L_UPD_HINT="Check your network connection to GitHub, or update via: cd lltj && git pull && bash install.sh (a private fork needs GITHUB_TOKEN set)"
        L_UPD_INVALID="Downloaded file failed validation; update aborted."
        L_UPD_NO_CURL="curl is required for updating."
        L_MENU_EXIT="Exit"
        L_CHOOSE="Choose"
        L_INVALID="Invalid choice."
        L_PRESS_ENTER="Press Enter to continue..."
        L_SETTINGS="Settings"
        L_SET_LANG="Language / 语言"
        L_SET_START="Start date"
        L_SET_END="End date"
        L_SET_TOTAL="Total quota"
        L_SET_MODE="Counting mode"
        L_SET_IFACE="Interface"
        L_SET_PERIOD="Statistics period"
        L_PERIOD_SIMPLE="Simple: monthly start day"
        L_PERIOD_CUSTOM="Custom: start/end dates"
        L_MONTHLY_DAY="Monthly start day"
        L_ENTER_DAY="Enter monthly start day (1-31; short months use their last day)"
        L_DAY_ERR="Invalid day, enter 1-31."
        L_EFFECTIVE="Current period"
        L_SIMPLE="simple"
        L_CUSTOM="custom"
        L_KEEP="Enter to keep"
        L_BACK="Back"
        L_CURRENT="current"
        L_ENTER_DATE="Enter date (YYYY-MM-DD)"
        L_DATE_ERR="Invalid date, format must be YYYY-MM-DD."
        L_RANGE_ERR="Start date must not be after end date."
        L_ENTER_TOTAL="Enter total quota (e.g. 1000, 500GB, 1TB; 0 = unlimited)"
        L_TOTAL_ERR="Invalid amount."
        L_SAVED="Saved."
        L_CONFIRM_RESET="Delete all recorded traffic data?"
        L_CONFIRM_UNINSTALL="Uninstall lltj (remove ll command and timer)?"
        L_CONFIRM_PURGE="Also delete config and recorded data?"
        L_CANCELLED="Cancelled."
        L_DONE="Done."
        L_YESNO="[y/N]"
        L_NO_DATA="No data in this period yet."
        L_DATE_COL="Date"
        L_UNINSTALL_DONE="Uninstalled. Run install.sh again to reinstall."
        L_NOT_SET="not set"
    else
        L_TITLE="VPS 流量统计 (lltj)"
        L_IFACE="网卡"
        L_AUTO="自动"
        L_PERIOD="统计周期"
        L_DAYS_LEFT="剩余天数"
        L_PERIOD_DOWN="周期下行"
        L_PERIOD_UP="周期上行"
        L_PERIOD_COUNTED="周期计费流量"
        L_MODE_DOWN="仅下行"
        L_MODE_UP="仅上行"
        L_MODE_BOTH="上下行"
        L_QUOTA="总流量"
        L_USED="已用"
        L_REMAINING="剩余"
        L_UNLIMITED="不限量"
        L_DAILY_AVG="日均流量"
        L_PROJECTED="预计周期结束用量"
        L_TODAY="今日"
        L_CUMULATIVE="累计"
        L_CUM_DOWN="累计下行"
        L_CUM_UP="累计上行"
        L_CUM_COUNTED="累计计费流量"
        L_SINCE="(累计自开始统计之日起)"
        L_MENU_REFRESH="刷新"
        L_MENU_SETTINGS="设置"
        L_MENU_DAILY="周期内每日明细"
        L_MENU_RESET="清空统计数据"
        L_MENU_UPDATE="更新脚本"
        L_MENU_UNINSTALL="卸载"
        L_UPD_CHECKING="正在检查更新..."
        L_UPD_LATEST="已是最新版本"
        L_UPD_NEW="发现新版本"
        L_UPD_CONFIRM="现在更新？（配置和统计数据保留）"
        L_UPD_DONE="更新完成，正在重启菜单..."
        L_UPD_FAIL="更新失败：无法下载新版本。"
        L_UPD_HINT="请检查到 GitHub 的网络连接，或用 git 更新：cd lltj && git pull && bash install.sh（私人 fork 需先设置 GITHUB_TOKEN）"
        L_UPD_INVALID="下载的文件校验未通过，已取消更新。"
        L_UPD_NO_CURL="更新需要 curl。"
        L_MENU_EXIT="退出"
        L_CHOOSE="请选择"
        L_INVALID="无效选择。"
        L_PRESS_ENTER="按回车继续..."
        L_SETTINGS="设置"
        L_SET_LANG="语言 / Language"
        L_SET_START="起始日期"
        L_SET_END="结束日期"
        L_SET_TOTAL="VPS 总流量"
        L_SET_MODE="流量计算方式"
        L_SET_IFACE="统计网卡"
        L_SET_PERIOD="统计周期设置"
        L_PERIOD_SIMPLE="简单设置：每月起始日"
        L_PERIOD_CUSTOM="自定义设置：起止日期"
        L_MONTHLY_DAY="每月起始日"
        L_ENTER_DAY="输入每月起始日 (1-31；短月份自动用月末)"
        L_DAY_ERR="日期无效，请输入 1-31。"
        L_EFFECTIVE="当前生效周期"
        L_SIMPLE="简单"
        L_CUSTOM="自定义"
        L_KEEP="回车保持"
        L_BACK="返回"
        L_CURRENT="当前"
        L_ENTER_DATE="输入日期 (YYYY-MM-DD)"
        L_DATE_ERR="日期无效，格式须为 YYYY-MM-DD。"
        L_RANGE_ERR="起始日期不能晚于结束日期。"
        L_ENTER_TOTAL="输入总流量 (如 1000、500GB、1TB；0 = 不限量)"
        L_TOTAL_ERR="数量无效。"
        L_SAVED="已保存。"
        L_CONFIRM_RESET="确定清空全部流量统计数据？"
        L_CONFIRM_UNINSTALL="确定卸载 lltj（删除 ll 命令和定时任务）？"
        L_CONFIRM_PURGE="同时删除配置和统计数据？"
        L_CANCELLED="已取消。"
        L_DONE="完成。"
        L_YESNO="[y/N]"
        L_NO_DATA="该周期内暂无数据。"
        L_DATE_COL="日期"
        L_UNINSTALL_DONE="已卸载。重新运行 install.sh 即可重装。"
        L_NOT_SET="未设置"
    fi
}

mode_label() {
    case "$MODE" in
        down) echo "$L_MODE_DOWN" ;;
        up)   echo "$L_MODE_UP" ;;
        *)    echo "$L_MODE_BOTH" ;;
    esac
}

period_mode_label() {
    if [ "$PERIOD_MODE" = "monthly" ]; then
        echo "$L_SIMPLE · $L_MONTHLY_DAY $MONTHLY_START_DAY"
    else
        echo "$L_CUSTOM"
    fi
}

# --------------------------------------------------------------- config ----
valid_date() {
    case "$1" in
        [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
        *) return 1 ;;
    esac
    [ "$(date -d "$1" +%F 2>/dev/null)" = "$1" ]
}

today() { echo "${LLTJ_TODAY:-$(date +%F)}"; }

default_period() {
    local first
    first="$(today | cut -c1-7)-01"
    START_DATE="$first"
    END_DATE="$(date -d "$first +1 month -1 day" +%F)"
}

clamped_date() {  # YYYY-MM day -> YYYY-MM-DD, day clamped to month length
    local last d="$2"
    last="$(date -d "$1-01 +1 month -1 day" +%d)"
    [ "$d" -gt "$last" ] && d="$last"
    printf '%s-%02d' "$1" "$d"
}

# Simple mode: the cycle runs from MONTHLY_START_DAY of one month to the day
# before MONTHLY_START_DAY of the next, rolling automatically each month.
compute_monthly_period() {
    local t ym cur_start
    t="$(today)"; ym="${t%-*}"
    cur_start="$(clamped_date "$ym" "$MONTHLY_START_DAY")"
    if [ "$t" \< "$cur_start" ]; then
        START_DATE="$(clamped_date "$(date -d "$ym-01 -1 month" +%Y-%m)" "$MONTHLY_START_DAY")"
        END_DATE="$(date -d "$cur_start -1 day" +%F)"
    else
        START_DATE="$cur_start"
        END_DATE="$(date -d "$(clamped_date "$(date -d "$ym-01 +1 month" +%Y-%m)" "$MONTHLY_START_DAY") -1 day" +%F)"
    fi
}

apply_period_mode() {
    [ "$PERIOD_MODE" = "monthly" ] && compute_monthly_period
    return 0
}

load_config() {
    default_period
    if [ ! -f "$CONFIG_FILE" ]; then
        apply_period_mode
        return 0
    fi
    PERIOD_MODE="custom"  # legacy config without PERIOD_MODE: keep its dates
    local key value
    while IFS='=' read -r key value; do
        case "$key" in
            UI_LANG)     [ "$value" = "en" ] || [ "$value" = "zh" ] && UI_LANG="$value" ;;
            START_DATE)  valid_date "$value" && START_DATE="$value" ;;
            END_DATE)    valid_date "$value" && END_DATE="$value" ;;
            TOTAL_BYTES) case "$value" in ''|*[!0-9]*) ;; *) TOTAL_BYTES="$value" ;; esac ;;
            MODE)        case "$value" in down|up|both) MODE="$value" ;; esac ;;
            IFACE)       [ -n "$value" ] && IFACE="$value" ;;
            PERIOD_MODE) case "$value" in monthly|custom) PERIOD_MODE="$value" ;; esac ;;
            MONTHLY_START_DAY)
                case "$value" in ''|*[!0-9]*) ;;
                    *) [ "$value" -ge 1 ] && [ "$value" -le 31 ] && MONTHLY_START_DAY="$value" ;;
                esac ;;
        esac
    done < "$CONFIG_FILE"
    if [ "$START_DATE" \> "$END_DATE" ]; then
        local tmp="$START_DATE"; START_DATE="$END_DATE"; END_DATE="$tmp"
    fi
    apply_period_mode
}

save_config() {
    mkdir -p "$CONFIG_DIR"
    local tmp="$CONFIG_FILE.tmp.$$"
    {
        echo "UI_LANG=$UI_LANG"
        echo "PERIOD_MODE=$PERIOD_MODE"
        echo "MONTHLY_START_DAY=$MONTHLY_START_DAY"
        echo "START_DATE=$START_DATE"
        echo "END_DATE=$END_DATE"
        echo "TOTAL_BYTES=$TOTAL_BYTES"
        echo "MODE=$MODE"
        echo "IFACE=$IFACE"
    } > "$tmp" && mv "$tmp" "$CONFIG_FILE"
}

# -------------------------------------------------------------- helpers ----
fmt_bytes() {
    awk -v b="$1" 'BEGIN {
        split("B KB MB GB TB PB", u, " ")
        i = 1
        while (b >= 1024 && i < 6) { b /= 1024; i++ }
        if (i == 1) printf "%d %s", b, u[i]
        else printf "%.2f %s", b, u[i]
    }'
}

days_between() {  # $1 - $2 in days
    local a b
    a="$(date -d "$1" +%s)"; b="$(date -d "$2" +%s)"
    echo $(( (a - b) / 86400 ))
}

counted_of() {  # rx tx -> counted bytes per MODE
    case "$MODE" in
        down) echo "$1" ;;
        up)   echo "$2" ;;
        *)    awk -v a="$1" -v b="$2" 'BEGIN { printf "%.0f", a + b }' ;;
    esac
}

pause() {
    printf '%s' "$L_PRESS_ENTER"
    read -r _ || true
}

confirm() {  # $1 = question
    local ans
    printf '%s %s ' "$1" "$L_YESNO"
    read -r ans || return 1
    case "$ans" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# ------------------------------------------------------------ collecting ---
detect_iface() {
    if [ "$IFACE" != "auto" ] && [ -d "$SYS_NET/$IFACE" ]; then
        echo "$IFACE"; return 0
    fi
    local dev=""
    if command -v ip >/dev/null 2>&1; then
        dev="$(ip route show default 2>/dev/null | awk '/^default/ { for (i=1;i<=NF;i++) if ($i=="dev") { print $(i+1); exit } }')"
    fi
    if [ -n "$dev" ] && [ -d "$SYS_NET/$dev" ]; then
        echo "$dev"; return 0
    fi
    local d
    for d in "$SYS_NET"/*; do
        [ -d "$d" ] || continue
        [ "$(basename "$d")" = "lo" ] && continue
        basename "$d"; return 0
    done
    return 1
}

read_counters() {  # $1 = iface -> "rx tx"
    local rx tx
    rx="$(cat "$SYS_NET/$1/statistics/rx_bytes" 2>/dev/null)"
    tx="$(cat "$SYS_NET/$1/statistics/tx_bytes" 2>/dev/null)"
    case "$rx" in ''|*[!0-9]*) return 1 ;; esac
    case "$tx" in ''|*[!0-9]*) return 1 ;; esac
    echo "$rx $tx"
}

collect() {
    mkdir -p "$DATA_DIR"
    # Serialize timer / menu / manual runs when flock is available.
    if command -v flock >/dev/null 2>&1; then
        exec 9>"$DATA_DIR/.lock" 2>/dev/null || true
        flock -n 9 2>/dev/null || return 0
    fi
    local iface counters rx tx
    iface="$(detect_iface)" || return 0
    counters="$(read_counters "$iface")" || return 0
    rx="${counters%% *}"; tx="${counters##* }"

    local s_iface="" s_rx=0 s_tx=0
    if [ -f "$STATE_FILE" ]; then
        read -r s_iface s_rx s_tx < "$STATE_FILE" || true
    fi
    case "$s_rx" in ''|*[!0-9]*) s_rx=0 ;; esac
    case "$s_tx" in ''|*[!0-9]*) s_tx=0 ;; esac

    # First run or interface changed: only set the baseline. Traffic before
    # statistics started cannot be recovered, so it is not counted.
    if [ "$s_iface" != "$iface" ]; then
        echo "$iface $rx $tx" > "$STATE_FILE"
        touch "$DAILY_FILE"
        return 0
    fi

    local drx dtx
    # Counter went backwards => reboot / interface reset. Everything counted
    # since the reset is new traffic.
    if [ "$rx" -ge "$s_rx" ]; then drx=$((rx - s_rx)); else drx="$rx"; fi
    if [ "$tx" -ge "$s_tx" ]; then dtx=$((tx - s_tx)); else dtx="$tx"; fi
    echo "$iface $rx $tx" > "$STATE_FILE"
    [ "$drx" -eq 0 ] && [ "$dtx" -eq 0 ] && { touch "$DAILY_FILE"; return 0; }

    local day tmp
    day="$(today)"
    tmp="$DAILY_FILE.tmp.$$"
    awk -F '\t' -v OFS='\t' -v day="$day" -v drx="$drx" -v dtx="$dtx" '
        $1 == day { $2 += drx; $3 += dtx; found = 1 }
        { print }
        END { if (!found) print day, drx, dtx }
    ' "$DAILY_FILE" 2>/dev/null | sort > "$tmp" && mv "$tmp" "$DAILY_FILE"
}

sum_range() {  # start end -> "rx tx" ; empty start/end = all
    [ -f "$DAILY_FILE" ] || { echo "0 0"; return; }
    awk -F '\t' -v s="$1" -v e="$2" '
        (s == "" || $1 >= s) && (e == "" || $1 <= e) { rx += $2; tx += $3 }
        END { printf "%.0f %.0f", rx, tx }
    ' "$DAILY_FILE"
}

# ---------------------------------------------------------------- status ---
progress_bar() {  # percent (float)
    awk -v p="$1" 'BEGIN {
        if (p > 100) p = 100
        n = int(p / 5 + 0.5)
        bar = ""
        for (i = 0; i < 20; i++) bar = bar (i < n ? "█" : "░")
        printf "[%s] %.1f%%", bar, p
    }'
}

show_status() {
    local iface period cum today_sum
    iface="$(detect_iface || echo '?')"
    period="$(sum_range "$START_DATE" "$END_DATE")"
    cum="$(sum_range "" "")"
    today_sum="$(sum_range "$(today)" "$(today)")"
    local p_rx="${period%% *}" p_tx="${period##* }"
    local c_rx="${cum%% *}"    c_tx="${cum##* }"
    local t_rx="${today_sum%% *}" t_tx="${today_sum##* }"
    local p_counted c_counted
    p_counted="$(counted_of "$p_rx" "$p_tx")"
    c_counted="$(counted_of "$c_rx" "$c_tx")"

    local days_total days_left days_elapsed
    days_total=$(( $(days_between "$END_DATE" "$START_DATE") + 1 ))
    days_left="$(days_between "$END_DATE" "$(today)")"
    [ "$days_left" -lt 0 ] && days_left=0
    # Daily average counts from the later of period start / first recorded
    # day, so installing mid-period does not understate the average.
    local avg_start="$START_DATE" first_day=""
    [ -f "$DAILY_FILE" ] && first_day="$(head -n 1 "$DAILY_FILE" | cut -f1)"
    if valid_date "$first_day" && [ "$first_day" \> "$avg_start" ]; then
        avg_start="$first_day"
    fi
    days_elapsed=$(( $(days_between "$(today)" "$avg_start") + 1 ))
    [ "$days_elapsed" -lt 0 ] && days_elapsed=0
    [ "$days_elapsed" -gt "$days_total" ] && days_elapsed="$days_total"

    echo "${C_CYAN}════════════════════════════════════════════${C_RESET}"
    echo "  ${C_BOLD}$L_TITLE${C_RESET}    $L_IFACE: $iface"
    echo "${C_CYAN}════════════════════════════════════════════${C_RESET}"
    echo "$L_PERIOD: $START_DATE ~ $END_DATE   ($(period_mode_label), $L_DAYS_LEFT: $days_left)"
    echo "$L_PERIOD_DOWN: $(fmt_bytes "$p_rx")    $L_PERIOD_UP: $(fmt_bytes "$p_tx")"
    echo "${C_BOLD}$L_PERIOD_COUNTED ($(mode_label)): $(fmt_bytes "$p_counted")${C_RESET}"

    if [ "$TOTAL_BYTES" -gt 0 ]; then
        local pct remaining color
        pct="$(awk -v a="$p_counted" -v b="$TOTAL_BYTES" 'BEGIN { printf "%.1f", (b > 0 ? a * 100 / b : 0) }')"
        remaining=$((TOTAL_BYTES - p_counted))
        [ "$remaining" -lt 0 ] && remaining=0
        color="$C_GREEN"
        awk -v p="$pct" 'BEGIN { exit !(p >= 90) }' && color="$C_RED" || \
            { awk -v p="$pct" 'BEGIN { exit !(p >= 70) }' && color="$C_YELLOW"; }
        echo "$L_QUOTA: $(fmt_bytes "$TOTAL_BYTES")    $L_USED: ${pct}%    $L_REMAINING: $(fmt_bytes "$remaining")"
        echo "${color}$(progress_bar "$pct")${C_RESET}"
    else
        echo "$L_QUOTA: $L_UNLIMITED ($L_NOT_SET)"
    fi

    if [ "$days_elapsed" -gt 0 ]; then
        local avg projected
        avg="$(awk -v a="$p_counted" -v d="$days_elapsed" 'BEGIN { printf "%.0f", a / d }')"
        projected="$(awk -v a="$avg" -v d="$days_total" 'BEGIN { printf "%.0f", a * d }')"
        echo "$L_DAILY_AVG: $(fmt_bytes "$avg")    $L_PROJECTED: $(fmt_bytes "$projected")"
    fi

    echo "────────────────────────────────────────────"
    echo "$L_TODAY: ↓ $(fmt_bytes "$t_rx")    ↑ $(fmt_bytes "$t_tx")"
    echo "$L_CUM_DOWN: $(fmt_bytes "$c_rx")    $L_CUM_UP: $(fmt_bytes "$c_tx")"
    echo "${C_BOLD}$L_CUM_COUNTED ($(mode_label)): $(fmt_bytes "$c_counted")${C_RESET}  $L_SINCE"
}

# ----------------------------------------------------------------- menus ---
daily_details() {
    echo
    printf '%-12s %14s %14s %14s\n' "$L_DATE_COL" "↓" "↑" "$(mode_label)"
    echo "────────────────────────────────────────────────────────"
    local found=0 day rx tx
    if [ -f "$DAILY_FILE" ]; then
        while IFS="$(printf '\t')" read -r day rx tx; do
            [ "$day" \< "$START_DATE" ] && continue
            [ "$day" \> "$END_DATE" ] && continue
            found=1
            printf '%-12s %14s %14s %14s\n' "$day" \
                "$(fmt_bytes "$rx")" "$(fmt_bytes "$tx")" \
                "$(fmt_bytes "$(counted_of "$rx" "$tx")")"
        done < "$DAILY_FILE"
    fi
    [ "$found" -eq 0 ] && echo "$L_NO_DATA"
    echo
    pause
}

set_language() {
    echo
    echo "  1) 中文"
    echo "  2) English"
    printf '%s: ' "$L_CHOOSE"
    local c; read -r c || return
    case "$c" in
        1) UI_LANG="zh" ;;
        2) UI_LANG="en" ;;
        *) echo "$L_INVALID"; return ;;
    esac
    save_config; load_lang; echo "$L_SAVED"
}

set_custom_period() {
    local new_start="$START_DATE" new_end="$END_DATE" v
    printf '%s - %s (%s %s: %s): ' "$L_ENTER_DATE" "$L_SET_START" "$L_KEEP" "$L_CURRENT" "$START_DATE"
    read -r v || return
    if [ -n "$v" ]; then
        valid_date "$v" || { echo "$L_DATE_ERR"; return; }
        new_start="$v"
    fi
    printf '%s - %s (%s %s: %s): ' "$L_ENTER_DATE" "$L_SET_END" "$L_KEEP" "$L_CURRENT" "$END_DATE"
    read -r v || return
    if [ -n "$v" ]; then
        valid_date "$v" || { echo "$L_DATE_ERR"; return; }
        new_end="$v"
    fi
    if [ "$new_start" \> "$new_end" ]; then
        echo "$L_RANGE_ERR"; return
    fi
    START_DATE="$new_start"
    END_DATE="$new_end"
    PERIOD_MODE="custom"
    save_config
    echo "$L_SAVED $L_EFFECTIVE: $START_DATE ~ $END_DATE"
}

parse_total() {  # "1000" | "500GB" | "1.5TB" -> bytes (default unit GB, 1024-based)
    echo "$1" | awk '
        {
            s = toupper($0)
            if (s !~ /^[0-9]+(\.[0-9]+)?(KB|MB|GB|TB|PB|K|M|G|T|P)?$/) exit 1
            unit = "GB"
            if (match(s, /(KB|MB|GB|TB|PB|K|M|G|T|P)$/)) {
                unit = substr(s, RSTART, RLENGTH)
                s = substr(s, 1, RSTART - 1)
            }
            mult = 1024^3
            if (unit ~ /^K/) mult = 1024
            else if (unit ~ /^M/) mult = 1024^2
            else if (unit ~ /^G/) mult = 1024^3
            else if (unit ~ /^T/) mult = 1024^4
            else if (unit ~ /^P/) mult = 1024^5
            printf "%.0f", s * mult
        }'
}

set_monthly_day() {
    printf '%s (%s: %s): ' "$L_ENTER_DAY" "$L_CURRENT" "$MONTHLY_START_DAY"
    local v
    read -r v || return
    [ -z "$v" ] && return
    case "$v" in ''|*[!0-9]*) echo "$L_DAY_ERR"; return ;; esac
    if [ "$v" -lt 1 ] || [ "$v" -gt 31 ]; then
        echo "$L_DAY_ERR"; return
    fi
    MONTHLY_START_DAY="$v"
    PERIOD_MODE="monthly"
    apply_period_mode
    save_config
    echo "$L_SAVED $L_EFFECTIVE: $START_DATE ~ $END_DATE"
}

period_menu() {
    while true; do
        echo
        echo "${C_BOLD}── $L_SET_PERIOD ──${C_RESET}"
        echo "$L_CURRENT: $(period_mode_label)   $L_EFFECTIVE: $START_DATE ~ $END_DATE"
        echo "  1) $L_PERIOD_SIMPLE ($L_CURRENT: $MONTHLY_START_DAY)"
        echo "  2) $L_PERIOD_CUSTOM ($L_CURRENT: $START_DATE ~ $END_DATE)"
        echo "  0) $L_BACK"
        printf '%s: ' "$L_CHOOSE"
        local c
        read -r c || return
        case "$c" in
            1) set_monthly_day ;;
            2) set_custom_period ;;
            0) return ;;
            *) echo "$L_INVALID" ;;
        esac
    done
}

set_total() {
    local cur="$L_UNLIMITED"
    [ "$TOTAL_BYTES" -gt 0 ] && cur="$(fmt_bytes "$TOTAL_BYTES")"
    printf '%s (%s: %s): ' "$L_ENTER_TOTAL" "$L_CURRENT" "$cur"
    local v bytes
    read -r v || return
    [ -z "$v" ] && return
    v="$(echo "$v" | tr -d ' ')"
    bytes="$(parse_total "$v")" || { echo "$L_TOTAL_ERR"; return; }
    [ -z "$bytes" ] && { echo "$L_TOTAL_ERR"; return; }
    TOTAL_BYTES="$bytes"
    save_config; echo "$L_SAVED"
}

set_mode() {
    echo
    echo "  1) $L_MODE_DOWN"
    echo "  2) $L_MODE_UP"
    echo "  3) $L_MODE_BOTH"
    printf '%s (%s: %s): ' "$L_CHOOSE" "$L_CURRENT" "$(mode_label)"
    local c; read -r c || return
    case "$c" in
        1) MODE="down" ;;
        2) MODE="up" ;;
        3) MODE="both" ;;
        *) echo "$L_INVALID"; return ;;
    esac
    save_config; echo "$L_SAVED"
}

set_iface() {
    echo
    echo "  0) $L_AUTO ($L_CURRENT: $IFACE)"
    local i=0 d name
    local -a names=()
    for d in "$SYS_NET"/*; do
        [ -d "$d" ] || continue
        name="$(basename "$d")"
        [ "$name" = "lo" ] && continue
        i=$((i + 1)); names+=("$name")
        echo "  $i) $name"
    done
    printf '%s: ' "$L_CHOOSE"
    local c; read -r c || return
    case "$c" in
        0) IFACE="auto" ;;
        ''|*[!0-9]*) echo "$L_INVALID"; return ;;
        *)
            if [ "$c" -ge 1 ] && [ "$c" -le "${#names[@]}" ]; then
                IFACE="${names[$((c - 1))]}"
            else
                echo "$L_INVALID"; return
            fi
            ;;
    esac
    save_config
    rm -f "$STATE_FILE"   # re-baseline on the new interface
    collect
    echo "$L_SAVED"
}

settings_menu() {
    while true; do
        echo
        echo "${C_BOLD}── $L_SETTINGS ──${C_RESET}"
        echo "  1) $L_SET_LANG ($L_CURRENT: $UI_LANG)"
        echo "  2) $L_SET_PERIOD ($L_CURRENT: $(period_mode_label), $START_DATE ~ $END_DATE)"
        local cur_total="$L_UNLIMITED"
        [ "$TOTAL_BYTES" -gt 0 ] && cur_total="$(fmt_bytes "$TOTAL_BYTES")"
        echo "  3) $L_SET_TOTAL ($L_CURRENT: $cur_total)"
        echo "  4) $L_SET_MODE ($L_CURRENT: $(mode_label))"
        echo "  5) $L_SET_IFACE ($L_CURRENT: $IFACE)"
        echo "  0) $L_BACK"
        printf '%s: ' "$L_CHOOSE"
        local c
        read -r c || return
        case "$c" in
            1) set_language ;;
            2) period_menu ;;
            3) set_total ;;
            4) set_mode ;;
            5) set_iface ;;
            0) return ;;
            *) echo "$L_INVALID" ;;
        esac
    done
}

reset_data() {
    confirm "$L_CONFIRM_RESET" || { echo "$L_CANCELLED"; return; }
    mkdir -p "$DATA_DIR"
    : > "$DAILY_FILE"
    rm -f "$STATE_FILE"
    collect
    echo "$L_DONE"
}

update_script() {
    local repo="${LLTJ_REPO:-miuni/lltj}"
    local branch="${LLTJ_BRANCH:-main}"
    local token="${LLTJ_TOKEN:-${GITHUB_TOKEN:-}}"
    if ! command -v curl >/dev/null 2>&1; then
        echo "$L_UPD_NO_CURL"; pause; return
    fi
    echo "$L_UPD_CHECKING ($repo@$branch, $L_CURRENT: v$VERSION)"
    local tmpdir tmp
    tmpdir="$(mktemp -d)" || return
    tmp="$tmpdir/ll"
    local ok=0
    if [ -n "$token" ]; then
        curl -fsSL --max-time 30 \
            -H "Authorization: Bearer $token" \
            -H "Accept: application/vnd.github.raw" \
            "https://api.github.com/repos/$repo/contents/ll?ref=$branch" \
            -o "$tmp" && ok=1
    else
        curl -fsSL --max-time 30 \
            "https://raw.githubusercontent.com/$repo/$branch/ll" \
            -o "$tmp" && ok=1
    fi
    if [ "$ok" -ne 1 ] || [ ! -s "$tmp" ]; then
        echo "$L_UPD_FAIL"
        echo "$L_UPD_HINT"
        rm -rf "$tmpdir"; pause; return
    fi
    # Validate before touching the installed script.
    local new_version
    new_version="$(sed -n 's/^VERSION="\([^"]*\)".*/\1/p' "$tmp" | head -n 1)"
    if [ -z "$new_version" ] || ! head -n 1 "$tmp" | grep -q '^#!' \
       || ! grep -q 'lltj' "$tmp" || ! bash -n "$tmp" 2>/dev/null; then
        echo "$L_UPD_INVALID"
        rm -rf "$tmpdir"; pause; return
    fi
    if [ "$new_version" = "$VERSION" ]; then
        echo "$L_UPD_LATEST (v$VERSION)."
        rm -rf "$tmpdir"; pause; return
    fi
    echo "$L_UPD_NEW: v$VERSION -> v$new_version"
    if ! confirm "$L_UPD_CONFIRM"; then
        echo "$L_CANCELLED"
        rm -rf "$tmpdir"; return
    fi
    local self
    self="$(command -v ll 2>/dev/null || true)"
    [ -z "$self" ] && self="$0"
    cp "$self" "$self.bak" 2>/dev/null || true
    chmod +x "$tmp"
    # mv replaces the path with a new inode; the running bash keeps the old
    # one, so this is safe. Then restart into the new version.
    if mv "$tmp" "$self"; then
        rm -rf "$tmpdir"
        echo "$L_UPD_DONE"
        exec "$self"
    else
        echo "$L_UPD_FAIL"
        rm -rf "$tmpdir"; pause
    fi
}

uninstall() {
    confirm "$L_CONFIRM_UNINSTALL" || { echo "$L_CANCELLED"; return; }
    # systemd timer
    if command -v systemctl >/dev/null 2>&1; then
        systemctl disable --now lltj-collect.timer >/dev/null 2>&1 || true
        rm -f /etc/systemd/system/lltj-collect.service \
              /etc/systemd/system/lltj-collect.timer
        systemctl daemon-reload >/dev/null 2>&1 || true
    fi
    # cron fallback entry
    if command -v crontab >/dev/null 2>&1; then
        crontab -l 2>/dev/null | grep -v 'll --collect' | crontab - 2>/dev/null || true
    fi
    if confirm "$L_CONFIRM_PURGE"; then
        rm -rf "$CONFIG_DIR" "$DATA_DIR"
    fi
    # Remove the ll command itself (this script is fully parsed by now).
    local self
    self="$(command -v ll 2>/dev/null || true)"
    [ -n "$self" ] && rm -f "$self"
    case "$0" in */ll) rm -f "$0" ;; esac
    echo "$L_UNINSTALL_DONE"
    exit 0
}

main_menu() {
    while true; do
        collect
        echo
        show_status
        echo
        echo "  1) $L_MENU_REFRESH"
        echo "  2) $L_MENU_SETTINGS"
        echo "  3) $L_MENU_DAILY"
        echo "  4) $L_MENU_RESET"
        echo "  5) $L_MENU_UPDATE"
        echo "  6) $L_MENU_UNINSTALL"
        echo "  0) $L_MENU_EXIT"
        printf '%s: ' "$L_CHOOSE"
        local c
        read -r c || return 0
        case "$c" in
            1) ;;
            2) settings_menu ;;
            3) daily_details ;;
            4) reset_data ;;
            5) update_script ;;
            6) uninstall ;;
            0|q|Q) return 0 ;;
            *) echo "$L_INVALID" ;;
        esac
    done
}

usage() {
    cat <<EOF
lltj $VERSION - VPS traffic statistics / VPS 流量统计

Usage:
  ll              open menu / 打开菜单
  ll --status     print status once / 只显示状态
  ll --collect    sample counters once (timer/cron) / 采样一次
  ll --update     update script from GitHub / 从 GitHub 更新脚本
  ll --version    show version / 显示版本
  ll --help       show this help / 显示帮助

Config: $CONFIG_FILE
Data:   $DAILY_FILE
EOF
}

main() {
    load_config
    load_lang
    case "${1:-}" in
        ""|menu)
            [ -f "$CONFIG_FILE" ] || save_config
            main_menu
            ;;
        --status|status)
            collect
            show_status
            ;;
        --collect|collect)
            collect
            ;;
        --update|update)
            update_script
            ;;
        --version|-v)
            echo "lltj $VERSION"
            ;;
        --help|-h|help)
            usage
            ;;
        *)
            usage >&2
            return 1
            ;;
    esac
}

main "$@"
