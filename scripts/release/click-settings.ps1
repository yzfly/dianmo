$ErrorActionPreference='Stop'
$setup = (Get-ChildItem installer/*.exe).FullName
if ($env:TEST_PAGE -eq 'upgrade') {
  $setup = Join-Path $env:RUNNER_TEMP "old-0.2.6.exe"
  Invoke-WebRequest 'https://github.com/yzfly/dianmo/releases/download/v0.2.6/Dianmo-ARM64-Setup-0.2.6.exe' -OutFile $setup
}
$instance = "ClickSuite"
if ((Start-Process $setup -ArgumentList "/S /NORUN --instance $instance" -Wait -PassThru).ExitCode) { throw "Install failed" }
$dir = Join-Path $env:APPDATA "Dianmo-$instance"
New-Item -ItemType Directory -Force settings-results | Out-Null
if ($env:TEST_PAGE -notin 'upgrade','privacy_baseline' -and (Test-Path scripts/release/settings-probe.zip)) {
  Expand-Archive scripts/release/settings-probe.zip "$env:RUNNER_TEMP/probe-bin"
  Copy-Item "$env:RUNNER_TEMP/probe-bin/dianmo.exe" "$env:LOCALAPPDATA/Dianmo-$instance/dianmo.exe" -Force
}
if ($env:TEST_PAGE -like 'privacy_*') {
  try {
    & "$PSScriptRoot/verify-clipboard-privacy.ps1" -Exe "$env:LOCALAPPDATA/Dianmo-$instance/dianmo.exe" *>&1 | Tee-Object settings-results/privacy.txt
  } catch {
    $_ | Out-String | Tee-Object -Append settings-results/privacy.txt | Write-Output
    if ($env:TEST_PAGE -eq 'privacy_baseline' -and $_.Exception.Message -match 'got 2$') { exit 0 }
    throw
  }
  if ($env:TEST_PAGE -eq 'privacy_baseline') { throw 'Baseline did not reproduce' }
  exit 0
}
if ($env:TEST_PAGE -eq 'admin') { Unregister-ScheduledTask -TaskName DianmoClickSuite -Confirm:$false }
if ($env:TEST_PAGE -eq 'updates') { $env:DIANMO_FAKE_VERSION='0.0.1' }
python scripts/release/click-settings.py
$result = $LASTEXITCODE
Copy-Item "$dir/dianmo.log","$dir/settings.ini" settings-results -ErrorAction SilentlyContinue
exit $result
