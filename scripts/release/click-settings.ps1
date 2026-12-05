$ErrorActionPreference='Stop'
$setup = (Get-ChildItem installer/*.exe).FullName
$instance = "ClickSuite"
if ((Start-Process $setup -ArgumentList "/S /NORUN --instance $instance" -Wait -PassThru).ExitCode) { throw "Install failed" }
if ((Get-FileHash "$env:LOCALAPPDATA/Dianmo-$instance/dianmo.exe").Hash -ne '1bca7ac22441d2d3638c1b3aeef57b3ffa9510173afe52448d1da391a837a643') { throw 'Candidate executable mismatch' }
$dir = Join-Path $env:APPDATA "Dianmo-$instance"
New-Item -ItemType Directory -Force settings-results | Out-Null
if ($env:TEST_PAGE -eq 'admin') { Unregister-ScheduledTask -TaskName DianmoClickSuite -Confirm:$false }
if ($env:TEST_PAGE -eq 'updates') { $env:DIANMO_FAKE_VERSION='0.0.1' }
python scripts/release/click-settings.py
$result = $LASTEXITCODE
Copy-Item "$dir/dianmo.log","$dir/settings.ini" settings-results -ErrorAction SilentlyContinue
exit $result
