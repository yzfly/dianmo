$ErrorActionPreference='Stop'
$setup = (Get-ChildItem installer/*.exe).FullName
$instance = "ClickSuite"
if ((Start-Process $setup -ArgumentList "/S /NORUN --instance $instance" -Wait -PassThru).ExitCode) { throw "Install failed" }
$dir = Join-Path $env:APPDATA "Dianmo-$instance"
New-Item -ItemType Directory -Force settings-results | Out-Null
if (Test-Path scripts/release/settings-probe.zip) {
  Expand-Archive scripts/release/settings-probe.zip "$env:RUNNER_TEMP/probe-bin"
  Copy-Item "$env:RUNNER_TEMP/probe-bin/dianmo.exe" "$env:LOCALAPPDATA/Dianmo-$instance/dianmo.exe" -Force
}
if ($env:TEST_PAGE -eq 'admin') { Unregister-ScheduledTask -TaskName DianmoClickSuite -Confirm:$false }
if ($env:TEST_PAGE -eq 'updates') { $env:DIANMO_FAKE_VERSION='0.0.1' }
python scripts/release/click-settings.py
$result = $LASTEXITCODE
Copy-Item "$dir/dianmo.log","$dir/settings.ini" settings-results -ErrorAction SilentlyContinue
exit $result
