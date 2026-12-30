#!/bin/bash
# 拍图。应用自己调整窗口、只拍自己的窗口;不联网,也不碰用户的密钥和记忆。
#   ./build.sh --debug && tools/screenshots.sh <输出目录> [en|zh] < 清单      清单写法见 Sources/GenUI/Snapshot.swift
set -euo pipefail
mkdir -p "$1"
folder=$(cd "$1" && pwd) log=$(mktemp)
language=en; if [[ "${2:-en}" == zh ]]; then language=zh-Hans; fi
# 用 open 启动,窗口才会到最前面,玻璃才是平时看到的样子。
open -n -W --stdout "$log" --stderr "$log" --env "GENUI_SHOTS_DIR=$folder" --env "GENUI_SHOTS=$(cat)" \
  "$(cd "$(dirname "$0")/.." && pwd)/dist/GenUI Debug.app" --args -AppleLanguages "($language)"
grep -E '^(ok|failed)' "$log"
rm -f "$log"
