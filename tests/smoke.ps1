#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$script = Join-Path (Split-Path -Parent $PSScriptRoot) 'phoenix-hevc-fix.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ('phoenix-fix-test-' + [Guid]::NewGuid().ToString('N'))
$oldLocalAppData = $env:LOCALAPPDATA
$cacheDir = Join-Path $root 'Discord\phoenix'
$path = Join-Path $cacheDir 'hw-caps-v1.json'
New-Item $cacheDir -ItemType Directory -Force | Out-Null
$env:LOCALAPPDATA = $root
try {
    # Synthetic test only. No real log, account information or device identifier beyond tested PCI values.
    $fixture = @'
{"schema":4,"key":"1002:67df:test-driver","answers":[{"adapter":{"vendor_id":4098,"device_id":26591},"capability":{"direction":"decode","codec":"hevc","via":"dxva","profile":"main"},"hardware":true},{"capability":{"direction":"encode","codec":"hevc"},"hardware":true}],"encoders":{"found":[["amd-dx11","H265"],["amd-dx11","H264"]],"limits":{"test":true}},"decoders":[{"backend":"helper","adapter":null,"value":{"decoders":[{"backend":"mf","vendor_id":4098,"device_id":26591,"codecs":["H265","H264"],"playback":{"H264":{"outcome":"works"},"H265":{"outcome":"works"}},"dxva_hevc":{"main":true,"main10":true}}]}}]}
'@
    [IO.File]::WriteAllText($path, $fixture)
    $originalHash = (Get-FileHash $path).Hash
    if ((& $script -Action Check) -ne 'YES') { throw 'Automatic discovery failed' }
    if ((& $script -Action Check -CachePath $path) -ne 'YES') { throw 'Initial check failed' }
    $secondDir = Join-Path $root 'DiscordPhoenix\cache'
    New-Item $secondDir -ItemType Directory -Force | Out-Null
    $second = Join-Path $secondDir 'hw-caps-v1.json'
    [IO.File]::WriteAllText($second, $fixture)
    $ambiguousRejected = $false
    try { & $script -Action Status -NoPrompt | Out-Null } catch { $ambiguousRejected = $_.Exception.Message -like '*Multiple caches found*' }
    if (-not $ambiguousRejected) { throw 'Unattended discovery did not reject ambiguous caches' }
    if ((& $script -Action Check -CachePath $path) -ne 'YES') { throw 'Explicit cache selection failed' }
    Remove-Item -LiteralPath $second -Force
    & $script -Action Apply -CachePath $path -WhatIf
    if ((Get-FileHash $path).Hash -ne $originalHash) { throw 'WhatIf modified cache' }
    & $script -Action Apply -CachePath $path
    if ((& $script -Action Check -CachePath $path) -ne 'NO') { throw 'HEVC remains advertised' }
    $data = Get-Content $path -Raw | ConvertFrom-Json
    $original = $fixture | ConvertFrom-Json
    if (($data.encoders | ConvertTo-Json -Compress -Depth 100) -ne ($original.encoders | ConvertTo-Json -Compress -Depth 100)) { throw 'Encoders were changed' }
    if ($data.answers[1].hardware -ne $true -or $data.decoders[0].value.decoders[0].codecs[0] -ne 'H264' -or -not (Get-Item $path).IsReadOnly) { throw 'Unexpected decoder/attribute change' }
    & $script -Action Apply -CachePath $path
    & $script -Action Restore -CachePath $path
    if ((Get-FileHash $path).Hash -ne $originalHash -or (Get-Item $path).IsReadOnly) { throw 'Restore is not byte-exact' }
    'PASS: check, what-if, apply, idempotency, encoder preservation, restore'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
    if (Test-Path $path) { (Get-Item $path).IsReadOnly = $false }
    Remove-Item $root -Recurse -Force
}
