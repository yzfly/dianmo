$ErrorActionPreference='Stop'
$setup = (Get-ChildItem installer/*.exe).FullName
$instance = "ClickSuite"
if ((Start-Process $setup -ArgumentList "/S /NORUN --instance $instance" -Wait -PassThru).ExitCode) { throw "Install failed" }
$dir = Join-Path $env:APPDATA "Dianmo-$instance"
New-Item -ItemType Directory -Force settings-results | Out-Null
if ($env:TEST_PAGE -eq 'admin') { Unregister-ScheduledTask -TaskName DianmoClickSuite -Confirm:$false }
if ($env:TEST_PAGE -eq 'updates') { $env:DIANMO_FAKE_VERSION='0.0.1' }
python scripts/release/click-settings.py
$result = $LASTEXITCODE
Copy-Item "$dir/dianmo.log","$dir/settings.ini" settings-results -ErrorAction SilentlyContinue
exit $result
