#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][ValidateSet('Install','Uninstall','Verify','Inspect')][string]$Action,
    [string]$GameDir
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$manifestHash = '117EDF80CD3CF6FC349E9123ECC9EC425015200805D1C6D806A87228B669DB9C'
$ea3PreviewHash = '750BBBB05E6B1009F0555C032FF601F259074079C98E30062D5353E94EA86A9B'
$ea31Hash = 'F69322041085570B6F54D72774F9BFA00D3675759B9CDB5C79FA8F35BD01D035'
$ea31F8Hash = '5C174009EA56F74181D667EA64E2B92FDA784DA2E3EEE223BB371E8CD897C95E'
$ea32Hash = '7337BDF5A36A2973C3AC982406EE92BE7E7F4FA737E0CCBF04249E19D1C9C6B1'
$ea32MapHash = 'AEA0B7C71C7241C34B61F67007E7C0D8D92AD1C1567B89B92B664D14DC5317C2'
$ea33Hash = 'E3CBA0E206C050AF313969EBCEFC183C25F5E787BE562C90AD07A263E911AB3B'
$ea33ZhHash = 'B39488392BF7D202D4CFE28A9B71F922F7AA56CD2CF5F424CFE06CA94F99D7D6'
$ea34Hash = '11EAA2542DF80DD95667C45082BFDC23176582D63160FEEDCEB81B06B0011509'
$ea34ZhHash = '4BA00B207A18A218EAD3E5DC4B9E45EA0E5AC614A31AAF8B7A83B6700EC2462E'
$ea35Hash = '7346B09B78C9DFC7950F90A1AEFF837F96EAB437403F1E218E9CFF6745F6F89A'
$ea36Hash = 'FC3C58737DF2662B572A69F435491F70DDC0A89B4E1BA45EAC86625E9127202E'
$ea37OriginalHash = 'B23ECBE7D085D75274B0434FE3D2A3B3B3C2B254F38D20A964351540A74B93B1'
$ea37ResearchOffHash = '479BE209720F0FC05E74F5FA3B198B594528114CE7B884DCBEE32E0FBF5A1057'
$ea37Hash = 'B4FBD043E4FC32F3559952B1A3B6427BA582802A309F26E7AF816188972C86CF'
$ea37ZhHash = '3C41E84ED76F8E574F218000CA359B620CA4E28CC5A2276396E1BA748D5EBF64'
$ea35ZhHash = '572FB1B9A2FB724CB4476E921ECD4311F1A3AA6E632BA9E2719E9BB9CB8EA896'
$ea36ZhHash = '2C4E00AD929BE07B88C18C75A21A92744BABD1A9D1E3F2A39DA1118D2F62E1D0'
$appId = '5246700'
$exeHash = '7E5D74F3EEF845D8E0463D6E323AB0C2CA26F0352F350731D427FFAA117CB9B5'
$packHash = '96AF8AF6FB6D2A5A70C0E546B81A385EEBB2C56217DB2D5A9FE850A44C1C6C14'
$recordName = '.defilade-ea-bundle.json'

function Get-SteamHomes {
    $homes = @()
    foreach ($key in 'HKCU:\Software\Valve\Steam','HKLM:\SOFTWARE\WOW6432Node\Valve\Steam','HKLM:\SOFTWARE\Valve\Steam') {
        $entry = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if ($entry) {
            foreach ($name in 'SteamPath','InstallPath') {
                if ($entry.PSObject.Properties[$name]) { $homes += $entry.$name }
            }
        }
    }
    $programs = [Environment]::GetFolderPath('ProgramFilesX86')
    if ($programs) { $homes += [IO.Path]::Combine($programs,'Steam') }
    return $homes | Where-Object {$_} | Sort-Object -Unique
}

function Get-RetailGamePath {
    $hint = '在 Steam 中右键 Defilade → 管理 → 浏览本地文件。将正式版文件夹或其中的 Defilade.exe 拖到对应的批处理文件上。'
    if ($GameDir) {
        $item = Get-Item -LiteralPath $GameDir -Force -ErrorAction SilentlyContinue
        if ($item -and $item.PSIsContainer) {return $item.FullName}
        if ($item -is [IO.FileInfo] -and $item.Name -ieq 'Defilade.exe') {return $item.DirectoryName}
        throw "指定的游戏路径不可用。$hint"
    }
    # Steam retains paths to unmounted drives. Join-Path resolves the drive
    # before Test-Path can reject it, so only use IO paths during discovery.
    $libraries = @()
    foreach ($homeDir in Get-SteamHomes) {
        if (-not [IO.Directory]::Exists($homeDir)) {continue}
        $libraries += $homeDir
        $vdf = [IO.Path]::Combine($homeDir,'steamapps\libraryfolders.vdf')
        if (-not [IO.File]::Exists($vdf)) {continue}
        try { $lines = [IO.File]::ReadAllLines($vdf) }
        catch { Write-Warning '有一个 Steam 库列表无法读取，继续查找其他位置。'; continue }
        foreach ($line in $lines) {
            if ($line -match '^\s*"(?:path|\d+)"\s+"([^"]+)"') { $libraries += $Matches[1].Replace('\\','\') }
        }
    }
    $found = @()
    foreach ($lib in ($libraries | Sort-Object -Unique)) {
        if (-not [IO.Directory]::Exists($lib)) {continue}
        $base = [IO.Path]::Combine($lib,'steamapps')
        $acf = [IO.Path]::Combine($base,'appmanifest_5246700.acf')
        if (-not [IO.File]::Exists($acf)) {continue}
        try { $source = [IO.File]::ReadAllText($acf) }
        catch { Write-Warning '有一个 Steam 游戏清单无法读取，继续查找其他位置。'; continue }
        if ($source -notmatch '"appid"\s+"5246700"' -or $source -notmatch '"installdir"\s+"([^"\\/:*?<>|]+)"') {continue}
        $folder = $Matches[1]
        if ($folder -in @('.','..') -or $folder -match '[. ]$') {continue}
        $dir = [IO.Path]::Combine($base,'common',$folder)
        if ([IO.File]::Exists([IO.Path]::Combine($dir,'Defilade.exe')) -and [IO.File]::Exists([IO.Path]::Combine($dir,'Defilade.pck'))) {
            $found += [IO.Path]::GetFullPath($dir)
        }
    }
    $choices = @($found | Sort-Object -Unique)
    if ($choices.Count -eq 0) { throw "未找到可用的正式版。请检查游戏所在磁盘是否已连接。$hint" }
    if ($choices.Count -gt 1) { throw "找到多个正式版目录，请手动选择。$hint" }
    return $choices[0]
}

function Get-FileDigest([string]$File) {
    return (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash
}

function Assert-PlainPath([string]$Path) {
    if (Test-Path -LiteralPath $Path) {
        $p = Get-Item -LiteralPath $Path -Force
        if (($p.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {throw "跳过链接或重解析点 $Path"}
    }
}

function Get-PayloadPath([string]$Base,[string]$Relative) {
    if ($Relative -notmatch '^(mods/[^/]+/.+|Defilade-zh-CN/settings\.cfg|icudt_godot\.dat|avrt\.dll)$' -or
        $Relative -match '[\\:*?"<>|]|(^|/)\.{1,2}(/|$)|[ .](/|$)|//') {throw "清单中存在异常路径 $Relative"}
    $path = $Base
    foreach ($part in $Relative.Split('/')) {
        $path = Join-Path $path $part
        Assert-PlainPath $path
    }
    $full = [IO.Path]::GetFullPath($path)
    if (-not $full.StartsWith($Base.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) {throw '超出游戏目录'}
    if (Test-Path -LiteralPath $full -PathType Container) {throw "预期为文件，实际为目录 $full"}
    return $full
}

function Test-RetailCompatibility([string]$Root, $Package) {
    # Only the verified engine and probe are run. No installed mods or user settings.
    $runtime = @{
        'Defilade.exe' = $exeHash
        'steam_api64.dll' = '8DE54D32508E216C9135B8BF025749243D44E404C1C22A8E5FE35ACECABE7A9C'
        'libsentry.windows.release.x86_64.dll' = 'FFE77C03E570968B34F0302503927BAD00912E9FE2CE52B46B8C65080199D7C8'
        'libgodotsteam.windows.template_release.x86_64.dll' = '6535AF56D325AF0FFF52DBB5DE3703D110BB430FDEF4E3026D7ECE617270E530'
    }
    $mode = if ($Package.version.EndsWith('-ZH')) {'ZH'} else {'Full'}
    $files = @('avrt.dll','Defilade-zh-CN/settings.cfg','mods/community_zh/compatibility.gd')
    if ($mode -eq 'Full') {
        $files += 'mods/defilade_lan/native_overlay.json','mods/direct_range/weapon_balance.json','mods/defilade_lan/network_files.json'
    }
    $work = Join-Path $Root ('.defilade-check-' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($work)
    try {
        foreach ($key in $runtime.Keys) {
            $src = Join-Path $Root $key
            Assert-PlainPath $src
            $dst = Join-Path $work $key
            [IO.File]::Copy($src,$dst)
            if ((Get-FileDigest $dst) -ne $runtime[$key]) {throw "游戏运行库已变化，需重新适配 $key"}
        }
        foreach ($key in $files) {
            $entry = @($Package.files | Where-Object { $_.path -eq $key })
            $src = Get-PayloadPath (Join-Path $PSScriptRoot 'game') $key
            $dst = Join-Path $work ($key.Replace('compatibility.gd','main.gd'))
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst))
            [IO.File]::Copy($src,$dst)
            if ($entry.Count -ne 1 -or (Get-FileDigest $dst) -ne $entry[0].sha256) {throw "检查组件损坏 $key"}
        }
        $pck = Join-Path $Root 'Defilade.pck'
        $localPack = Join-Path $work 'Defilade.pck'
        try {
            New-Item -ItemType HardLink -Path $localPack -Target $pck -ErrorAction Stop | Out-Null
        } catch {
            Write-Host '当前磁盘不支持硬链接，临时复制资源包需要约 6 GB 可用空间。'
            [IO.File]::Copy($pck,$localPack)
        }
        $start = [Diagnostics.ProcessStartInfo]::new()
        $start.FileName = Join-Path $work 'Defilade.exe'
        $start.WorkingDirectory = $work
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.WindowStyle = 'Hidden'
        $start.Arguments = '--headless --audio-driver Dummy --quit-after 1 --log-file check.log'
        $start.EnvironmentVariables['APPDATA'] = $work
        $start.EnvironmentVariables['LOCALAPPDATA'] = $work
        $start.EnvironmentVariables['DEFILADE_COMPAT_CHECK'] = $mode
        $start.EnvironmentVariables['SteamAppId'] = $appId
        $proc = [Diagnostics.Process]::Start($start)
        if (-not $proc.WaitForExit(150000)) {
            $proc.Kill()
            $proc.WaitForExit()
            throw '兼容检查超时，请关闭游戏后重试。'
        }
        $report = Join-Path $work 'mods/compat-result.txt'
        if ($proc.ExitCode -ne 0 -or -not [IO.File]::Exists($report)) {throw '游戏未完成兼容检查。请验证 Steam 文件或等待适配。'}
        $result = [IO.File]::ReadAllText($report)
        if ($result -notmatch '^OK 0\.1\.\d+ .+') {throw "无法自动适配。$result"}
        Write-Host "自动兼容检查通过，游戏 $($result.Substring(3))。"
    } finally {
        if ([IO.Path]::GetDirectoryName($work) -eq $Root -and [IO.Path]::GetFileName($work) -match '^\.defilade-check-[a-f0-9]{32}$') {
            Assert-PlainPath $work
            [IO.Directory]::Delete($work,$true)
        }
    }
}

function Assert-RetailVersion([string]$Root, $Package) {
    $exe = Join-Path $Root 'Defilade.exe'
    $pck = Join-Path $Root 'Defilade.pck'
    Assert-PlainPath $exe
    Assert-PlainPath $pck
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf) -or -not (Test-Path -LiteralPath $pck -PathType Leaf)) {throw '缺少正式版 EXE 或 PCK。'}
    if ($Action -eq 'Uninstall') {return}
    if ((Get-FileDigest $exe) -ne $exeHash) {
        $actual = ''
        $acf = [IO.Path]::GetFullPath([IO.Path]::Combine($Root,'..\..\appmanifest_5246700.acf'))
        if ([IO.File]::Exists($acf)) {
            try {
                $meta = [IO.File]::ReadAllText($acf)
                if ($meta -match '"installdir"\s+"([^"]+)"' -and $Matches[1] -eq [IO.Path]::GetFileName($Root) -and $meta -match '"buildid"\s+"(\d+)"') {
                    $actual = "Steam 清单显示构建 $($Matches[1])。"
                }
            } catch { Write-Verbose '无法读取 Steam 构建号。' }
        }
        throw "${actual}游戏文件与本包支持的 v0.1.247（构建 27469861）不符。请确认更新已完成，核对整合包版本，构建号相同则在 Steam 验证游戏文件完整性。未修改游戏文件。"
    }
    Write-Host '正在核对正式版游戏资源。'
    if ((Get-Item -LiteralPath $pck).Length -eq 6355710956L -and (Get-FileDigest $pck) -eq $packHash) {return}
    Write-Host '发现不同的资源包，正在用临时副本检查兼容性，请稍候。'
    Test-RetailCompatibility $Root $Package
}

function New-ParentFolders([string]$File) {
    $folder = [IO.Path]::GetDirectoryName($File)
    $missing = @()
    while ($folder -ne $root -and -not (Test-Path -LiteralPath $folder)) {
        $missing += $folder
        $folder = [IO.Path]::GetDirectoryName($folder)
    }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($File))
    foreach ($newFolder in $missing) { $made[$newFolder] = $true }
}

function Remove-EmptyCreatedFolders([hashtable]$Directories) {
    foreach ($dir in ($Directories.Keys | Sort-Object Length -Descending)) {
        if (-not $dir.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)) {continue}
        Assert-PlainPath $dir
        if ((Test-Path -LiteralPath $dir -PathType Container) -and [IO.Directory]::GetFileSystemEntries($dir).Count -eq 0) {
            [IO.Directory]::Delete($dir,$false)
        }
    }
}

function Invoke-EABundle {
    $manifest = Join-Path $PSScriptRoot 'payload.json'
    if ((Get-FileDigest $manifest) -ne $manifestHash) {throw '整合包文件清单错误，请重新完整解压。'}
    $pack = [IO.File]::ReadAllText($manifest) | ConvertFrom-Json
    if ($pack.appid -ne $appId -or $pack.files.Count -eq 0) {throw '文件清单与正式版不匹配。'}
    $root = (Get-RetailGamePath).TrimEnd('\')
    Assert-PlainPath $root
    Write-Host "Defilade EA  $($pack.version)   $root"
    Assert-RetailVersion $root $pack
    if ($Action -eq 'Inspect') {Write-Host '已确认游戏版本。未改动游戏目录。';return}
    $record = Join-Path $root $recordName
    Assert-PlainPath $record
    if ($Action -ne 'Verify') {
        foreach ($p in Get-Process -Name Defilade -ErrorAction SilentlyContinue) {
            if (-not $p.Path -or $p.Path -eq (Join-Path $root 'Defilade.exe')) {throw '请先关闭正式版游戏再进行操作。'}
        }
    }
    $known = @{}
    $made = @{}
    $original = @{}
    $newFiles = @()
    $removeFiles = @()
    $updates = @()
    $upgradeKey = ''
    $owned = @{}
    $hasRecord = Test-Path -LiteralPath $record -PathType Leaf
    if ($hasRecord) {
        $status = [IO.File]::ReadAllText($record) | ConvertFrom-Json
        # Accept only previously owned files from explicitly recognized builds.
        if ($Action -eq 'Install' -and $pack.version -eq '1.0.0-EA.3.8') {
            if ($status.manifest -eq $ea3PreviewHash) {$upgradeKey = 'ea3'}
            elseif ($status.manifest -eq $ea31Hash) {$upgradeKey = 'ea31'}
            elseif ($status.manifest -eq $ea31F8Hash) {$upgradeKey = 'ea31f8'}
            elseif ($status.manifest -eq $ea32Hash) {$upgradeKey = 'ea32'}
            elseif ($status.manifest -eq $ea32MapHash) {$upgradeKey = 'ea32map'}
            elseif ($status.manifest -eq $ea33Hash) {$upgradeKey = 'ea33'}
            elseif ($status.manifest -eq $ea34Hash) {$upgradeKey = 'ea34'}
            elseif ($status.manifest -eq $ea35Hash) {$upgradeKey = 'ea35'}
            elseif ($status.manifest -eq $ea36Hash) {$upgradeKey = 'ea36'}
            elseif ($status.manifest -eq $ea37OriginalHash) {$upgradeKey = 'ea37original'}
            elseif ($status.manifest -eq $ea37ResearchOffHash) {$upgradeKey = 'ea37off'}
            elseif ($status.manifest -eq $ea37Hash) {$upgradeKey = 'ea37'}
        } elseif ($Action -eq 'Install' -and $pack.version -eq '1.0.0-EA.3.8-ZH') {
            if ($status.manifest -eq $ea33ZhHash) {$upgradeKey = 'ea33'}
            elseif ($status.manifest -eq $ea34ZhHash) {$upgradeKey = 'ea34'}
            elseif ($status.manifest -eq $ea35ZhHash) {$upgradeKey = 'ea35'}
            elseif ($status.manifest -eq $ea36ZhHash) {$upgradeKey = 'ea36'}
            elseif ($status.manifest -eq $ea37ZhHash) {$upgradeKey = 'ea37'}
        }
        if ($status.appid -ne $appId -or ($status.manifest -ne $manifestHash -and -not $upgradeKey)) {throw '已有不同版本的正式版整合包，请先使用对应版本卸载。'}
        foreach ($key in $status.paths) {$original[$key]=$true}
        foreach ($key in $status.folders) {$known[$key]=$true}
    } elseif ($Action -ne 'Install') {throw '没有找到本版本的安装记录。未改动文件。'}
    $source = Join-Path $PSScriptRoot 'game'
    Assert-PlainPath $source
    foreach ($item in $pack.files) {
        $key = [string]$item.path
        $dst = Get-PayloadPath $root $key
        $present = Test-Path -LiteralPath $dst -PathType Leaf
        $previouslyOwned = $original.ContainsKey($key)
        $isConfig = $key -match '/(mod|balance|settings)\.cfg$'
        if ($previouslyOwned) {
            $folder = [IO.Path]::GetDirectoryName($dst)
            while ($folder -ne $root) {
                if ($known.ContainsKey($folder.Substring($root.Length+1))) {$made[$folder] = $true}
                $folder = [IO.Path]::GetDirectoryName($folder)
            }
        }
        if ($Action -eq 'Uninstall') {
            if ($previouslyOwned -and $present) {
                if ((Get-FileDigest $dst) -eq $item.sha256) {$removeFiles += $dst}
                else {Write-Host "保留已修改文件  $key"}
            }
            continue
        }
        $src = Get-PayloadPath $source $key
        if ((Get-FileDigest $src) -ne $item.sha256) {throw "解压文件缺失或损坏  $key"}
        if ($present -and $isConfig) {
            if ($previouslyOwned) {$owned[$key] = $true}
            # Only migrate the previously installed, byte-identical stock research setting.
            if ($key -ne 'mods/vehicle_research/mod.cfg' -or -not $previouslyOwned -or -not $upgradeKey -or
                -not $item.PSObject.Properties[$upgradeKey] -or (Get-FileDigest $dst) -ne $item.$upgradeKey) {
                continue
            }
            Write-Host '载具研究已改为默认关闭。如需开启，请在 F10 模组管理器中勾选并保存。'
        }
        if ($present -and -not $previouslyOwned) {throw "发现其他版本或已有同名文件，未覆盖  $key"}
        if ($present) {
            $current = Get-FileDigest $dst
            if ($current -ne $item.sha256) {
                if (-not $upgradeKey -or -not $item.PSObject.Properties[$upgradeKey] -or $current -ne $item.$upgradeKey) {
                    throw "文件已被修改，未覆盖  $key"
                }
                $updates += $dst
                $present = $false
            }
        }
        if (-not $present) {
            if ($Action -eq 'Verify') {throw "安装文件缺失  $key"}
            $newFiles += [pscustomobject]@{Source=$src; Target=$dst; Digest=$item.sha256}
        }
        $owned[$key] = $true
    }
    if ($Action -eq 'Verify') {Write-Host '整合包校验通过，保留本地配置。';return}
    if ($Action -eq 'Uninstall') {
        # Move only known unmodified files, then drop the ownership record.
        $quarantine = Join-Path $root ('.defilade-ea-stage-' + [Guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($quarantine)
        $moved = @{}
        try {
            foreach ($dst in $removeFiles) {
                $tmp = Join-Path $quarantine ([string]$moved.Count)
                Move-Item -LiteralPath $dst -Destination $tmp
                $moved[$tmp] = $dst
            }
            Remove-Item -LiteralPath $record
        } catch {
            foreach ($tmp in $moved.Keys) {Move-Item -LiteralPath $tmp -Destination $moved[$tmp]}
            [IO.Directory]::Delete($quarantine,$false)
            throw
        }
        foreach ($tmp in $moved.Keys) {Remove-Item -LiteralPath $tmp}
        [IO.Directory]::Delete($quarantine,$false)
        Remove-EmptyCreatedFolders $made
        Write-Host "已卸载 $($moved.Count) 个文件。保留其他模组、已修改的文件和存档。"
        return
    }
    if ($hasRecord -and $newFiles.Count -eq 0 -and -not $upgradeKey) {
        Write-Host '已经安装本版本，校验通过，未覆盖配置。'
        return
    }
    $created = @()
    $backups = @{}
    $tempRecord = $record + '.' + [Guid]::NewGuid().ToString('N')
    try {
        foreach ($dst in $updates) {
            $backup = $tempRecord + '.' + $backups.Count
            Move-Item -LiteralPath $dst -Destination $backup
            $backups[$backup] = $dst
        }
        foreach ($copy in $newFiles) {
            New-ParentFolders $copy.Target
            [IO.File]::Copy($copy.Source,$copy.Target,$false)
            $created += $copy.Target
            if ((Get-FileDigest $copy.Target) -ne $copy.Digest) {throw "写入校验失败  $($copy.Target)"}
        }
        $state = [ordered]@{
            appid=$appId; version=$pack.version; manifest=$manifestHash
            paths=@($owned.Keys | Sort-Object)
            folders=@($made.Keys | ForEach-Object {$_.Substring($root.Length+1)} | Sort-Object)
        }
        [IO.File]::WriteAllText($tempRecord,($state | ConvertTo-Json -Depth 4),[Text.Encoding]::UTF8)
        if ($hasRecord) {
            [IO.File]::Replace($tempRecord,$record,[System.Management.Automation.Language.NullString]::Value)
        } else {
            [IO.File]::Move($tempRecord,$record)
        }
    } catch {
        if (Test-Path -LiteralPath $tempRecord) {Remove-Item -LiteralPath $tempRecord}
        foreach ($target in $created) {Remove-Item -LiteralPath $target}
        foreach ($backup in $backups.Keys) {Move-Item -LiteralPath $backup -Destination $backups[$backup]}
        Remove-EmptyCreatedFolders $made
        throw
    }
    foreach ($backup in $backups.Keys) {Remove-Item -LiteralPath $backup}
    if ($upgradeKey) {Write-Host '已升级到 EA.3.8，原有配置已保留。'}
    Write-Host "安装完成，写入 $($created.Count) 个文件。请从 Steam 启动正式版，在语言设置中选择简体中文。"
}

try {
    Invoke-EABundle
    exit 0
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
}

