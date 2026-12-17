#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
root="$HOME/Library/Application Support/Defilade Community/EA.3.8"
app="$root/Defilade Community.app"
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ -f "$root/community.version" && -f "$root/steam-source.txt" && -x "$app/Contents/MacOS/Defilade" ]] || fail "未找到完整安装，请先运行 1-安装.command。"
[[ "$(cat "$root/community.version")" == Defilade-EA.3.1-27426062 ]] || fail "请使用与整合包版本匹配的启动器。"
if pgrep -x Defilade >/dev/null; then fail "游戏已经启动，请先退出。"; fi
if ! pgrep -x steam_osx >/dev/null && ! pgrep -x Steam >/dev/null; then fail "请先在 Mac 版 Steam 登录拥有 Defilade 的账号。"; fi
IFS= read -r src < "$root/steam-source.txt"
bin="$src/MacOS/Defilade"
pack="$src/Resources/Defilade.pck"
[[ -x "$bin" && -f "$pack" ]] || fail "找不到原版游戏，请检查 Steam 库路径。"
[[ -f "$root/steam-engine.sha256" && "$(shasum -a 256 "$bin" | cut -d' ' -f1)" == "$(cat "$root/steam-engine.sha256")" ]] || fail "Steam 原版主程序有变化，请重新安装匹配的整合包。"
cmp -s "$pack" "$app/Contents/Resources/Defilade.pck" || fail "Steam 游戏资源已更新。请用 3-定位安装目录.command 找到旧目录，将其改名保留，再运行 1-安装.command 自动检查兼容性。"
[[ -f "$root/mods/defilade_lan/main.gd" && -f "$root/mods/community_zh/main.gd" ]] || fail "缺少模组文件，请重新安装。"
codesign --verify "$app" || fail "社区副本签名校验失败，请重新安装。"
echo "正在启动 EA.3.8 社区版。请保持 Steam 在线，主菜单按 F10 或 Fn + F10。"
open --env SteamAppId=5246700 "$app" || fail "启动失败，请查看 macOS 提示和随包说明。"
