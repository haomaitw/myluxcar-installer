#!/bin/bash
cd "$(dirname "$0")" && bash tools/install-mac.sh restore
echo; read -r -p "按 Enter 關閉視窗" _
