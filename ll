#!/usr/bin/env bash
# lltj compatibility shim.
#
# Before v1.3.0 the command was named `ll`, which collides with the common
# shell alias ll='ls -la'. The command is now `lltj`. This shim exists so
# that old installations updating via the menu, and old systemd timers /
# cron entries calling `ll --collect`, migrate smoothly: it forwards to
# `lltj`, installing it first if needed.
VERSION="1.3.0"

SELF_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"

if [ -x "$SELF_DIR/lltj" ]; then
    exec "$SELF_DIR/lltj" "$@"
fi
if command -v lltj >/dev/null 2>&1; then
    exec lltj "$@"
fi

# lltj not installed yet (e.g. just updated from a pre-1.3.0 version):
# run the installer, then forward.
REPO="${LLTJ_REPO:-miuni/lltj}"
BRANCH="${LLTJ_BRANCH:-main}"
TOKEN="${LLTJ_TOKEN:-${GITHUB_TOKEN:-}}"
echo "lltj: command renamed from 'll' to 'lltj', installing..." >&2
if [ -n "$TOKEN" ]; then
    curl -fsSL -H "Authorization: Bearer $TOKEN" \
        -H "Accept: application/vnd.github.raw" \
        "https://api.github.com/repos/$REPO/contents/install.sh?ref=$BRANCH" \
        | LLTJ_NO_OPEN=1 bash
else
    curl -fsSL "https://raw.githubusercontent.com/$REPO/$BRANCH/install.sh" \
        | LLTJ_NO_OPEN=1 bash
fi

if [ -x "$SELF_DIR/lltj" ]; then
    exec "$SELF_DIR/lltj" "$@"
fi
if command -v lltj >/dev/null 2>&1; then
    exec lltj "$@"
fi
echo "lltj: installation failed. Run: curl -fsSL https://raw.githubusercontent.com/$REPO/$BRANCH/install.sh | bash" >&2
exit 1
