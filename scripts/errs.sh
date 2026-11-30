#!/bin/sh
# Derleme hatalarını tekilleştirip gösterir.
cd "$(dirname "$0")/.." && swift build 2>&1 | grep -E "^/.*: error:" | sed "s|$PWD/||" | sort -u | head -${1:-60}
