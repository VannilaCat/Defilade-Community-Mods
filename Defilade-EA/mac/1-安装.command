#!/bin/bash
# macOS 12 or later, Bash 3.2. Build only in a new, user-owned directory.
set -euo pipefail
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd -P "$(dirname "$0")"
kit="$PWD"
parent="$HOME/Library/Application Support/Defilade Community"
target="$parent/EA.3.8"
appname="Defilade Community.app"
lib=libsentry.macos.release.dylib
stage=''
fail() { printf '\n安装未完成。%s\n' "$*" >&2; exit 1; }
cleanup() {
    if [[ -n "$stage" && "$stage" == "$parent"/.install.???????? && -d "$stage" && ! -L "$stage" ]]; then
        rm -rf -- "$stage"
    fi
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
trap 'echo "安装中断，请检查磁盘空间、文件权限和上方的错误信息。" >&2' ERR
[[ "$(uname -s)" == Darwin && "$(sysctl -n hw.optional.arm64 2>/dev/null)" == 1 ]] || fail "仅适用于 Apple 芯片的 Mac。"
major="$(sw_vers -productVersion | cut -d. -f1)"
[[ "$major" -ge 12 ]] || fail "需要 macOS 12 或更高版本。"
[[ "$EUID" -ne 0 ]] || fail "请用当前普通用户安装。"
if pgrep -x Defilade >/dev/null; then fail "请先退出游戏。"; fi
[[ ! -L "$parent" ]] || fail "安装目录不能是符号链接。"
if [[ -e "$target" || -L "$target" ]]; then
    fail "已存在 EA.3.8，未覆盖任何文件。请用 2-启动.command，重装前请先移走旧目录。"
fi
game="${1:-$HOME/Library/Application Support/Steam/steamapps/common/Defilade/Defilade.app}"
if [[ -d "$game/Defilade.app" ]]; then game="$game/Defilade.app"; fi
if [[ ! -f "$game/Contents/MacOS/Defilade" ]]; then
    echo "请在选择窗口中找到 Steam 安装的 Defilade 应用。"
    game="$(osascript -e 'POSIX path of (choose file of type {"com.apple.application-bundle"} with prompt "选择原版 Defilade 应用（Steam 库内）")')" || fail "已取消选择。"
fi
[[ -d "$game/Contents" ]] || fail "没有找到原版应用。"
src="$(cd -P "$game/Contents" && pwd -P)"
[[ "$src" != "$parent/"* ]] || fail "请选择 Steam 的原始安装。"
printf '正在核对原版 v0.1.247 和整合包，资源约 6 GB，请稍候。\n'
[[ -f "data/manifest.sha256" && -f "data/game.sha256" ]] || fail "缺少文件清单，请完整解压。"
[[ "$(shasum -a 256 data/manifest.sha256 | cut -d' ' -f1)" == "54716422aa32d7741263356f389547ec0cfc2cd6011549597ec27de3cfa2793b" ]] || fail "整合包清单不符。"
(cd data && shasum -a 256 -c manifest.sha256 >/dev/null) || fail "整合包不完整，请重新解压。"
echo "正在逐项检查 Mac 原版程序和运行库。"
bin="$src/MacOS/Defilade"
[[ -f "$bin" && -x "$bin" && ! -L "$bin" ]] || fail "缺少 Steam 原版主程序。"
[[ "$(head -c 63384112 "$bin" | shasum -a 256 | cut -d' ' -f1)" == "deba06bd772535d7deb47adfa90d39aba08248cc48400e41ed6e44c6a2f7e8fa" ]] || fail "Mac 主程序已改变，请使用匹配的整合包。"
codesign --verify --strict "$game" || fail "原版应用签名或资源校验失败，请在 Steam 验证游戏文件。"
engine_hash="$(shasum -a 256 "$bin" | cut -d' ' -f1)"
if ! (cd "$src" && grep -v '  Resources/Defilade.pck$' "$kit/data/game.sha256" | shasum -a 256 -c -); then
    version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$src/Info.plist" 2>/dev/null || true)"
    fail "原版文件未通过校验。当前版本 ${version:-未知}，本包适配 v0.1.247。请用 Steam 验证游戏文件完整性。若仍失败，请反馈版本号及上方标有 FAILED 的文件名。"
fi
mkdir -p "$parent"
stage="$(mktemp -d "$parent/.install.XXXXXXXX")"
app="$stage/$appname"
dst="$app/Contents"
mkdir -p "$dst/MacOS" "$dst/Resources" "$dst/Frameworks"
echo "正在创建独立应用。原版文件保持不变。"
cp "$bin" "$dst/MacOS/Defilade"
[[ "$(shasum -a 256 "$dst/MacOS/Defilade" | cut -d' ' -f1)" == "$engine_hash" ]] || fail "复制期间 Steam 主程序发生了变化。"
printf '%s\n' "$engine_hash" > "$stage/steam-engine.sha256"
while IFS= read -r line; do
    path="${line:66}"
    [[ -f "$src/$path" && ! -L "$src/$path" ]] || fail "原版文件异常。"
    cp "$src/$path" "$dst/$path"
done < data/game.sha256
chmod u+x "$dst/MacOS/Defilade"
while IFS= read -r line; do
    path="${line:66}"
    case "$path" in
        game.sha256) continue ;;
        "$lib") dest="$dst/Frameworks/$lib" ;;
        mods/*|Defilade-zh-CN/*|community.version) dest="$stage/$path" ;;
        *) fail "清单包含未识别文件。" ;;
    esac
    [[ -f "data/$path" && ! -L "data/$path" ]] || fail "整合包文件异常。"
    mkdir -p "$(dirname "$dest")"
    cp "data/$path" "$dest"
done < data/manifest.sha256
printf '%s\n' "$src" > "$stage/steam-source.txt"
chmod u+w "$dst/Info.plist" "$dst/MacOS/Defilade" "$dst/Frameworks/$lib"
chmod u+x "$dst/Frameworks/$lib"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier org.defiladecommunity.ea38' "$dst/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName Defilade Community' "$dst/Info.plist"
echo "正在为独立社区副本创建并验证本地签名。"
codesign --force --sign - --timestamp=none "$dst/Frameworks/$lib"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app" || fail "社区副本签名检查失败。"
if ! (cd "$dst" && grep '  Resources/Defilade.pck$' "$kit/data/game.sha256" | shasum -a 256 -c - >/dev/null 2>&1); then
    echo "资源包有更新，正在检查小版本兼容性。"
    mv "$stage/mods" "$stage/saved-mods"
    mkdir -p "$stage/mods/community_zh" "$stage/profile"
    cp "$stage/saved-mods/community_zh/compatibility.gd" "$stage/mods/community_zh/main.gd"
    mode=ZH
    if [[ -f "$stage/saved-mods/defilade_lan/main.gd" ]]; then
        mode=Full
        for path in defilade_lan/native_overlay.json defilade_lan/network_files.json direct_range/weapon_balance.json; do
            mkdir -p "$stage/mods/${path%/*}"
            cp "$stage/saved-mods/$path" "$stage/mods/$path"
        done
    fi
    HOME="$stage/profile" SteamAppId=5246700 DEFILADE_COMPAT_CHECK="$mode" "$dst/MacOS/Defilade" \
        --headless --audio-driver Dummy --quit-after 1 --log-file "$stage/profile/check.log" >"$stage/profile/out.log" 2>&1 || fail "游戏未能完成兼容检查。"
    [[ -f "$stage/mods/compat-result.txt" ]] || fail "缺少兼容检查结果。"
    result="$(cat "$stage/mods/compat-result.txt")"
    [[ "$result" == "OK 0.1."* ]] || fail "$result"
    echo "自动兼容检查通过，游戏 ${result#OK }。"
    mv "$stage/mods" "$stage/profile/probe"
    mv "$stage/saved-mods" "$stage/mods"
    rm -rf -- "$stage/profile"
fi
[[ ! -e "$target" && ! -L "$target" ]] || fail "已有安装，已停止。"
mv "$stage" "$target"
stage=''
echo "安装成功。请登录 Mac 版 Steam，双击 2-启动.command 进入社区版。"
echo "原版仍可从 Steam 库直接启动。"
