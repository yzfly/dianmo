#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cc -Wall -Wextra -Werror -Imobile/shared linux/tests/native-voice.c \
    $(pkg-config --cflags --libs gtk+-3.0 atspi-2) -o "$tmp/voice"
(cd "$tmp" && ./voice)
