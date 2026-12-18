#!/usr/bin/env bash
# Lightweight host tests, no SDK required.
set -euo pipefail
cd "$(dirname "$0")/.."
cache=${DIANMO_CACHE:-"$PWD/target/dianmo-cache"}
python3 mobile/shared/lexicon.py "$cache/dict.bin"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror mobile/shared/{keyboard,test}.c -o "$cache/keyboard-test"
"$cache/keyboard-test" "$cache/dict.bin"
