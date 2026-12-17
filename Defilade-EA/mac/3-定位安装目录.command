#!/bin/bash
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
root="$HOME/Library/Application Support/Defilade Community/EA.3.8"
[[ -d "$root" ]] || { echo "未找到 EA.3.8 的安装目录。"; exit 1; }
echo "已在访达选中 EA.3.8。要卸载，请先退出游戏，再将选中的整个文件夹移到废纸篓。"
open -R "$root"
