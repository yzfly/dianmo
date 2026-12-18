#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
dpkg-deb -x "${1:?Pass the trusted legacy standalone DEB}" "$tmp"
old=$tmp/usr/libexec/dianmo-app
cmp "$old/dict.bin" "${DIANMO_CACHE:-target/dianmo-cache}/dict.bin"
cc -std=c11 -O3 -Wall -Wextra -Werror -Imobile/shared linux/bench/compose.c \
    mobile/shared/keyboard.c -ldl -o "$tmp/compose"
"$tmp/compose" "$old/core.so" "$old/dict.bin"
