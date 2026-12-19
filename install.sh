#!/usr/bin/env bash
# lltj one-click installer / 一键安装脚本
#
# From a cloned repo:        bash install.sh
# One-liner (public repo):   curl -fsSL https://raw.githubusercontent.com/<owner>/lltj/main/install.sh | bash
# One-liner (private repo):  export GITHUB_TOKEN=<token>
#                            curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" \
#                              -H "Accept: application/vnd.github.raw" \
#                              https://api.github.com/repos/<owner>/lltj/contents/install.sh | bash
#
# Env overrides:
#   LLTJ_REPO    owner/repo to download from (default: miuni/lltj)
#   LLTJ_BRANCH  branch (default: main)
#   GITHUB_TOKEN / LLTJ_TOKEN  token for private repos

set -eu

REPO="${LLTJ_REPO:-miuni/lltj}"
BRANCH="${LLTJ_BRANCH:-main}"
TOKEN="${LLTJ_TOKEN:-${GITHUB_TOKEN:-}}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || echo .)"

if [ "$(id -u)" = "0" ]; then
    BIN_DIR="/usr/local/bin"
    CONFIG_DIR="/etc/lltj"
    DATA_DIR="/var/lib/lltj"
else
    BIN_DIR="$HOME/.local/bin"
    CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/lltj"
    DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/lltj"
fi

echo "==> Installing lltj (VPS traffic statistics)..."
mkdir -p "$BIN_DIR" "$CONFIG_DIR" "$DATA_DIR"

# ------------------------------------------------------------- get `ll` ----
if [ -f "$SCRIPT_DIR/ll" ]; then
    echo "==> Using local ./ll"
    cp "$SCRIPT_DIR/ll" "$BIN_DIR/ll"
else
    echo "==> Downloading ll from $REPO@$BRANCH"
    if [ -n "$TOKEN" ]; then
        curl -fsSL \
            -H "Authorization: Bearer $TOKEN" \
            -H "Accept: application/vnd.github.raw" \
            "https://api.github.com/repos/$REPO/contents/ll?ref=$BRANCH" \
            -o "$BIN_DIR/ll"
    else
        curl -fsSL \
            "https://raw.githubusercontent.com/$REPO/$BRANCH/ll" \
            -o "$BIN_DIR/ll"
    fi
fi
chmod +x "$BIN_DIR/ll"

# ------------------------------------------- per-minute sampling job -------
install_systemd_timer() {
    cat > /etc/systemd/system/lltj-collect.service <<EOF
[Unit]
Description=lltj traffic counter sampling

[Service]
Type=oneshot
ExecStart=$BIN_DIR/ll --collect
EOF
    cat > /etc/systemd/system/lltj-collect.timer <<'EOF'
[Unit]
Description=Sample VPS traffic counters every minute

[Timer]
OnBootSec=1min
OnUnitActiveSec=1min
AccuracySec=10s

[Install]
WantedBy=timers.target
EOF
    systemctl daemon-reload
    systemctl enable --now lltj-collect.timer >/dev/null
    echo "==> systemd timer enabled (samples every minute)"
}

install_cron() {
    local line="* * * * * $BIN_DIR/ll --collect >/dev/null 2>&1"
    if crontab -l 2>/dev/null | grep -Fq 'll --collect'; then
        echo "==> cron entry already present"
    else
        (crontab -l 2>/dev/null; echo "$line") | crontab -
        echo "==> cron entry added (samples every minute)"
    fi
}

if [ "$(id -u)" = "0" ] && command -v systemctl >/dev/null 2>&1 \
   && [ -d /run/systemd/system ]; then
    install_systemd_timer
elif command -v crontab >/dev/null 2>&1; then
    install_cron
else
    echo "!! No systemd or cron found. Traffic is then only sampled when you"
    echo "!! run ll / ll --status. Add a per-minute job manually:"
    echo "!!   * * * * * $BIN_DIR/ll --collect"
fi

# Baseline sample so counting starts now.
"$BIN_DIR/ll" --collect || true

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) echo "!! $BIN_DIR is not in your PATH. Add: export PATH=\"$BIN_DIR:\$PATH\"" ;;
esac

echo
echo "==> Done. Type  ll  to open the menu. / 安装完成，输入 ll 打开菜单。"

# Open the menu right away in an interactive terminal.
if [ -z "${LLTJ_NO_OPEN:-}" ] && [ -t 1 ] && [ -r /dev/tty ]; then
    "$BIN_DIR/ll" </dev/tty || true
fi
