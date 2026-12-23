#requires -Version 5.1
<#
.SYNOPSIS
  Inspect, disable or restore cached HEVC hardware-decoding capabilities for Discord Phoenix.
.DESCRIPTION
  Experimental Windows workaround. Only edits the local Phoenix hardware capability JSON.
  Close Discord completely before applying or restoring the fix. No elevation is required.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('Status','Check','Apply','Restore')]
    [string]$Action = 'Status',
    [string]$CachePath,
    [switch]$AllowUntestedGpu,
    [switch]$NoPrompt
)
$ErrorActionPreference = 'Stop'

function Find-Cache {
    if ($CachePath) {
        $item = Get-Item -LiteralPath $CachePath
        if ($item.PSIsContainer -or $item.Name -ne 'hw-caps-v1.json') {
            throw 'CachePath must point to an existing hw-caps-v1.json file.'
        }
        return $item.FullName
    }
    if (-not $env:LOCALAPPDATA) { throw 'LOCALAPPDATA is not available.' }
    $roots = @('Discord','DiscordPTB','DiscordCanary','DiscordDevelopment','DiscordPhoenix','Discord-PhoenixData')
    $hits = @(@(
        foreach ($root in $roots) {
            $dir = Join-Path $env:LOCALAPPDATA $root
            if (Test-Path -LiteralPath $dir -PathType Container) {
                Get-ChildItem -LiteralPath $dir -File -Filter 'hw-caps-v1.json' -Recurse -Depth 4 -ErrorAction SilentlyContinue |
                    Select-Object -ExpandProperty FullName
            }
        }
    ) | Sort-Object -Unique)
    if (@($hits).Count -eq 0) { throw 'Phoenix cache not found. Open Phoenix, watch a stream, then retry. You can also specify -CachePath.' }
    if (@($hits).Count -gt 1) {
        if ($NoPrompt -or $Action -eq 'Check') {
            throw ('Multiple caches found. Select one with -CachePath:' + [Environment]::NewLine + ($hits -join [Environment]::NewLine))
        }
        Write-Host 'Multiple Phoenix caches found. Select the one used by your current Discord installation:'
        for ($i = 0; $i -lt $hits.Count; $i++) {
            Write-Host ('  {0}. {1}' -f ($i + 1), $hits[$i])
        }
        Write-Host 'Enter 0 to cancel without making any changes.'
        $choice = 0
        $selection = Read-Host 'Select cache number'
        if (-not [int]::TryParse($selection, [ref]$choice) -or $choice -lt 1 -or $choice -gt $hits.Count) {
            throw 'No valid cache selected. No changes were made.'
        }
        return $hits[$choice - 1]
    }
    return $hits[0]
}

function Read-Cache([string]$Path) {
    $data = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    if ($data.schema -ne 4 -or -not $data.key -or $null -eq $data.answers -or $null -eq $data.decoders -or $null -eq $data.encoders) {
        throw 'Unsupported or incomplete cache schema. No changes were made.'
    }
    $decoders = @($data.decoders | ForEach-Object { $_.value.decoders } | Where-Object { $null -ne $_ })
    if ($decoders.Count -eq 0 -or @($decoders | Where-Object { $null -eq $_.codecs -or $null -eq $_.playback -or $null -eq $_.dxva_hevc -or $null -eq $_.dxva_hevc.main -or $null -eq $_.dxva_hevc.main10 }).Count -gt 0) {
        throw 'Unexpected decoder cache layout. No changes were made.'
    }
    return $data
}

function Test-HevcEnabled($Data) {
    foreach ($a in $Data.answers) {
        if ($a.capability.direction -eq 'decode' -and $a.capability.codec -eq 'hevc' -and $a.hardware -eq $true) { return $true }
    }
    foreach ($entry in $Data.decoders) {
        foreach ($d in $entry.value.decoders) {
            if ($d.codecs -contains 'H265' -or $d.dxva_hevc.main -eq $true -or $d.dxva_hevc.main10 -eq $true -or $null -ne $d.playback.PSObject.Properties['H265']) { return $true }
        }
    }
    return $false
}

function Assert-DiscordClosed {
    $running = @(Get-Process -Name Discord,DiscordPTB,DiscordCanary,DiscordDevelopment,DiscordPhoenix,video-codec-probe -ErrorAction SilentlyContinue)
    if ($running.Count -gt 0) { throw 'Close Discord completely, including its system tray icon, before changing the cache.' }
}

function Write-CacheAtomic([string]$Path, [string]$Content, [bool]$ReadOnly) {
    $temp = "$Path.hevc-fix.$([Guid]::NewGuid().ToString('N')).tmp"
    $wasReadOnly = (Get-Item -LiteralPath $Path).IsReadOnly
    try {
        [IO.File]::WriteAllText($temp, $Content, (New-Object System.Text.UTF8Encoding($false)))
        (Get-Item -LiteralPath $Path).IsReadOnly = $false
        [IO.File]::Replace($temp, $Path, [NullString]::Value)
        (Get-Item -LiteralPath $Path).IsReadOnly = $ReadOnly
    } catch {
        if (Test-Path -LiteralPath $Path) { (Get-Item -LiteralPath $Path).IsReadOnly = $wasReadOnly }
        throw
    } finally {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
    }
}

$p = Find-Cache
$data = Read-Cache $p
$backup = "$p.hevc-fix.bak"
$metaPath = "$p.hevc-fix.meta.json"
$enabled = Test-HevcEnabled $data

if ($Action -eq 'Check') {
    if ($enabled) { 'YES' } else { 'NO' }
    return
}
if ($Action -eq 'Status') {
    [pscustomobject]@{
        CachePath = $p
        Schema = $data.schema
        HevcHardwareAdvertised = $enabled
        ReadOnly = (Get-Item -LiteralPath $p).IsReadOnly
        BackupPresent = (Test-Path -LiteralPath $backup) -and (Test-Path -LiteralPath $metaPath)
    }
    return
}

Assert-DiscordClosed
if ($Action -eq 'Restore') {
    if (-not (Test-Path -LiteralPath $backup) -or -not (Test-Path -LiteralPath $metaPath)) {
        throw 'No backup created by this tool exists. Do not restore an unrelated cache.'
    }
    $meta = Get-Content -LiteralPath $metaPath -Raw | ConvertFrom-Json
    $original = Read-Cache $backup
    if ($original.key -ne $data.key -or $meta.key -ne $data.key -or $meta.originalReadOnly -isnot [bool] -or (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne $meta.sha256) {
        throw 'Backup does not match the current cache or its integrity check failed. No changes were made.'
    }
    if ($PSCmdlet.ShouldProcess($p, 'Restore original cache and its read-only state')) {
        # Same-directory replacement, using exact original bytes.
        $temp = "$p.restore.$([Guid]::NewGuid().ToString('N')).tmp"
        $wasReadOnly = (Get-Item -LiteralPath $p).IsReadOnly
        try {
            [IO.File]::Copy($backup, $temp, $false)
            (Get-Item -LiteralPath $p).IsReadOnly = $false
            [IO.File]::Replace($temp, $p, [NullString]::Value)
            (Get-Item -LiteralPath $p).IsReadOnly = $meta.originalReadOnly
        } catch {
            if (Test-Path -LiteralPath $p) { (Get-Item -LiteralPath $p).IsReadOnly = $wasReadOnly }
            throw
        } finally {
            if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
        }
        'Restored original cache. Start Discord normally. Backup retained.'
    }
    return
}

if (-not $enabled) { 'HEVC already disabled in the cache. Nothing changed.'; return }
if ($data.key -notmatch '^1002:67df:') {
    if (-not $AllowUntestedGpu) { throw 'This GPU/cache key is not the tested AMD Polaris device (1002:67df). Use -AllowUntestedGpu only after reviewing the limitations.' }
    Write-Warning 'Applying to an untested GPU or cache key.'
}
$beforeEncoders = $data.encoders | ConvertTo-Json -Compress -Depth 100
foreach ($a in $data.answers) {
    if ($a.capability.direction -eq 'decode' -and $a.capability.codec -eq 'hevc') { $a.hardware = $false }
}
foreach ($entry in $data.decoders) {
    foreach ($d in $entry.value.decoders) {
        $d.codecs = @($d.codecs | Where-Object { $_ -ne 'H265' })
        if ($null -ne $d.playback.PSObject.Properties['H265']) { $d.playback.PSObject.Properties.Remove('H265') }
        $d.dxva_hevc.main = $false
        $d.dxva_hevc.main10 = $false
    }
}
if ((Test-HevcEnabled $data) -or ($data.encoders | ConvertTo-Json -Compress -Depth 100) -ne $beforeEncoders) { throw 'Validation failed. No changes were made.' }
$modified = $data | ConvertTo-Json -Depth 100 -Compress
if ($PSCmdlet.ShouldProcess($p, 'Back up and disable cached HEVC hardware decoding')) {
    if ((Test-Path -LiteralPath $backup) -or (Test-Path -LiteralPath $metaPath)) {
        if (-not (Test-Path -LiteralPath $backup) -or -not (Test-Path -LiteralPath $metaPath)) { throw 'Incomplete existing backup. Review it before retrying.' }
        $meta = Get-Content -LiteralPath $metaPath -Raw | ConvertFrom-Json
        $original = Read-Cache $backup
        if ($original.key -ne $data.key -or $meta.key -ne $data.key -or (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash -ne $meta.sha256) { throw 'Existing backup is stale or corrupted. It will not be overwritten.' }
    } else {
        [IO.File]::Copy($p, $backup, $false)
        $meta = @{key = $data.key; originalReadOnly = (Get-Item -LiteralPath $p).IsReadOnly; sha256 = (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash}
        [IO.File]::WriteAllText($metaPath, ($meta | ConvertTo-Json -Compress))
    }
    Write-CacheAtomic $p $modified $true
    if (Test-HevcEnabled (Read-Cache $p)) { throw 'Post-write validation failed. Restore the backup before restarting Discord.' }
    'Applied. Start Discord normally and test an incoming stream. No PC restart required.'
}
