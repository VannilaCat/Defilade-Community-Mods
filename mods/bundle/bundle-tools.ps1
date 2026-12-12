param(
    [Parameter(Position = 0)][ValidateSet('install', 'repair', 'diagnose', 'uninstall', 'toggle', 'safe-launch', 'opengl-launch', 'graphics-reset', 'graphics-restore', 'vulkan-light', 'vulkan-original', 'pause-loader', 'resume-loader')][string]$Action = 'install',
    [string]$GameDir = '',
    [switch]$ChooseGame,
    [switch]$English,
    [switch]$NoPause,
    [switch]$ElevatedRetry,
    [switch]$LocalizationOnly,
    [switch]$VehicleServiceOnly
)

$ErrorActionPreference = 'Stop'
$steamApp = '5592220'
$edition = if ($LocalizationOnly) { 'localization' } elseif ($VehicleServiceOnly) { 'vehicle-service' } else { 'bundle' }
$component = if ($LocalizationOnly) { 'Defilade-zh-CN/*' } elseif ($VehicleServiceOnly) { 'mods/vehicle_service/*' } else { '*' }
$componentName = if ($LocalizationOnly) { '简体中文汉化' } elseif ($VehicleServiceOnly) { '载具维护 MOD' } else { '整合包组件' }
$settings = @('Defilade-zh-CN/settings.cfg', 'mods/ai_grace/mod.cfg', 'mods/ready_strength/mod.cfg', 'mods/vehicle_service/mod.cfg',
    'mods/reliable_boarding/mod.cfg', 'mods/reliable_attack/mod.cfg', 'mods/aa_scud_intercept/mod.cfg', 'mods/base_buffer/mod.cfg',
    'mods/defilade_lan/mod.cfg', 'mods/vehicle_reverse/mod.cfg', 'mods/direct_range/mod.cfg', 'mods/direct_range/balance.cfg')
$changes = [ordered]@{}
$migrations = [Collections.Generic.List[object]]::new()
$folders = @{}

function Test-GameDirectory([string]$Path) {
    return $Path -and
        (Test-Path -LiteralPath (Join-Path $Path 'Defilade.exe') -PathType Leaf) -and
        ((Test-Path -LiteralPath (Join-Path $Path 'Defilade.pck') -PathType Leaf) -or
         (Test-Path -LiteralPath (Join-Path $Path 'Defilade.original.pck') -PathType Leaf))
}

function Move-ConflictFile([string]$Source, [string]$Destination) {
    Move-Item -LiteralPath $Source -Destination $Destination -ErrorAction Stop
    $migrations.Add(@{ source = $Source; destination = $Destination })
}

function Resolve-ThirdPartyConflicts([string]$GameDirectory) {
    $backupRoot = Join-Path $GameDirectory '.defilade-thirdparty-backup'
    $stamp = [Guid]::NewGuid().ToString('N')
    $backupDir = Join-Path $backupRoot $stamp
    $movedAny = $false

    $pck = Join-Path $GameDirectory 'Defilade.pck'
    $origPck = Join-Path $GameDirectory 'Defilade.original.pck'
    if (Test-Path -LiteralPath $origPck -PathType Leaf) {
        if (-not (Test-Path -LiteralPath $pck -PathType Leaf)) {
            Move-ConflictFile $origPck $pck
            Write-Host '检测到旧版汉化改名的 Defilade.original.pck，已自动还原为 Defilade.pck。' -ForegroundColor Yellow
        } else {
            [IO.Directory]::CreateDirectory($backupDir) | Out-Null
            Move-ConflictFile $origPck (Join-Path $backupDir 'Defilade.original.pck')
            $movedAny = $true
        }
    }

    # 若存在其他整合包/模组工坊留下的第三方加载器或冲突目录，先自动备份再覆盖，绝不卡死安装
    $avrtPath = Join-Path $GameDirectory 'avrt.dll'
    if ((Test-Path -LiteralPath $avrtPath -PathType Leaf) -and -not (Test-SharedLoader $avrtPath)) {
        [IO.Directory]::CreateDirectory($backupDir) | Out-Null
        Move-ConflictFile $avrtPath (Join-Path $backupDir 'avrt.dll')
        Write-Host '检测到第三方加载器 avrt.dll，已自动备份并切换为本整合包加载器。' -ForegroundColor Yellow
        $movedAny = $true
    }
    foreach ($conflict in @('version.dll', 'winmm.dll', 'dinput8.dll', 'project.binary',
            'mods\defilade_assist_lan', '.godot\extension_list.cfg',
            'addons\godotsteam\godotsteam.gdextension', 'addons\sentry\sentry.gdextension')) {
        $full = Join-Path $GameDirectory $conflict
        if (Test-Path -LiteralPath $full) {
            $dest = Join-Path $backupDir $conflict
            [IO.Directory]::CreateDirectory((Split-Path -Parent $dest)) | Out-Null
            Move-ConflictFile $full $dest
            Write-Host "已自动备份可能冲突的第三方/旧版文件：$conflict" -ForegroundColor Yellow
            $movedAny = $true
        }
    }
    if ($movedAny) {
        Write-Host "旧第三方文件已安全备份至：$backupDir" -ForegroundColor DarkYellow
    }
}

function Get-SteamRoots {
    $roots = foreach ($key in @('HKCU:\Software\Valve\Steam', 'HKCU:\Software\Valve\Steam\ActiveProcess',
            'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam')) {
        $entry = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if ($entry.SteamPath) { $entry.SteamPath }
        if ($entry.InstallPath) { $entry.InstallPath }
        if ($entry.SteamExe) { Split-Path -Parent $entry.SteamExe }
    }
    $roots = @($roots) + @(Get-Process -Name steam -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.Path) { Split-Path -Parent $_.Path }
    })
    foreach ($programs in @(${env:ProgramFiles(x86)}, $env:ProgramFiles, $env:ProgramW6432)) {
        if ($programs) { $roots += Join-Path $programs 'Steam' }
    }
    $roots | Where-Object { $_ } | ForEach-Object { $_.Replace('/', '\').TrimEnd('\') } | Select-Object -Unique
}

function Find-GameDirectory {
    if ($GameDir) {
        if ((Split-Path -Leaf $GameDir) -ieq 'Defilade.exe') { $GameDir = Split-Path -Parent $GameDir }
        if (Test-GameDirectory $GameDir) { return (Resolve-Path -LiteralPath $GameDir).Path }
        throw "指定目录里找不到 Defilade.exe 和 Defilade.pck。$GameDir"
    }
    if (-not $ChooseGame) {
        $detected = Find-SteamGameDirectory
        if ($detected) { return $detected }
    }
    if (-not $NoPause) {
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        try {
            $dialog.Title = '请选择游戏目录中的 Defilade.exe'
            $dialog.Filter = 'Defilade Demo (Defilade.exe)|Defilade.exe'
            $dialog.FileName = 'Defilade.exe'
            $dialog.CheckFileExists = $true
            if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {
                $chosen = Split-Path -Parent $dialog.FileName
                if (Test-GameDirectory $chosen) { return (Resolve-Path -LiteralPath $chosen).Path }
                throw "所选目录缺少 Defilade.pck。$chosen"
            }
            throw '已取消选择游戏目录。'
        } finally { $dialog.Dispose() }
    }
    throw '未找到 Defilade Demo 安装目录。'
}

function Find-SteamGameDirectory {
    foreach ($candidate in @($PSScriptRoot, (Split-Path -Parent $PSScriptRoot), $PWD.Path)) {
        if (Test-GameDirectory $candidate) { return (Resolve-Path -LiteralPath $candidate).Path }
    }
    foreach ($steam in Get-SteamRoots) {
        $libraries = @($steam)
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf -PathType Leaf) {
            try {
                foreach ($match in [regex]::Matches([IO.File]::ReadAllText($vdf), '"(?:path|\d+)"\s+"([A-Za-z]:[\\/][^"]+)"')) {
                    $libraries += $match.Groups[1].Value.Replace('\\', '\')
                }
            } catch {
                Write-Warning "无法读取 Steam 库清单 $vdf"
            }
        }
        foreach ($library in ($libraries | Select-Object -Unique)) {
            $steamApps = Join-Path $library 'steamapps'
            $manifest = Join-Path $steamApps "appmanifest_${steamApp}.acf"
            $common = Join-Path $steamApps 'common'
            $names = @('Defilade Demo')
            if (Test-Path -LiteralPath $manifest -PathType Leaf) {
                try {
                    $match = [regex]::Match([IO.File]::ReadAllText($manifest), '"installdir"\s+"([^"\\/:]+)"')
                    if ($match.Success -and $match.Groups[1].Value -notin @('.', '..')) {
                        $names = @($match.Groups[1].Value) + $names
                    }
                } catch {
                    Write-Warning "无法读取 Steam 游戏清单 $manifest"
                }
            }
            foreach ($name in ($names | Select-Object -Unique)) {
                $candidate = Join-Path $common $name
                if (Test-GameDirectory $candidate) { return (Resolve-Path -LiteralPath $candidate).Path }
            }
        }
    }
}

function Test-CanWrite([string]$Directory) {
    $probe = Join-Path $Directory ('.defilade-install-' + [Guid]::NewGuid().ToString('N') + '.tmp')
    try {
        $stream = [IO.File]::Open($probe, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    } catch {
        if ($_.Exception.GetBaseException() -is [UnauthorizedAccessException]) { return $false }
        throw
    }
    try { $stream.Dispose() }
    finally { [IO.File]::Delete($probe) }
    return $true
}

function Assert-BundleEntry([string]$Relative) {
    if ($Relative -cmatch '\Amods/vehicle_codex/(?:codex_data\.gd|main\.gd|mod\.cfg)\z') { return }
    if ($Relative -cin @('mods/russian_armor/bmpt.gd', 'mods/russian_armor/bmpt.glb', 'mods/russian_armor/bmpt-card.png', 'mods/russian_armor/bmpt-silhouette.png', 'mods/russian_armor/support_vehicle.gd', 'mods/russian_armor/himars_round.gd', 'mods/russian_armor/d30.glb', 'mods/russian_armor/t64-card.png', 'mods/russian_armor/t64-preview.png', 'mods/russian_armor/t64-silhouette.png', 'mods/russian_armor/t64.gd', 'mods/russian_armor/t64.glb', 'mods/russian_armor/d30-card.png', 'mods/russian_armor/d30-silhouette.png', 'mods/russian_armor/pantsir.glb', 'mods/russian_armor/himars.glb', 'mods/russian_armor/himars-card.png', 'mods/russian_armor/himars-silhouette.png', 'mods/russian_armor/pantsir-card.png', 'mods/russian_armor/pantsir-silhouette.png')) { return }
    if ($Relative -cmatch '\Amods/ready_strength/(?:main\.gd|mod\.cfg)\z') { return }
    if ($Relative -cmatch '\Amods/china_armor_preview/(?:china_vehicle|voice_bank|china_radio|china_shouts)\.gd\z') { return }
    if ($Relative -cmatch '\Amods/china_armor_preview/assets/voices/(?:manifest\.json|(?<role>infantry|armour|artillery|aa|heli|heli_cold|shouts)/\k<role>_(?:select|move|attack|smoke|under_fire|spot_armour|kill|casualty)_0[1-5]\.wav)\z') { return }
    if ($Relative -cmatch '\Amods/china_armor_preview/assets/(?:cards|silhouettes)/(?:99ag|ztz20|zbl08ag|pgz09ag|scud|ms2017|plz05ag|z10ag|z20)\.png\z') { return }
    if ($Relative -match '\Amods/china_armor_preview/(?:(?:main|tracked_howitzer)\.gd|assets/(?:99ag|ztz20|zbl08ag|pgz09ag|scud|ms2017|plz05ag|z10ag)\.glb)\z') { return }
    if ($Relative -notmatch '\A(?:Defilade-zh-CN/|mods/(?:ai_grace|defilade_lan|vehicle_reverse|direct_range|vehicle_service|reliable_boarding|reliable_attack|aa_scud_intercept|base_buffer|defilade_sandbox)/)(?:avrt_src/)?[^/\\:*?"<>|\r\n]+\z' -or
        ($Relative -split '/') -match '[. ]$') {
        throw "整合包文件清单包含无效路径 $Relative"
    }
}

function Get-ManagedPath([string]$Relative) {
    $parts = $Relative.Split('/')
    $current = $target
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $current = Join-Path $current $parts[$i]
        $isDirectory = $i -lt $parts.Count - 1
        $item = Get-Item -LiteralPath $current -Force -ErrorAction SilentlyContinue
        if ($item -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.PSIsContainer -ne $isDirectory)) {
            throw "无法安全操作此路径 $current"
        }
        if ($isDirectory -and -not $folders.ContainsKey($current)) { $folders[$current] = [bool]$item }
    }
    return $current
}

function Set-ManagedFile([string]$Path, $Bytes) {
    if ($null -eq $Bytes -and -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    if (-not $changes.Contains($Path)) {
        $original = $null
        if (Test-Path -LiteralPath $Path -PathType Leaf) { $original = [IO.File]::ReadAllBytes($Path) }
        $attributes = if ($null -ne $original) { [IO.File]::GetAttributes($Path) } else { $null }
        $changes[$Path] = @{ bytes = $original; attributes = $attributes }
    }
    if ($null -eq $Bytes) { Remove-Item -LiteralPath $Path -Force }
    else {
        [IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
        # Replacing the name keeps other installations linked to the old file intact.
        $temp = Join-Path (Split-Path -Parent $Path) ([Guid]::NewGuid().ToString('N') + '.tmp')
        try {
            [IO.File]::WriteAllBytes($temp, $Bytes)
            if ([IO.File]::Exists($Path)) {
                $attributes = [IO.File]::GetAttributes($Path)
                $readOnly = $attributes -band [IO.FileAttributes]::ReadOnly
                if ($readOnly) { [IO.File]::SetAttributes($Path, ($attributes -band (-bnot [IO.FileAttributes]::ReadOnly))) }
                try { [IO.File]::Replace($temp, $Path, [System.Management.Automation.Language.NullString]::Value) }
                finally { if ($readOnly) { [IO.File]::SetAttributes($Path, $attributes) } }
            } else { [IO.File]::Move($temp, $Path) }
        } finally {
            if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
        }
    }
}

function Get-FileDigest([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $stream = [IO.File]::OpenRead($Path)
        try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') }
        finally { $stream.Dispose() }
    } finally { $sha.Dispose() }
}

function Test-SharedLoader([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf) -or (Get-Item -LiteralPath $Path).Length -gt 4MB) { return $false }
    return [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($Path)).Contains('DefiladeZhCn')
}

function Remove-EmptyFolders([bool]$OnlyCreated) {
    foreach ($folder in $folders.Keys | Sort-Object Length -Descending) {
        if (($OnlyCreated -and $folders[$folder]) -or -not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
        if (-not @(Get-ChildItem -LiteralPath $folder -Force).Count) {
            Remove-Item -LiteralPath $folder -ErrorAction SilentlyContinue
        }
    }
}

function Invoke-AdminRetry {
    Write-Host '游戏目录需要写入权限，Windows 将请求管理员授权。'
    $powerShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $argsForRetry = @('-NoProfile', '-Sta', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"'),
        $Action, '-GameDir', ('"' + $target + '"'), '-NoPause', '-ElevatedRetry')
    if ($LocalizationOnly) { $argsForRetry += '-LocalizationOnly' }
    if ($VehicleServiceOnly) { $argsForRetry += '-VehicleServiceOnly' }
    if ($English) { $argsForRetry += '-English' }
    $retry = Start-Process -FilePath $powerShell -ArgumentList $argsForRetry -Verb RunAs -Wait -PassThru
    if ($retry.ExitCode -ne 0) { throw '管理员操作未成功。请查看安装日志。' }
    Write-Host '管理员操作已完成。' -ForegroundColor Green
}

function Get-LogFolder {
    return (Join-Path $env:LOCALAPPDATA 'DefiladeMods')
}

function Get-GameUserData {
    return (Join-Path $env:APPDATA 'Godot\app_userdata\Defilade')
}

function Set-GraphicsFallback {
    $cfg = Join-Path (Get-GameUserData) 'graphics_fallback.cfg'
    $backup = "$cfg.defilade-mod.bak"
    foreach ($path in @($cfg, $backup)) {
        $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
            throw "渲染配置路径不是普通文件 $path"
        }
    }
    if ($Action -eq 'graphics-restore') {
        if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { throw '找不到回退配置备份。' }
        Set-ManagedFile $cfg ([IO.File]::ReadAllBytes($backup))
        Set-ManagedFile $backup $null
        Write-Host '已恢复之前的游戏渲染回退配置。' -ForegroundColor Green
        return
    }
    if (-not (Test-Path -LiteralPath $cfg -PathType Leaf)) {
        Write-Host '没有检测到旧回退记录。可直接从 Steam 启动或使用 OpenGL 入口。'
        return
    }
    if (-not (Test-Path -LiteralPath $backup)) {
        Set-ManagedFile $backup ([IO.File]::ReadAllBytes($cfg))
    }
    $fresh = "[fallback]`n`nwanted=false`nwhy=`"`"`nwhen=`"`"`nkind=`"`"`ntries=0`ngood=false`n"
    Set-ManagedFile $cfg ([Text.Encoding]::UTF8.GetBytes($fresh))
    Write-Host '已清除旧的自动回退状态。下次通过 Steam 启动时，游戏会按原本的渲染设置运行。' -ForegroundColor Green
    Write-Host "备份 $backup"
}

function Write-Diagnostics {
    $lines = @('Defilade Demo 安装诊断', (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), "游戏目录 $target")
    $manifest = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'payload.json')) | ConvertFrom-Json
    $lines += "检查包版本 $($manifest.version)"
    foreach ($entry in $manifest.files) {
        $relative = [string]$entry.path
        if ($relative -notin @('avrt.dll', 'icudt_godot.dat')) { Assert-BundleEntry $relative }
        $path = Get-ManagedPath $relative
        $result = if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { '缺失' }
            elseif ($relative -in $settings -or $relative -eq 'icudt_godot.dat') { '存在，保留本机设置' }
            elseif ((Get-FileDigest $path) -eq $entry.sha256) { '正常' }
            elseif ($relative -eq 'avrt.dll' -and -not (Test-SharedLoader $path)) { '其他加载器，占用同名位置' }
            else { '与本包不同' }
        if ($result -ne '正常') { $lines += "$result  $relative" }
    }
    $trainer = Join-Path $target 'mods\ai_grace\mod.cfg'
    if ((Test-Path -LiteralPath $trainer -PathType Leaf) -and [IO.File]::ReadAllText($trainer) -match '(?im)^\s*enabled\s*=\s*false\b') {
        $lines += 'F8 修改器已关闭。请打开「调试工具」，运行「一键修复整合mod.bat」。'
    }
    $languageConfig = Join-Path $target 'Defilade-zh-CN\settings.cfg'
    if (-not $English -and (Test-Path -LiteralPath $languageConfig -PathType Leaf) -and
            [IO.File]::ReadAllText($languageConfig) -notmatch '(?im)^\s*enabled\s*=\s*true\b') {
        $lines += '汉化未开启。请用原整合包的「一键安装整合mod.bat」恢复中文设置。'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $target 'avrt.dll') -PathType Leaf)) {
        $lines += '找不到 avrt.dll。请查看 Windows 安全中心的「保护历史记录」，核对隔离记录与发布包校验值。'
    }
    $lines += 'NVIDIA Vulkan 闪退时，可在 NVIDIA App → 图形 → 全局设置中将「Vulkan/OpenGL 现行方法」设为「优先在 DXGI 交换链上分层」。'
    foreach ($location in @('game\mods\ai_grace\main.gd', 'mods\mods\ai_grace\main.gd', 'Defilade-整合mod\game\mods\ai_grace\main.gd')) {
        if (Test-Path -LiteralPath (Join-Path $target $location) -PathType Leaf) {
            $lines += "发现文件夹套层 $location。正确位置为 mods\ai_grace\main.gd。"
        }
    }
    $logDirectory = Join-Path (Get-GameUserData) 'logs'
    $gameLog = Get-ChildItem -LiteralPath $logDirectory -Filter 'godot*.log' -File -ErrorAction SilentlyContinue |
        Where-Object Length -gt 0 | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($gameLog) {
        $lines += '最近一次游戏日志中的版本、渲染器和 MOD 加载记录'
        $lines += @(Select-String -LiteralPath $gameLog.FullName -Pattern '^\[version\]', '^\[单人修改器\]', '^\[联机大厅\]', '^\[Solo Trainer\]', '^\[LAN Lobby\]', 'VK_ERROR_DEVICE_LOST', '^Vulkan ', '^OpenGL ', 'SCRIPT ERROR' |
            Select-Object -Last 16 -ExpandProperty Line)
    } else { $lines += '未找到游戏日志。安装后从 Steam 启动一次再检查。' }
    if (Test-Path -LiteralPath (Join-Path $target '.defilade-paused-loader.dll') -PathType Leaf) {
        $lines += '整合包加载器已暂停。'
    }
    try {
        $events = Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000, 1001, 1002; StartTime = (Get-Date).AddDays(-7) } -MaxEvents 120 -ErrorAction Stop
        foreach ($event in @($events | Where-Object { $_.ToXml() -match '(?i)Defilade(?:_zh)?\.exe' } | Select-Object -First 5)) {
            $eventData = ([xml]$event.ToXml()).Event.EventData.Data
            $summary = @($eventData | Where-Object { $_.Name -in @('ModuleName', 'ExceptionCode', 'HangType') } |
                ForEach-Object { "$($_.Name)=$($_.'#text')" }) -join ', '
            $lines += "Windows $($event.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss')) #$($event.Id) $summary"
        }
    } catch {}
    $folder = Get-LogFolder
    $null = [IO.Directory]::CreateDirectory($folder)
    $report = Join-Path $folder 'install-diagnostics.txt'
    [IO.File]::WriteAllLines($report, [string[]]$lines, [Text.UTF8Encoding]::new($true))
    $lines | Write-Host
    Write-Host "诊断报告 $report" -ForegroundColor Cyan
}

$mutex = $null
$locked = $false
$exitCode = 0
$target = ''
$writingGame = $false
try {
    if ($Action -ne 'diagnose') {
        $activeGames = @(Get-Process -Name 'Defilade', 'Defilade_zh' -ErrorAction SilentlyContinue)
        if ($GameDir -and (Test-GameDirectory $GameDir) -and $Action -in @('install', 'repair', 'uninstall', 'pause-loader', 'resume-loader')) {
            $explicitDirectory = (Resolve-Path -LiteralPath $GameDir).Path
            $activeGames = @($activeGames | Where-Object { -not $_.Path -or (Split-Path -Parent $_.Path) -eq $explicitDirectory })
        }
        if ($activeGames.Count) { throw '请先退出正在运行的 Defilade Demo。' }
    }
    if ($Action -in @('safe-launch', 'opengl-launch', 'vulkan-light', 'vulkan-original')) {
        $launchArgs = @('-applaunch', $steamApp, '--render-thread', 'safe')
        if ($Action -eq 'opengl-launch') {
            $launchArgs += @('--rendering-method', 'gl_compatibility', '--rendering-driver', 'opengl3')
        }
        if ($Action -in @('vulkan-light', 'vulkan-original')) {
            $localizationArg = if ($Action -eq 'vulkan-light') { '--defilade-zh-runtime-only' } else { '--defilade-no-zh' }
            $launchArgs += @('--rendering-method', 'forward_plus', '--rendering-driver', 'vulkan', '--', '--nographicsfallback', $localizationArg)
        }
        $steamExe = Get-SteamRoots | ForEach-Object { Join-Path $_ 'steam.exe' } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if (-not $steamExe) {
            throw "找不到 Steam。可在 Steam 游戏启动选项中填写 $($launchArgs[2..($launchArgs.Count - 1)] -join ' ')"
        }
        Start-Process -FilePath $steamExe -ArgumentList $launchArgs -WindowStyle Hidden
        exit 0
    }
    if ($Action -in @('graphics-reset', 'graphics-restore')) {
        Set-GraphicsFallback
        if (-not $NoPause) { Read-Host '按回车键退出' | Out-Null }
        exit 0
    }
    if ($Action -in @('install', 'repair', 'diagnose') -and (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'payload.json') -PathType Leaf) -or
            -not (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'game') -PathType Container))) {
        throw '请把 ZIP 完整解压到普通文件夹，再双击一键安装。当前目录缺少 payload.json 或 game 文件夹。'
    }
    $target = Find-GameDirectory
    Write-Host "游戏目录 $target" -ForegroundColor Cyan
    if ($Action -eq 'diagnose') {
        Write-Diagnostics
        if (-not $NoPause) { Read-Host '按回车键退出' | Out-Null }
        exit 0
    }
    if (-not (Test-CanWrite $target)) {
        if ($NoPause -or $ElevatedRetry) {
            throw '没有权限写入游戏目录。请用管理员权限运行安装，或将游戏移到可写的 Steam 库。'
        }
        Invoke-AdminRetry
        Read-Host '按回车键退出' | Out-Null
        exit 0
    }
    $mutex = [Threading.Mutex]::new($false, 'Local\DefiladeBundleInstaller')
    try { $locked = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
    if (-not $locked) { throw '另一个整合包工具正在运行。' }
    if ($Action -eq 'toggle') {
        $cfg = Get-ManagedPath 'Defilade-zh-CN/settings.cfg'
        if (-not (Test-Path -LiteralPath $cfg -PathType Leaf)) { throw '请先安装整合包。' }
        $value = [IO.File]::ReadAllText($cfg)
        $pattern = '(?m)^([ \t]*enabled[ \t]*=[ \t]*)(true|false)\b'
        $setting = [regex]::Match($value, $pattern)
        if (-not $setting.Success) { throw 'settings.cfg 缺少 enabled 设置。' }
        $state = if ($setting.Groups[2].Value -eq 'true') { 'false' } else { 'true' }
        $value = [regex]::new($pattern).Replace($value, ('${1}' + $state), 1)
        $writingGame = $true
        Set-ManagedFile $cfg ([Text.Encoding]::UTF8.GetBytes($value))
        if ($state -eq 'true') { Write-Host '下次启动使用简体中文。' } else { Write-Host '下次启动使用英文。' }
    } else {
        $receipt = Get-ManagedPath '.defilade-bundle.json'
        $loader = Get-ManagedPath 'avrt.dll'
        $pausedLoader = Get-ManagedPath '.defilade-paused-loader.dll'
        $icu = Get-ManagedPath 'icudt_godot.dat'
        $old = $null
        $corruptReceipt = $false
        if (Test-Path -LiteralPath $receipt -PathType Leaf) {
            $receiptText = [IO.File]::ReadAllText($receipt)
            try {
                $old = $receiptText | ConvertFrom-Json
                if ($old.format -ne 1 -or -not $old.files) { throw '无效文件清单' }
                foreach ($file in $old.files) { Assert-BundleEntry $file }
            } catch {
                if ($Action -notin @('install', 'repair')) { throw '安装记录损坏。请打开「调试工具」，运行「一键修复整合mod.bat」。' }
                $old = $null
                $corruptReceipt = $true
            }
            if ($old) {
                foreach ($file in $old.files) { $null = Get-ManagedPath $file }
            }
        }
        if ($Action -in @('pause-loader', 'resume-loader')) {
            if (-not $old -or $old.loader -notmatch '^[a-fA-F0-9]{64}$') { throw '未找到可验证的整合包安装记录。' }
            $liveHash = Get-FileDigest $loader
            $pausedHash = Get-FileDigest $pausedLoader
            if (($liveHash -and $liveHash -ne $old.loader) -or ($pausedHash -and $pausedHash -ne $old.loader)) {
                throw '检测到内容不同的加载器，已保留原文件。'
            }
            $writingGame = $true
            if ($Action -eq 'pause-loader') {
                if (-not $pausedHash -and -not $liveHash) { throw '找不到本整合包的加载器。' }
                if (-not $pausedHash) { Set-ManagedFile $pausedLoader ([IO.File]::ReadAllBytes($loader)) }
                if ($liveHash) { Set-ManagedFile $loader $null }
                Write-Host '已暂停整合包加载器，MOD、配置和存档仍在。请从 Steam 启动游戏检查。' -ForegroundColor Green
            } else {
                if (-not $liveHash -and -not $pausedHash) { throw '找不到本整合包的加载器。' }
                if (-not $liveHash) { Set-ManagedFile $loader ([IO.File]::ReadAllBytes($pausedLoader)) }
                if ($pausedHash) { Set-ManagedFile $pausedLoader $null }
                Write-Host '已恢复整合包加载器。' -ForegroundColor Green
            }
        } elseif ($Action -in @('install', 'repair')) {
            $payload = Join-Path $PSScriptRoot 'game'
            $manifest = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'payload.json')) | ConvertFrom-Json
            if ($edition -ne $manifest.edition) {
                throw '安装工具与压缩包版本不匹配，请从对应的压缩包重新解压后运行。'
            }
            $files = [ordered]@{}
            $hashes = @{}
            foreach ($entry in $manifest.files) {
                $relative = [string]$entry.path
                if ($relative -notin @('avrt.dll', 'icudt_godot.dat')) { Assert-BundleEntry $relative }
                if ($relative -notin @('avrt.dll', 'icudt_godot.dat') -and $relative -notlike $component) {
                    throw "安装包包含了其他组件 $relative"
                }
                $source = Join-Path $payload $relative
                $hash = Get-FileDigest $source
                if (-not $hash -or $hash -ne $entry.sha256) { throw "整合包文件缺失或损坏，请重新完整解压 $relative" }
                $null = Get-ManagedPath $relative
                $hashes[$relative] = $hash
                $files.Add($relative, [IO.File]::ReadAllBytes($source))
            }
            $requiredFiles = @('avrt.dll')
            if (-not $VehicleServiceOnly) {
                $requiredFiles += @('icudt_godot.dat', 'Defilade-zh-CN/bootstrap.gd', 'Defilade-zh-CN/settings.cfg',
                    'Defilade-zh-CN/zh.gd', 'Defilade-zh-CN/zh_catalog.json', 'Defilade-zh-CN/zh_resources.zip')
            }
            if (-not $LocalizationOnly) {
                $requiredFiles += @('mods/vehicle_service/main.gd', 'mods/vehicle_service/mod.cfg')
            }
            if ($edition -eq 'bundle') {
                $requiredFiles += @('mods/ai_grace/main.gd', 'mods/ai_grace/unit_protection.gd', 'mods/ai_grace/reinforcements.gd', 'mods/defilade_lan/main.gd',
                    'mods/defilade_lan/central_city.gd', 'mods/defilade_lan/construction_rotation.gd', 'mods/defilade_lan/join_state.gd', 'mods/defilade_lan/native_overlay.gd', 'mods/defilade_lan/native_overlay.json',
                    'mods/vehicle_reverse/main.gd', 'mods/direct_range/main.gd', 'mods/china_armor_preview/main.gd', 'mods/china_armor_preview/tracked_howitzer.gd', 'mods/defilade_sandbox/main.gd', 'mods/defilade_sandbox/mod.cfg') + $settings
                $requiredFiles += 'mods/vehicle_codex/codex_data.gd', 'mods/vehicle_codex/main.gd', 'mods/vehicle_codex/mod.cfg'
                $voiceBase = 'mods/china_armor_preview'
                $requiredFiles += 'mods/direct_range/fire_priority.gd', 'mods/russian_armor/bmpt.gd', 'mods/russian_armor/bmpt.glb', 'mods/russian_armor/bmpt-card.png', 'mods/russian_armor/bmpt-silhouette.png', 'mods/russian_armor/support_vehicle.gd', 'mods/russian_armor/himars_round.gd', 'mods/russian_armor/d30.glb', 'mods/russian_armor/t64-card.png', 'mods/russian_armor/t64-preview.png', 'mods/russian_armor/t64-silhouette.png', 'mods/russian_armor/t64.gd', 'mods/russian_armor/t64.glb', 'mods/russian_armor/d30-card.png', 'mods/russian_armor/d30-silhouette.png', 'mods/russian_armor/himars.glb', 'mods/russian_armor/himars-card.png', 'mods/russian_armor/himars-silhouette.png', 'mods/russian_armor/pantsir-card.png', 'mods/russian_armor/pantsir-silhouette.png', 'mods/russian_armor/pantsir.glb', 'mods/defilade_lan/objective_markers.gd'
                foreach ($model in @('99ag','ztz20','zbl08ag','pgz09ag','scud','ms2017','plz05ag','z10ag','z20')) {
                    $requiredFiles += "$voiceBase/assets/silhouettes/$model.png"
                }
                $requiredFiles += "mods/china_armor_preview/assets/cards/z20.png", "mods/ready_strength/main.gd", "mods/ready_strength/mod.cfg", "$voiceBase/china_vehicle.gd", "$voiceBase/voice_bank.gd", "$voiceBase/china_radio.gd", "$voiceBase/china_shouts.gd", "$voiceBase/assets/voices/manifest.json"
                $clips = @($files.Keys | Where-Object { $_ -like "$voiceBase/assets/voices/*.wav" })
                if ($clips.Count -ne 83) { throw 'Expected 83 China voice recordings' }
                foreach ($model in @('99ag', 'ztz20', 'zbl08ag', 'pgz09ag', 'scud', 'ms2017', 'plz05ag', 'z10ag')) {
                    $requiredFiles += "mods/china_armor_preview/assets/$model.glb", "mods/china_armor_preview/assets/cards/$model.png"
                }
            }
            foreach ($required in $requiredFiles) {
                if (-not $files.Contains($required)) { throw "整合包文件清单缺少 $required" }
            }
            $writingGame = $true
            Resolve-ThirdPartyConflicts $target
            if ($corruptReceipt) {
                $receiptBackup = Get-ManagedPath ('.defilade-bundle.invalid-' + [Guid]::NewGuid().ToString('N') + '.bak')
                Set-ManagedFile $receiptBackup ([IO.File]::ReadAllBytes($receipt))
                Write-Host "已备份损坏的安装记录 $receiptBackup"
            }
            $ownedIcu = if ($old) { [string]$old.icu } else { '' }
            $existingIcu = Get-FileDigest $icu
            if ($files.Contains('icudt_godot.dat') -and (-not $existingIcu -or $ownedIcu -eq $existingIcu)) {
                Set-ManagedFile $icu $files['icudt_godot.dat']
                $ownedIcu = $hashes['icudt_godot.dat']
            }
            $managed = @($files.Keys | Where-Object { $_ -notin @('avrt.dll', 'icudt_godot.dat') })
            foreach ($relative in $managed) {
                $path = Get-ManagedPath $relative
                if ($relative -in $settings -and (Test-Path -LiteralPath $path)) {
                    if ($Action -eq 'repair' -and $relative -eq 'mods/ai_grace/mod.cfg') {
                        $cfg = [IO.File]::ReadAllText($path)
                        $fixed = [regex]::Replace($cfg, '(?im)^([ \t]*enabled[ \t]*=[ \t]*)false\b', '${1}true')
                        if ($fixed -cne $cfg) { Set-ManagedFile $path ([Text.Encoding]::UTF8.GetBytes($fixed)) }
                    }
                    if ($relative -eq 'Defilade-zh-CN/settings.cfg' -and ($English -or $edition -eq 'bundle' -or $LocalizationOnly)) {
                        $cfg = [IO.File]::ReadAllText($path)
                        $enabled = if ($English) { 'false' } else { 'true' }
                        $pattern = '(?im)^([ \t]*enabled[ \t]*=[ \t]*)(?:true|false)\b'
                        if (-not [regex]::IsMatch($cfg, $pattern)) {
                            $backup = Get-ManagedPath ('.defilade-zh-settings-' + [Guid]::NewGuid().ToString('N') + '.bak')
                            Set-ManagedFile $backup ([IO.File]::ReadAllBytes($path))
                            $cfg = [Text.Encoding]::UTF8.GetString($files[$relative])
                        }
                        $fixed = [regex]::Replace($cfg, $pattern, ('${1}' + $enabled))
                        if ($fixed -cne [IO.File]::ReadAllText($path)) { Set-ManagedFile $path ([Text.Encoding]::UTF8.GetBytes($fixed)) }
                    }
                    continue
                }
                if ((Get-FileDigest $path) -eq $hashes[$relative]) { continue }
                Set-ManagedFile $path $files[$relative]
            }
            $stale = @($old.files)
            if ($edition -ne 'bundle') {
                $managed += @($stale | Where-Object { $_ -and $_ -notlike $component })
            } else {
                $stale += 'mods/defilade_lan/upnp_mapping.gd', 'mods/defilade_lan/.loader-sha256'
            }
            foreach ($relative in $stale) {
                if ($relative -and $relative -notin $managed) { Set-ManagedFile (Get-ManagedPath $relative) $null }
            }
            if ((Get-FileDigest $loader) -ne $hashes['avrt.dll']) { Set-ManagedFile $loader $files['avrt.dll'] }
            try { Unblock-File -LiteralPath $loader -ErrorAction SilentlyContinue } catch {}
            if ((Get-FileDigest $loader) -ne $hashes['avrt.dll']) {
                throw 'avrt.dll 安装后校验失败。请打开 Windows 安全中心的「保护历史记录」，检查该文件是否被隔离，核对官方发布包校验值后重新安装。'
            }
            if ($old.loader -and (Get-FileDigest $pausedLoader) -eq $old.loader) { Set-ManagedFile $pausedLoader $null }
            $language = if ($English) { 'en' } elseif ($edition -eq 'bundle') { 'zh' } else { $old.language }
            $record = @{ format = 1; files = $managed; loader = $hashes['avrt.dll']; icu = $ownedIcu; language = $language } | ConvertTo-Json
            Set-ManagedFile $receipt ([Text.Encoding]::UTF8.GetBytes($record))
            Write-Host "$componentName 已安装。请从 Steam 启动游戏。" -ForegroundColor Green
            if ($Action -eq 'repair' -and $edition -eq 'bundle') {
                Write-Host '已校验加载器和 F8 修改器文件。进入主菜单后按 F8，笔记本可尝试 Fn+F8。'
            }
        } elseif ($old) {
            $writingGame = $true
            $retained = @()
            foreach ($file in $old.files) {
                if ($file -notlike $component) { $retained += $file }
                else { Set-ManagedFile (Get-ManagedPath $file) $null }
            }
            $mods = Join-Path $target 'mods'
            $otherMod = $false
            if (Test-Path -LiteralPath $mods -PathType Container) {
                $otherMod = [bool](Get-ChildItem -LiteralPath $mods -Directory -Force | Where-Object {
                    $_.Attributes -band [IO.FileAttributes]::ReparsePoint -or
                        (Test-Path -LiteralPath (Join-Path $_.FullName 'main.gd') -PathType Leaf)
                } | Select-Object -First 1)
            }
            if ($retained.Count) {
                $old.files = $retained
                Set-ManagedFile $receipt ([Text.Encoding]::UTF8.GetBytes(($old | ConvertTo-Json)))
            } else {
                if (-not $otherMod -and (Get-FileDigest $loader) -eq $old.loader -and $old.loader) { Set-ManagedFile $loader $null }
                if (-not $otherMod -and $old.loader -and (Get-FileDigest $pausedLoader) -eq $old.loader) { Set-ManagedFile $pausedLoader $null }
                if (-not $otherMod -and $old.icu -and (Get-FileDigest $icu) -eq $old.icu) { Set-ManagedFile $icu $null }
                Set-ManagedFile $receipt $null
            }
            Remove-EmptyFolders $false
            Write-Host "已卸载 $componentName。" -ForegroundColor Green
        } else {
            Write-Host '没有找到新版工具的安装记录。手动安装的文件请按说明卸载。'
        }
    }
} catch {
    $failure = $_
    Write-Host $failure.Exception.Message -ForegroundColor Red
    $baseError = $failure.Exception.GetBaseException()
    if ($baseError -is [IO.PathTooLongException]) {
        Write-Host '请把 ZIP 解压到路径较短的文件夹，例如桌面的 DefiladeMod。'
    } elseif ($baseError -is [UnauthorizedAccessException]) {
        Write-Host '请检查报错文件的写入权限、只读属性和 Windows 安全中心的拦截记录。'
        Write-Host '如提示 avrt.dll 被隔离，请在 Windows 安全中心的「保护历史记录」核对该文件与发布包，再运行一键安装脚本。'
    } elseif ($baseError -is [IO.IOException] -and ($baseError.HResult -band 0xffff) -in @(32, 33)) {
        Write-Host '文件正在被占用。退出游戏或释放报错文件后再安装。'
    }
    $paths = @($changes.Keys)
    [array]::Reverse($paths)
    $rollbackOk = $true
    foreach ($path in $paths) {
        try {
            $original = $changes[$path]
            if ($null -ne $original.bytes -and (Test-Path -LiteralPath $path -PathType Leaf) -and
                    [Convert]::ToBase64String([IO.File]::ReadAllBytes($path)) -eq [Convert]::ToBase64String($original.bytes)) {
                if ([IO.File]::GetAttributes($path) -ne $original.attributes) { [IO.File]::SetAttributes($path, $original.attributes) }
                continue
            }
            Set-ManagedFile $path $original.bytes
            if ($null -ne $original.attributes) { [IO.File]::SetAttributes($path, $original.attributes) }
        } catch {
            $rollbackOk = $false
            Write-Host "未能自动还原 $path" -ForegroundColor Red
        }
    }
    if ($changes.Count) { Remove-EmptyFolders $true }
    for ($i = $migrations.Count - 1; $i -ge 0; $i--) {
        $move = $migrations[$i]
        try { Move-Item -LiteralPath $move.destination -Destination $move.source -ErrorAction Stop }
        catch { $rollbackOk = $false; Write-Warning $_.Exception.Message }
    }
    try {
        $logFolder = Get-LogFolder
        $null = [IO.Directory]::CreateDirectory($logFolder)
        $log = Join-Path $logFolder 'install-errors.log'
        $details = @((Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Action, $target, $PSScriptRoot, $failure.ToString(), $failure.Exception.ToString(), $failure.ScriptStackTrace)
        [IO.File]::AppendAllText($log, ($details -join [Environment]::NewLine) + [Environment]::NewLine * 2)
        Write-Host "日志 $log"
    } catch { Write-Warning '无法写入安装日志。' }
    $exitCode = 1
    if ($writingGame -and $rollbackOk -and $baseError -is [UnauthorizedAccessException] -and -not ($NoPause -or $ElevatedRetry)) {
        if ($locked) { $mutex.ReleaseMutex(); $locked = $false }
        try { Invoke-AdminRetry; $exitCode = 0 }
        catch { Write-Host $_.Exception.Message -ForegroundColor Red }
    }
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    if ($mutex) { $mutex.Dispose() }
}

if (-not $NoPause -and $exitCode -eq 0) { Read-Host '按回车键退出' | Out-Null }
exit $exitCode
