#!/usr/bin/env bash
# lltj one-click installer / 一键安装脚本
#
# One-liner:                 curl -fsSL https://raw.githubusercontent.com/xiaoxiami556/lltj/main/install.sh | bash
# From a cloned repo:        bash install.sh
# (Private fork: set GITHUB_TOKEN and fetch install.sh via the GitHub API
#  contents endpoint with an Authorization header instead.)
#
# Env overrides:
#   LLTJ_REPO    owner/repo to download from (default: xiaoxiami556/lltj)
#   LLTJ_BRANCH  branch (default: main)
#   GITHUB_TOKEN / LLTJ_TOKEN  token, only needed for a private fork

set -eu

REPO="${LLTJ_REPO:-xiaoxiami556/lltj}"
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

# ------------------------------------------------------------- get `lltj` ----
if [ -f "$SCRIPT_DIR/lltj" ]; then
    echo "==> Using local ./lltj"
    cp "$SCRIPT_DIR/lltj" "$BIN_DIR/lltj"
else
    echo "==> Downloading lltj from $REPO@$BRANCH"
    if [ -n "$TOKEN" ]; then
        curl -fsSL \
            -H "Authorization: Bearer $TOKEN" \
            -H "Accept: application/vnd.github.raw" \
            "https://api.github.com/repos/$REPO/contents/lltj?ref=$BRANCH" \
            -o "$BIN_DIR/lltj"
    else
        curl -fsSL \
            "https://raw.githubusercontent.com/$REPO/$BRANCH/lltj" \
            -o "$BIN_DIR/lltj"
    fi
fi
chmod +x "$BIN_DIR/lltj"

# Migration from pre-1.3.0 (command was named ll, which collides with the
# common shell alias ll='ls -la'): remove our old binary if present.
if [ -f "$BIN_DIR/ll" ] && grep -q 'lltj' "$BIN_DIR/ll" 2>/dev/null; then
    rm -f "$BIN_DIR/ll" "$BIN_DIR/ll.bak"
    echo "==> Removed legacy ll command (renamed to lltj)"
fi

# ------------------------------------------- per-minute sampling job -------
install_systemd_timer() {
    cat > /etc/systemd/system/lltj-collect.service <<EOF
[Unit]
Description=lltj traffic counter sampling

[Service]
Type=oneshot
ExecStart=$BIN_DIR/lltj --collect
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
    # drop legacy pre-1.3.0 cron entry (command was named ll)
    if crontab -l 2>/dev/null | grep -Fq '/ll --collect'; then
        crontab -l 2>/dev/null | grep -v '/ll --collect' | crontab - || true
    fi
    local line="* * * * * $BIN_DIR/lltj --collect >/dev/null 2>&1"
    if crontab -l 2>/dev/null | grep -Fq 'lltj --collect'; then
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
    echo "!! run lltj / lltj --status. Add a per-minute job manually:"
    echo "!!   * * * * * $BIN_DIR/lltj --collect"
fi

# Baseline sample so counting starts now.
"$BIN_DIR/lltj" --collect || true

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) echo "!! $BIN_DIR is not in your PATH. Add: export PATH=\"$BIN_DIR:\$PATH\"" ;;
esac

echo
echo "==> Done. Type  lltj  to open the menu. / 安装完成，输入 lltj 打开菜单。"

# Open the menu right away in an interactive terminal.
if [ -z "${LLTJ_NO_OPEN:-}" ] && [ -t 1 ] && [ -r /dev/tty ]; then
    "$BIN_DIR/lltj" </dev/tty || true
fi
