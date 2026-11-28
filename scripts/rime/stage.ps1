<#
  Assemble what Dianmo needs at runtime for the Rime engine into <Out>:

    powershell -ExecutionPolicy Bypass -File stage.ps1 -Out <dir> [-Arch x64|arm64] [-Data <dir>] [-Probe <probe.exe>] [-Verify]

  Result (only runtime files; dictionary sources are not shipped):
    <Out>\rime.dll
    <Out>\data\rime\build\        precompiled schemas + dictionaries (*.schema.yaml, *.bin, default.yaml)
    <Out>\data\rime\lua\          rime-ice Lua scripts + lunar.db
    <Out>\data\rime\opencc\       emoji + Simplified->Traditional
    <Out>\data\rime\custom_phrase.txt, en_dicts\cn_en*.txt
                                  (plain-text dictionaries librime reads directly from the shared dir)
    <Out>\data\rime\*.schema.yaml, default*.yaml, symbols_*.yaml
                                  schema sources (~0.3 MB), only read when the user turns on fuzzy
                                  pinyin (dianmo.exe --deploy-user rebuilds those schemas)
    <Out>\data\rime\RIME_ICE_COMMIT

  <Data> is what scripts\rime\fetch.ps1 produced. The precompiled set lives in <Data>\rime\build:
  - with -Probe, it is rebuilt when missing or older than any source file (probe.exe deploy <Data>\rime);
  - without -Probe, an existing up-to-date build\ is required.
  -Verify (needs -Probe) runs `probe run` against the staged copy.
  <Out>\data\rime is replaced; nothing else in <Out> is touched.
#>
param(
  [Parameter(Mandatory = $true)][string]$Out,
  [string]$Data = '',
  [string]$Probe = '',
  [switch]$Verify,
  [ValidateSet('x64', 'arm64')][string]$Arch = $(if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'arm64' } else { 'x64' })
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

if (-not $Data) {
  $Data = if ($Arch -eq 'arm64') { 'C:\dev\dianmo-data-arm64' } else { 'C:\dev\dianmo-data' }
}
$dll = Join-Path $Data 'librime\rime.dll'
$shared = Join-Path $Data 'rime'
$build = Join-Path $shared 'build'
foreach ($p in $dll, (Join-Path $shared 'default.yaml'), (Join-Path $shared 'default.custom.yaml')) {
  if (-not (Test-Path $p)) { throw "missing $p (run scripts\rime\fetch.ps1 -RepoData <repo>\data\rime first)" }
}
# A reused -Data override must contain the requested runtime.
$pe = [IO.BinaryReader]::new([IO.File]::OpenRead($dll))
try {
  $pe.BaseStream.Position = 0x3c
  $pe.BaseStream.Position = $pe.ReadUInt32()
  $expected = if ($Arch -eq 'arm64') { 0xaa64 } else { 0x8664 }
  if ($pe.ReadUInt32() -ne 0x4550 -or $pe.ReadUInt16() -ne $expected) { throw "$dll is not a Windows $Arch DLL" }
} finally {
  $pe.Dispose()
}
if ($Probe -and -not (Test-Path $Probe)) { throw "probe not found: $Probe" }

# Runs a console exe at below-normal priority, output to this console; throws on failure.
function Invoke-Low([string]$Exe, [string[]]$Arguments) {
  $quoted = ($Arguments | ForEach-Object { '"' + $_ + '"' }) -join ' '
  $ErrorActionPreference = 'Continue'
  cmd /c "start `"`" /belownormal /b /wait `"$Exe`" $quoted 2>&1"
  $code = $LASTEXITCODE
  $ErrorActionPreference = 'Stop'
  if ($code -ne 0) { throw "$Exe failed (exit $code)" }
}

# One stager at a time (deploy rewrites <Data>\rime\build in place).
$mutex = New-Object Threading.Mutex($false, 'Local\DianmoRimeStage')
[void]$mutex.WaitOne()
try {
  # ---- precompiled build\ ---------------------------------------------------------------------
  $stamp = Join-Path $build 'default.yaml'
  $sources = Get-ChildItem $shared -Recurse -File -Include *.yaml, *.txt |
    Where-Object { $_.FullName -notlike "$build\*" }
  # 1.17 (x64) writes Prism/4.0, 1.18 (ARM64) requires Prism/5.0.
  $prism = Join-Path $build 'rime_ice.prism.bin'
  $stale = -not (Test-Path $stamp) -or -not (Test-Path $prism)
  if (-not $stale) {
    $format = if ($Arch -eq 'arm64') { 'Rime::Prism/5.0' } else { 'Rime::Prism/4.0' }
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($prism))
    try {
      $stale = [Text.Encoding]::ASCII.GetString($reader.ReadBytes($format.Length)) -ne $format
    } finally {
      $reader.Dispose()
    }
  }
  if (-not $stale) {
    $built = (Get-Item $stamp).LastWriteTimeUtc
    $newer = $sources | Where-Object { $_.LastWriteTimeUtc -gt $built } | Select-Object -First 1
    if ($newer) { $stale = $true; "build\ is older than $($newer.Name)" }
  }
  if ($stale) {
    if (-not $Probe) { throw "$build is missing or stale; pass -Probe <probe.exe> to rebuild it" }
    "deploying $shared ..."
    Invoke-Low $Probe @('deploy', $shared, '--dll', $dll)
  } else {
    "build\ is up to date"
  }

  # ---- copy the runtime set --------------------------------------------------------------------
  $outData = Join-Path $Out 'data\rime'
  if (Test-Path $outData) { Remove-Item $outData -Recurse -Force }
  New-Item -ItemType Directory -Force $outData, (Join-Path $outData 'en_dicts') | Out-Null
  Copy-Item $dll (Join-Path $Out 'rime.dll') -Force
  Copy-Item $build (Join-Path $outData 'build') -Recurse
  Copy-Item (Join-Path $shared 'lua') (Join-Path $outData 'lua') -Recurse
  Copy-Item (Join-Path $shared 'opencc') (Join-Path $outData 'opencc') -Recurse
  foreach ($f in 'custom_phrase.txt', 'RIME_ICE_COMMIT') {
    Copy-Item (Join-Path $shared $f) $outData
  }
  # Schema sources for the per-user fuzzy pinyin build (not the *.dict.yaml dictionary sources:
  # deploy_user reuses the precompiled tables).
  Get-ChildItem $shared -File -Filter *.yaml | Where-Object { $_.Name -notlike '*.dict.yaml' } |
    Copy-Item -Destination $outData
  Copy-Item (Join-Path $shared 'en_dicts\cn_en*.txt') (Join-Path $outData 'en_dicts')

  $files = Get-ChildItem $outData -Recurse -File
  $mb = [math]::Round((($files | Measure-Object Length -Sum).Sum + (Get-Item (Join-Path $Out 'rime.dll')).Length) / 1MB, 1)
  "staged: $Out\rime.dll + $outData ($($files.Count) files, $mb MB total)"
} finally {
  $mutex.ReleaseMutex()
}

if ($Verify) {
  if (-not $Probe) { throw '-Verify needs -Probe' }
  Invoke-Low $Probe @('run', '--shared', $outData, '--dll', (Join-Path $Out 'rime.dll'), '--bench', '5')
}
