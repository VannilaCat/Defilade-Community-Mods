param(
    [Parameter(Position = 0)][ValidateSet('install', 'uninstall', 'safe-launch')][string]$Action = 'install',
    [string]$GameDir = '',
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
$payload = Join-Path $PSScriptRoot 'game'
$currentFiles = @('lobby_state.gd', 'battle.gd', 'main.gd', 'central_city.gd', 'native_overlay.gd', 'native_overlay.json', 'mod.cfg')
$managedFiles = $currentFiles + @('upnp_mapping.gd', '.loader-sha256')
$oldLoaderWithExitCrash = 'B6A7BFD9A42A57A11293F71FA36FD32336454318D61398F223B0C0620A9D9DD3'
$backups = @{}

function Test-GameDirectory([string]$Path) {
    return $Path -and
        (Test-Path -LiteralPath (Join-Path $Path 'Defilade.exe') -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $Path 'Defilade.pck') -PathType Leaf)
}

function Get-SteamRoots {
    foreach ($key in @('HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam')) {
        $entry = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if (-not $entry) { continue }
        if ($entry.SteamPath) { $entry.SteamPath }
        elseif ($entry.InstallPath) { $entry.InstallPath }
    }
}

function Find-GameDirectory {
    if ($GameDir) {
        if (Test-GameDirectory $GameDir) { return (Resolve-Path -LiteralPath $GameDir).Path }
        throw '指定的目录里找不到 Defilade.exe 和 Defilade.pck。'
    }
    foreach ($candidate in @($PWD.Path, $PSScriptRoot, (Split-Path -Parent $PSScriptRoot))) {
        if (Test-GameDirectory $candidate) { return (Resolve-Path -LiteralPath $candidate).Path }
    }
    foreach ($steam in Get-SteamRoots) {
        $libraries = @($steam)
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf -PathType Leaf) {
            foreach ($match in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')) {
                $libraries += $match.Groups[1].Value.Replace('\\', '\')
            }
        }
        foreach ($library in $libraries) {
            $candidate = Join-Path $library 'steamapps\common\Defilade Demo'
            if (Test-GameDirectory $candidate) { return (Resolve-Path -LiteralPath $candidate).Path }
        }
    }
    if (-not $NoPause) {
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        try {
            $dialog.Description = '选择 Defilade Demo 游戏目录（Defilade.exe 所在的文件夹）'
            if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK -and (Test-GameDirectory $dialog.SelectedPath)) {
                return (Resolve-Path -LiteralPath $dialog.SelectedPath).Path
            }
        } finally {
            $dialog.Dispose()
        }
    }
    throw '未找到 Defilade Demo 安装目录。'
}

function Test-SharedLoader([string]$Path, [string]$Marker) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    if ((Get-Item -LiteralPath $Path).Length -gt 4MB) { return $false }
    $bytes = [IO.File]::ReadAllBytes($Path)
    $text = [Text.Encoding]::ASCII.GetString($bytes)
    return $text.Contains('DefiladeZhCn') -and $text.Contains($Marker)
}

function Assert-RegularDirectory([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $item = Get-Item -LiteralPath $Path -Force
    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "目标必须是普通文件夹：$Path"
    }
}

function Set-ManagedFile([string]$Path, $Bytes) {
    if (-not $backups.ContainsKey($Path)) {
        if (Test-Path -LiteralPath $Path) {
            $item = Get-Item -LiteralPath $Path -Force
            if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "目标必须是普通文件：$Path"
            }
            $backups[$Path] = [IO.File]::ReadAllBytes($Path)
        } else {
            $backups[$Path] = $null
        }
    }
    if ($null -eq $Bytes) {
        if (Test-Path -LiteralPath $Path -PathType Leaf) { Remove-Item -LiteralPath $Path -Force }
    } else {
        [IO.File]::WriteAllBytes($Path, $Bytes)
    }
}

$mutex = $null
$locked = $false
$exitCode = 0
try {
    if ($Action -eq 'safe-launch') {
        if (Get-Process -Name 'Defilade', 'Defilade_zh' -ErrorAction SilentlyContinue) {
            throw '请先退出正在运行的 Defilade Demo。'
        }
        $steamExe = Get-SteamRoots | ForEach-Object { Join-Path $_ 'steam.exe' } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if (-not $steamExe) {
            throw '找不到 Steam。也可以在游戏的 Steam 启动选项中填写 --render-thread safe。'
        }
        Start-Process -FilePath $steamExe -ArgumentList @('-applaunch', '5592220', '--render-thread', 'safe') -WindowStyle Hidden
        Write-Host '已请求 Steam 使用安全渲染线程启动游戏。' -ForegroundColor Green
        exit 0
    }
    $mutex = [Threading.Mutex]::new($false, 'Local\DefiladeLobbyInstaller')
    try {
        $locked = $mutex.WaitOne(0)
    } catch [Threading.AbandonedMutexException] {
        $locked = $true
    }
    if (-not $locked) { throw '另一个联机大厅安装器正在运行。' }
    $target = Find-GameDirectory
    Write-Host "游戏目录 $target" -ForegroundColor Cyan
    if (Get-Process -Name 'Defilade', 'Defilade_zh' -ErrorAction SilentlyContinue) {
        throw '请先退出正在运行的 Defilade Demo。'
    }
    $mods = Join-Path $target 'mods'
    $lobby = Join-Path $mods 'defilade_lan'
    $loader = Join-Path $target 'avrt.dll'
    $receipt = Join-Path $lobby '.loader-sha256'
    Assert-RegularDirectory $mods
    Assert-RegularDirectory $lobby
    if ($Action -eq 'install') {
        $loaderPayload = Join-Path $payload 'avrt.dll'
        $lobbyPayload = Join-Path $payload 'mods\defilade_lan'
        $newLoader = -not (Test-Path -LiteralPath $loader)
        $shared = Test-SharedLoader $loader 'DefiladeZhCn'
        if (-not $newLoader -and -not $shared) {
            throw '检测到其他加载器 avrt.dll。请先通过该加载器的卸载工具移除，或按说明手动部署联机大厅。'
        }
        $currentLoaderHash = ''
        if ($shared) { $currentLoaderHash = (Get-FileHash -LiteralPath $loader -Algorithm SHA256).Hash }
        $writeLoader = -not (Test-SharedLoader $loader 'autoload/Mod') -or $currentLoaderHash -eq $oldLoaderWithExitCrash
        if ($writeLoader -and -not (Test-SharedLoader $loaderPayload 'autoload/Mod')) {
            throw '压缩包缺少共用加载器 avrt.dll，请完整解压。'
        }
        $files = @{}
        foreach ($name in $currentFiles) {
            $files[$name] = [IO.File]::ReadAllBytes((Join-Path $lobbyPayload $name))
        }
        [IO.Directory]::CreateDirectory($lobby) | Out-Null
        if ($writeLoader) {
            $ownsLoader = $newLoader -or ((Test-Path -LiteralPath $receipt -PathType Leaf) -and
                [IO.File]::ReadAllText($receipt).Trim() -eq $currentLoaderHash)
            Set-ManagedFile $loader ([IO.File]::ReadAllBytes($loaderPayload))
            if ($ownsLoader) {
                $hash = (Get-FileHash -LiteralPath $loader -Algorithm SHA256).Hash
                Set-ManagedFile $receipt ([Text.Encoding]::ASCII.GetBytes($hash))
            }
        }
        foreach ($name in $currentFiles) {
            Set-ManagedFile (Join-Path $lobby $name) $files[$name]
        }
        Set-ManagedFile (Join-Path $lobby 'upnp_mapping.gd') $null
        Write-Host '联机大厅安装完成。通过 Steam 启动游戏，在主菜单按 F10。' -ForegroundColor Green
    } else {
        if (Test-Path -LiteralPath $lobby -PathType Container) {
            $ownedLoader = ''
            if (Test-Path -LiteralPath $receipt -PathType Leaf) {
                $ownedLoader = [IO.File]::ReadAllText($receipt).Trim()
            }
            foreach ($name in $managedFiles) {
                Set-ManagedFile (Join-Path $lobby $name) $null
            }
            $otherMods = @(Get-ChildItem -LiteralPath $mods -Force | Where-Object { $_.FullName -ne $lobby })
            $lobbyHasFiles = @(Get-ChildItem -LiteralPath $lobby -Force).Count -gt 0
            if ($ownedLoader -match '^[0-9A-Fa-f]{64}$' -and -not $lobbyHasFiles -and $otherMods.Count -eq 0 -and
                    -not (Test-Path -LiteralPath (Join-Path $target 'Defilade-zh-CN')) -and
                    (Test-SharedLoader $loader 'autoload/Mod') -and
                    (Get-FileHash -LiteralPath $loader -Algorithm SHA256).Hash -eq $ownedLoader) {
                Set-ManagedFile $loader $null
            }
            if (-not $lobbyHasFiles) { Remove-Item -LiteralPath $lobby -ErrorAction SilentlyContinue }
        }
        Write-Host '联机大厅已卸载。' -ForegroundColor Green
    }
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    foreach ($path in $backups.Keys) {
        try {
            Set-ManagedFile $path $backups[$path]
        } catch {
            Write-Host "无法还原 $path" -ForegroundColor Red
        }
    }
    $exitCode = 1
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    if ($mutex) { $mutex.Dispose() }
}

if (-not $NoPause) { Read-Host '按回车键退出' | Out-Null }
exit $exitCode
