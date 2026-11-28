# Run on a native Windows host using a separate install, registry key and settings directory.
param(
  [Parameter(Mandatory)][string]$Setup,
  [Parameter(Mandatory)][string]$Version,
  [Parameter(Mandatory)][ValidateSet('arm64', 'x64')][string]$Arch,
  [Parameter(Mandatory)][string]$Probe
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
  if ($p.ExitCode) { throw "$Path exited with $($p.ExitCode)" }
}
$instance = 'Verify' + [Guid]::NewGuid().ToString('N')
$root = Join-Path $env:LOCALAPPDATA "Dianmo-$instance"
$key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Dianmo$instance"
$exe = "$root\dianmo.exe"
foreach ($path in $Setup, $Probe) { Assert-Machine (Resolve-Path $path).Path }
Write-Host "Testing $Arch installer SHA256 $((Get-FileHash $Setup).Hash)"
Run-Checked $Setup "/S /NORUN --instance $instance"
try {
  foreach ($path in $exe, "$root\rime.dll") { Assert-Machine $path }
  if ((Get-ItemProperty $key).DisplayVersion -ne $Version) { throw 'Incorrect installed version' }
  foreach ($path in $Setup, $exe) {
    if ((Get-Item $path).VersionInfo.ProductVersion -ne $Version) { throw "Missing version resource in $path" }
  }
  $app = Start-Process $exe -ArgumentList "--hidden --no-elevate --instance $instance" -PassThru
  $log = Join-Path $env:APPDATA "Dianmo-$instance\dianmo.log"
  $ready = $false
  for ($i = 0; $i -lt 30 -and -not $app.HasExited; $i++) {
    $ready = Select-String -LiteralPath $log -Pattern 'librime [0-9.]+ started in' -Quiet -ErrorAction SilentlyContinue
    if ($ready) { break }
    Start-Sleep -Seconds 1
  }
  if (-not $ready) { Get-Content $log -Tail 30; throw 'Installed keyboard failed to start Rime' }
  Run-Checked $exe "--quit --instance $instance"
  [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
  $result = & $Probe run --shared "$root\data\rime" --dll "$root\rime.dll" --bench 1
  if ($LASTEXITCODE) { throw "Rime probe failed ($LASTEXITCODE)" }
  foreach ($inputCode in 'nihao', 'nihc', '64426') {
    $line = $result | Where-Object { $_ -match "^\s*${inputCode}:.*top3=\[你好" }
    if (-not $line) { $result | Out-Host; throw "Expected 你好 as first candidate for $inputCode" }
    Write-Host $line
  }
} finally {
  Run-Checked $exe "--uninstall --quiet --delete-data --instance $instance"
}
for ($i = 0; $i -lt 35 -and (Test-Path $root); $i++) { Start-Sleep -Seconds 1 }
if ((Test-Path $key) -or (Test-Path $root)) { throw "Uninstall left $key or $root" }
Write-Host "Passed $Arch install, Chinese input and uninstall."
