# Defilade Demo 简体中文汉化 —— 安装 / 卸载 / 切换语言 / 启动
# 用法：powershell -ExecutionPolicy Bypass -File zh-tools.ps1 install|uninstall|toggle|launch [-GameDir 目录] [-NoPause]
#
# 工作方式（Steam 直启）：往游戏目录放 avrt.dll、icudt_godot.dat 和 Defilade-zh-CN 文件夹。
# Steam 点“开始游戏”启动的仍是原版 Defilade.exe 和原版 Defilade.pck；avrt.dll（系统同名库的转发代理）
# 在引擎加载插件时注册汉化入口，汉化在运行时加载。不修改、不替换任何 Steam 文件，
# Steam 更新和“验证文件完整性”都不会影响汉化；游戏小更新后汉化自动按文件复用，无需重装。
# 也可以不运行本脚本，直接把汉化包 game 文件夹里的内容复制到游戏目录（X-Mod 一键汉化即如此）。
param(
    [Parameter(Position = 0)][ValidateSet('install', 'uninstall', 'toggle', 'launch')][string]$Action = 'install',
    [string]$GameDir = '',
    [switch]$NoPause,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

$Here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$Payload = Join-Path $Here 'game'
$AppId   = '5592220'
$Quiet   = $Action -eq 'launch'
# 本汉化放进游戏目录的文件
$OurItems = @('avrt.dll', 'icudt_godot.dat', 'Defilade-zh-CN')
# 旧版汉化（v0.1.208～0.1.210 早期）留下的文件：启动配置、Defilade_zh.exe 等
$OldItems = @('project.binary', '.godot\extension_list.cfg', '.godot\global_script_class_cache.cfg', '.godot\uid_cache.bin',
    'addons\godotsteam\godotsteam.gdextension', 'addons\sentry\sentry.gdextension', 'Defilade_zh.exe')
$OldDirs  = @('.godot', 'addons\godotsteam', 'addons\sentry', 'addons')   # 清空后才删除
$OldLink  = 'Defilade 中文版.lnk'

function Say($msg, $color = 'Gray') { if (-not $Quiet) { Write-Host $msg -ForegroundColor $color } }
function Pause-End { if (-not $NoPause -and -not $Quiet) { Say ''; Read-Host '按回车键退出' | Out-Null } }
function Show-Box($msg) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [System.Windows.Forms.MessageBox]::Show($msg, 'Defilade 汉化') | Out-Null
    } catch {}
}

trap {
    if ($Quiet) { Show-Box "汉化工具出错：$($_.Exception.Message)" }
    Say "出错：$($_.Exception.Message)" Red
    Say '如提示“拒绝访问”，请右键“安装汉化.bat”→“以管理员身份运行”；并确认游戏已退出。' Yellow
    Pause-End
    exit 1
}

function Test-GameDir($d) {
    return $d -and (Test-Path -LiteralPath (Join-Path $d 'Defilade.exe')) -and
        ((Test-Path -LiteralPath (Join-Path $d 'Defilade.pck')) -or (Test-Path -LiteralPath (Join-Path $d 'Defilade.original.pck')))
}

function Find-GameDir {
    if (Test-GameDir $GameDir) { return (Resolve-Path -LiteralPath $GameDir).Path }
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

$dir = Find-GameDir
if (-not $dir) {
    if ($Quiet) { Show-Box '找不到 Defilade Demo 的安装目录。' }
    Say '找不到 Defilade Demo 的安装目录。' Red
    Say '请把本汉化包文件夹放进游戏目录（与 Defilade.exe 同级）后再运行，或用 -GameDir 指定游戏目录。' Yellow
    Pause-End; exit 1
}
Say "游戏目录：$dir" Cyan
$pck  = Join-Path $dir 'Defilade.pck'
$orig = Join-Path $dir 'Defilade.original.pck'
$cfg  = Join-Path $dir 'Defilade-zh-CN\settings.cfg'
$exe  = Join-Path $dir 'Defilade.exe'

if ($Action -ne 'toggle' -and $Action -ne 'launch' -and
        (Get-Process -Name 'Defilade', 'Defilade_zh' -ErrorAction SilentlyContinue)) {
    Say '游戏正在运行，请先退出游戏再操作。' Red
    Pause-End; exit 1
}

# 清理旧版汉化：v0.1.207 及之前把 Defilade.pck 改名为 Defilade.original.pck；
# 0.1.210 的一个测试版把 Defilade.exe 换成了启动器（原版备份为 Defilade.steam-original.exe）
function Remove-OldInstall {
    if (Test-Path -LiteralPath $orig) {
        if (Test-Path -LiteralPath $pck) { Remove-Item -LiteralPath $orig -Force; Say '已删除旧版汉化留下的过期资源包 Defilade.original.pck' Gray }
        else { Rename-Item -LiteralPath $orig 'Defilade.pck'; Say '已将 Defilade.original.pck 还原为 Defilade.pck' Gray }
    }
    $backup = Join-Path $dir 'Defilade.steam-original.exe'
    if (Test-Path -LiteralPath $backup) {
        if ((Get-Item -LiteralPath $exe).Length -lt 1MB -and (Get-Item -LiteralPath $backup).Length -gt 10MB) {
            Copy-Item -LiteralPath $backup $exe -Force
            Say '已把 Defilade.exe 还原为 Steam 原版程序' Gray
        }
        Remove-Item -LiteralPath $backup -Force
    }
    foreach ($i in $OldItems) {
        $t = Join-Path $dir $i
        if (Test-Path -LiteralPath $t) { Remove-Item -LiteralPath $t -Force }
    }
    foreach ($i in $OldDirs) {
        $t = Join-Path $dir $i
        if ((Test-Path -LiteralPath $t) -and -not (Get-ChildItem -LiteralPath $t -Force)) { Remove-Item -LiteralPath $t -Force }
    }
    foreach ($i in @('state.cfg', 'extractor', 'steam-launcher.exe', 'SteamLauncher.cs', 'boot_cover.png')) {
        $t = Join-Path $dir "Defilade-zh-CN\$i"
        if (Test-Path -LiteralPath $t) { Remove-Item -LiteralPath $t -Recurse -Force }
    }
    $l = Join-Path ([Environment]::GetFolderPath('Desktop')) $OldLink
    if (Test-Path -LiteralPath $l) { Remove-Item -LiteralPath $l -Force }
    $work = Join-Path $env:LOCALAPPDATA 'Defilade-zh-CN'
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

switch ($Action) {
'install' {
    if (-not (Test-Path -LiteralPath (Join-Path $Payload 'avrt.dll'))) { Say '汉化包不完整：缺少 game\avrt.dll。' Red; Pause-End; exit 1 }
    $avrt = Join-Path $dir 'avrt.dll'
    if ((Test-Path -LiteralPath $avrt) -and -not (Test-OurAvrt $avrt)) {
        $bakDir = Join-Path $dir ('.defilade-thirdparty-backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
        [IO.Directory]::CreateDirectory($bakDir) | Out-Null
        Move-Item -LiteralPath $avrt -Destination (Join-Path $bakDir 'avrt.dll') -Force
        Say "检测到第三方加载器 avrt.dll，已自动备份至 $bakDir 并替换为本汉化加载器。" Yellow
    }
    Remove-OldInstall
    if (-not (Test-Path -LiteralPath $pck)) {
        Say '游戏目录里没有 Defilade.pck，请先在 Steam 验证游戏文件完整性。' Red
        Pause-End; exit 1
    }
    $keep = $null
    if (Test-Path -LiteralPath $cfg) { $keep = [IO.File]::ReadAllText($cfg) }
    Copy-Item (Join-Path $Payload '*') $dir -Recurse -Force
    try {
        Unblock-File -LiteralPath $avrt -ErrorAction SilentlyContinue
        Get-ChildItem -LiteralPath (Join-Path $dir 'Defilade-zh-CN') -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
    } catch {}
    if ($keep) {
        $keep = $keep -replace '(?m)^original_pck=[^\r\n]*\r?\n?', ''
        if ($keep -notmatch '(?m)^\s*tutorial_overlays\s*=') {
            $keep = $keep -replace '(?m)^\[zh\][ \t]*\r?$', ('[zh]' + [Environment]::NewLine + 'tutorial_overlays=true')
        }
        [IO.File]::WriteAllText($cfg, $keep)
    }
    Say ''
    Say '汉化安装完成！直接在 Steam 点“开始游戏”即可进入中文版。' Green
    Say 'Steam 更新、验证文件后都不需要重装；如需切换回英文，运行“切换中英文.bat”。' Gray
}
'launch' {
    Start-Process "steam://rungameid/$AppId"
}
'uninstall' {
    Remove-OldInstall
    foreach ($i in $OurItems) {
        $t = Join-Path $dir $i
        if ($i -eq 'avrt.dll' -and -not (Test-OurAvrt $t)) { continue }
        # 装了 mod（mods 文件夹）时保留 avrt.dll：它同时是 mod 加载器
        if ($i -eq 'avrt.dll' -and (Test-Path -LiteralPath (Join-Path $dir 'mods'))) { Say '检测到 mods 文件夹，保留 mod 加载器 avrt.dll' Gray; continue }
        if (Test-Path -LiteralPath $t) { Remove-Item -LiteralPath $t -Recurse -Force }
    }
    Say '汉化已卸载，游戏已恢复为原版。' Green
}
'toggle' {
    if (-not (Test-Path -LiteralPath $cfg)) { Say '尚未安装汉化。' Red; Pause-End; exit 1 }
    $text = [IO.File]::ReadAllText($cfg)
    if ($text -match '(?m)^[ \t]*enabled[ \t]*=[ \t]*false') {
        $text = $text -replace '(?m)^[ \t]*enabled[ \t]*=[ \t]*false', 'enabled=true'
        $msg = '已切换为：简体中文（下次启动生效）'
    } else {
        if ($text -match '(?m)^[ \t]*enabled[ \t]*=') {
            $text = $text -replace '(?m)^[ \t]*enabled[ \t]*=[^\r\n]*', 'enabled=false'
        } else {
            $text = $text.TrimEnd() + "`r`nenabled=false`r`n"
        }
        $msg = '已切换为：English 原版英文（下次启动生效）'
    }
    [IO.File]::WriteAllText($cfg, $text)
    Say $msg Green
}
}
Pause-End
