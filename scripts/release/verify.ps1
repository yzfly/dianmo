# Run on a native Windows host using a separate install, registry key and settings directory.
param(
  [Parameter(Mandatory)][string]$Setup,
  [Parameter(Mandatory)][string]$Version,
  [Parameter(Mandatory)][ValidateSet('arm64', 'x64')][string]$Arch,
  [Parameter(Mandatory)][string]$Probe,
  [string]$PreviousInstall
)
$ErrorActionPreference = 'Stop'
if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() -ne $Arch) {
  throw "Requires a native Windows $Arch host"
}
function Assert-Machine($Path) {
  $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($Path))
  try {
    $reader.BaseStream.Position = 0x3c
    $reader.BaseStream.Position = $reader.ReadUInt32()
    $machine = if ($Arch -eq 'arm64') { 0xaa64 } else { 0x8664 }
    if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne $machine) { throw "Unexpected machine in $Path" }
  } finally { $reader.Dispose() }
}
function Run-Checked($Path, $Arguments) {
  $p = Start-Process -FilePath $Path -ArgumentList $Arguments -PassThru -Wait
  if ($p.ExitCode) {
    Get-Content "$env:TEMP\DianmoSetup.log", "$env:APPDATA\Dianmo-$instance\dianmo.log" -Tail 30 -ErrorAction SilentlyContinue | Out-Host
    throw "$Path $Arguments exited with $($p.ExitCode)"
  }
}
if ($env:DIANMO_INSTALL_ROOT) { throw 'Clear DIANMO_INSTALL_ROOT before running an isolated installation test' }
$instance = 'Verify' + [Guid]::NewGuid().ToString('N')
$root = Join-Path $env:LOCALAPPDATA "Dianmo-$instance"
$key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Dianmo$instance"
$exe = "$root\dianmo.exe"
foreach ($path in $Setup, $Probe) { Assert-Machine (Resolve-Path $path).Path }
Write-Host "Testing $Arch installer SHA256 $((Get-FileHash $Setup).Hash)"
$profileDir = Join-Path $env:APPDATA "Dianmo-$instance"
$marker = "$profileDir\rime\build\dianmo-build.txt"
try {
  if ($PreviousInstall) {
    Copy-Item "$PreviousInstall/install" $root -Recurse
    Copy-Item "$PreviousInstall/profile" $profileDir -Recurse
    $oldStamp = Get-Content $marker -Raw
    Run-Checked $exe "--install --quiet --no-run --instance $instance"
  }
  Run-Checked $Setup "/S /NORUN --instance $instance"
  foreach ($path in $exe, "$root\rime.dll") { Assert-Machine $path }
  if ((Get-ItemProperty $key).DisplayVersion -ne $Version) { throw 'Incorrect installed version' }
  foreach ($path in $Setup, $exe) {
    if ((Get-Item $path).VersionInfo.ProductVersion -ne $Version) { throw "Missing version resource in $path" }
  }
  $start = [Diagnostics.ProcessStartInfo]::new($exe, "--hidden --no-elevate --instance $instance")
  $start.UseShellExecute = $false
  $start.Environment['DIANMO_NO'] = 'focus,onboarding'
  $app = [Diagnostics.Process]::Start($start)
  $log = Join-Path $env:APPDATA "Dianmo-$instance\dianmo.log"
  $ready = $false
  for ($i = 0; $i -lt 30 -and -not $app.HasExited; $i++) {
    $ready = Select-String -LiteralPath $log -Pattern 'librime [0-9.]+ started in' -Quiet -ErrorAction SilentlyContinue
    if ($ready) { break }
    Start-Sleep -Seconds 1
  }
  if (-not $ready) { Get-Content $log -Tail 30; throw 'Installed keyboard failed to start Rime' }
  if ($PreviousInstall) {
    $newStamp = $null
    for ($i = 0; $i -lt 60 -and -not $app.HasExited; $i++) {
      $newStamp = Get-Content $marker -Raw -ErrorAction SilentlyContinue
      if ($newStamp -and $newStamp -ne $oldStamp) { break }
      Start-Sleep -Seconds 1
    }
    if (-not $newStamp -or $newStamp -eq $oldStamp) { Get-Content $log -Tail 40; throw 'Fuzzy dictionary cache was not rebuilt after upgrade' }
    Write-Host "Rebuilt the existing user's x64 fuzzy dictionary for $Arch"
  }
  if (-not $PreviousInstall) {
    & "$PSScriptRoot/../../crates/dianmo-win/tests/surface/ball-recovery.ps1" -AppProcessId $app.Id
  }
  Run-Checked $exe "--quit --instance $instance"
  if (-not $PreviousInstall) { & "$PSScriptRoot/verify-t9.ps1" -Exe $exe -Instance $instance }
  [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
  function Test-ChineseInput([string[]]$userArgs) {
    $result = & $Probe run --shared "$root\data\rime" --dll "$root\rime.dll" @userArgs --bench 1
    if ($LASTEXITCODE) { throw "Rime probe failed ($LASTEXITCODE)" }
    if ($userArgs -and -not ($result -match 'user build: true')) { throw 'Rime did not load the migrated fuzzy dictionary' }
    foreach ($inputCode in 'nihao', 'nihc', '64426') {
      $line = $result | Where-Object { $_ -match "^\s*${inputCode}:.*top3=\[你好" }
      if (-not $line) { $result | Out-Host; throw "Expected 你好 as first candidate for $inputCode" }
      Write-Host $line
    }
  }
  Test-ChineseInput
  if ($PreviousInstall) { Test-ChineseInput @('--user', "$profileDir\rime") }
} finally {
  if (Test-Path $exe) { Run-Checked $exe "--uninstall --quiet --delete-data --instance $instance" }
}
for ($i = 0; $i -lt 35 -and (Test-Path $root); $i++) { Start-Sleep -Seconds 1 }
if ((Test-Path $key) -or (Test-Path $root)) { throw "Uninstall left $key or $root" }
Write-Host "Passed $Arch install, Chinese input and uninstall."
