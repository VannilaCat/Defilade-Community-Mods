# Defilade mod「备战时间」安装 / 卸载（作者：香草的萌物主 space.bilibili.com/184383277）
# 用法：powershell -ExecutionPolicy Bypass -File mod-tools.ps1 install|uninstall [-GameDir 目录] [-NoPause]
#
# 安装：往游戏目录放 avrt.dll（mod 加载器，与汉化共用同一个）和 mods\ai_grace 文件夹。
# 不修改、不替换任何 Steam 文件；Steam 更新和“验证文件完整性”都不会影响 mod。
param(
    [Parameter(Position = 0)][ValidateSet('install', 'uninstall')][string]$Action = 'install',
    [string]$GameDir = '',
    [switch]$NoPause
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

$Here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$Payload = Join-Path $Here 'game'
$ModName = 'ai_grace'

function Say($msg, $color = 'Gray') { Write-Host $msg -ForegroundColor $color }
function Pause-End { if (-not $NoPause) { Say ''; Read-Host '按回车键退出' | Out-Null } }

trap {
    Say "出错：$($_.Exception.Message)" Red
    Say '如提示“拒绝访问”，请右键以管理员身份运行；并确认游戏已退出。' Yellow
    Pause-End
    exit 1
}

function Test-GameDir($d) {
    return $d -and (Test-Path -LiteralPath (Join-Path $d 'Defilade.exe')) -and (Test-Path -LiteralPath (Join-Path $d 'Defilade.pck'))
}

function Find-GameDir {
    if ($GameDir) {
        if (Test-GameDir $GameDir) { return (Resolve-Path -LiteralPath $GameDir).Path }
        throw '指定目录里找不到 Defilade.exe 和 Defilade.pck。'
    }
    foreach ($d in @($Here, (Split-Path -Parent $Here))) { if (Test-GameDir $d) { return $d } }
    $steam = $null
    foreach ($k in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam')) {
        try {
            $p = Get-ItemProperty $k -ErrorAction Stop
            if ($p.SteamPath) { $steam = $p.SteamPath } elseif ($p.InstallPath) { $steam = $p.InstallPath }
        } catch {}
        if ($steam) { break }
    }
    if ($steam) {
        $libs = @($steam)
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) {
            foreach ($m in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')) {
                $libs += $m.Groups[1].Value -replace '\\\\', '\'
            }
        }
        foreach ($l in $libs) {
            $d = Join-Path $l 'steamapps\common\Defilade Demo'
            if (Test-GameDir $d) { return $d }
        }
    }
    return $null
}

# 我们的 avrt.dll 带有标记字符串；不是我们的（例如别的模组放的）就不动它
function Test-OurAvrt($path) {
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -gt 4MB) { return $false }
    return [Text.Encoding]::ASCII.GetString($bytes).Contains('DefiladeZhCn')
}
function Test-ModLoader($path) {
    if (-not (Test-OurAvrt $path)) { return $false }
    return [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($path)).Contains('autoload/Mod')
}

$dir = Find-GameDir
if (-not $dir) {
    Say '找不到 Defilade Demo 的安装目录。' Red
    Say '请把本 mod 包文件夹放进游戏目录（与 Defilade.exe 同级）后再运行，或用 -GameDir 指定游戏目录。' Yellow
    Pause-End; exit 1
}
Say "游戏目录：$dir" Cyan
if (Get-Process -Name 'Defilade' -ErrorAction SilentlyContinue) {
    Say '游戏正在运行，请先退出游戏再操作。' Red
    Pause-End; exit 1
}
$avrt   = Join-Path $dir 'avrt.dll'
$mods   = Join-Path $dir 'mods'
$modDir = Join-Path $dir "mods\$ModName"
$cfg    = Join-Path $modDir 'mod.cfg'
$source = Join-Path $Payload "mods\$ModName"

foreach ($path in @($mods, $modDir, (Join-Path $modDir 'avrt_src'))) {
    $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    if ($item -and (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
        throw "MOD 目录不受支持：$path"
    }
}

switch ($Action) {
'install' {
    foreach ($name in @('main.gd', 'skirmish_tools.gd', 'unit_protection.gd', 'reinforcements.gd', 'mod.cfg')) {
        if (-not (Test-Path -LiteralPath (Join-Path $source $name) -PathType Leaf)) { throw "请完整解压，缺少 $name" }
    }
    if ((Test-Path -LiteralPath $avrt) -and -not (Test-OurAvrt $avrt)) {
        Say '游戏目录里已有一个不属于本汉化 / mod 的 avrt.dll（可能来自其他模组），为避免冲突，安装已停止。' Red
        Pause-End; exit 1
    }
    # 汉化包里的旧版 avrt.dll 不能加载 mod：换成新版（新版同样加载汉化）
    if (-not (Test-ModLoader $avrt)) {
        Copy-Item -LiteralPath (Join-Path $Payload 'avrt.dll') -Destination $avrt -Force
        Say '已安装 mod 加载器 avrt.dll（同时兼容汉化）' Gray
    }
    $keep = $null
    if (Test-Path -LiteralPath $cfg) { $keep = [IO.File]::ReadAllText($cfg) }
    New-Item -ItemType Directory -Force -Path $mods | Out-Null
    Copy-Item -LiteralPath $source -Destination $mods -Recurse -Force
    if ($keep) { [IO.File]::WriteAllText($cfg, $keep); Say '已保留原来的 mod 设置' Gray }
    Say ''
    Say '单人修改器已安装。在 Steam 启动游戏后按 F8。' Green
    Say '游戏里按 F8 打开设置面板，也可以直接编辑 mods\ai_grace\mod.cfg。' Gray
    Say '作者：香草的萌物主  space.bilibili.com/184383277  欢迎关注！' Cyan
}
'uninstall' {
    foreach ($name in @('main.gd', 'skirmish_tools.gd', 'unit_protection.gd', 'reinforcements.gd', 'mod.cfg', '说明.txt', 'avrt_src\avrt.def', 'avrt_src\zh_avrt.c')) {
        $path = Join-Path $modDir $name
        if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force }
    }
    foreach ($path in @((Join-Path $modDir 'avrt_src'), $modDir, $mods)) {
        if ((Test-Path -LiteralPath $path -PathType Container) -and -not (Get-ChildItem -LiteralPath $path -Force)) {
            Remove-Item -LiteralPath $path -Force
        }
    }
    # 没有汉化、也没有别的 mod 时，加载器也一并删除
    if ((Test-OurAvrt $avrt) -and -not (Test-Path -LiteralPath (Join-Path $dir 'Defilade-zh-CN')) -and -not (Test-Path -LiteralPath $mods)) {
        Remove-Item -LiteralPath $avrt -Force
        Say '已删除 mod 加载器 avrt.dll' Gray
    }
    Say '单人修改器已卸载。' Green
}
}
Pause-End
