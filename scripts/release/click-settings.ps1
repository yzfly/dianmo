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
  $regression = Get-Content -Raw "$PSScriptRoot/verify-clipboard-privacy.ps1"
  $index = 0
  foreach ($marker in '$dm = Start-Process','$hwnd = WaitFor','$form.Show()','[T]::Click($point.X','if (!$field.Focused)','[Test.ClipboardKeys]::keybd_event(0x11, 0, 0, 0)','WaitFor { $field.Tag }','[Windows.Forms.Clipboard]::SetText($sender.Text)','$sender.Tag = $true','if ([Windows.Forms.Clipboard]::GetText()','Pump 400','$form.Hide()','$button = WaitFor','ClickKey $button','Start-Process $Exe -ArgumentList "--settings','WaitFor { Select-String','$form.Dispose()','$dm.Kill()') {
    $index++
    $regression = $regression.Replace($marker, "Add-Content settings-results/debug.txt $index; $marker")
  }
  $debugPath = "$PSScriptRoot/debug-privacy.ps1"
  Set-Content $debugPath $regression
  $test = Start-Process -FilePath (Get-Command pwsh).Source -ArgumentList "-NoProfile -File `"$debugPath`" -Exe `"$env:LOCALAPPDATA/Dianmo-$instance/dianmo.exe`"" -PassThru -RedirectStandardOutput settings-results/out.txt -RedirectStandardError settings-results/error.txt
  if (!$test.WaitForExit(26000)) {
    Add-Type -AssemblyName System.Windows.Forms
    $screen=[Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp=[Drawing.Bitmap]::new($screen.Width,$screen.Height)
    $g=[Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen(0,0,0,0,$screen.Size)
    $bmp.Save((Join-Path (Get-Location) 'settings-results/screen.png'))
    $test.Kill()
    throw 'Regression timeout'
  }
  Get-Content settings-results/out.txt,settings-results/error.txt
  if ($env:TEST_PAGE -eq 'privacy_baseline') {
    if ($test.ExitCode -ne 0 -and (Select-String 'got 2' settings-results/error.txt)) { exit 0 }
    throw 'Baseline did not reproduce'
  }
  if ($test.ExitCode) { throw "Regression failed $($test.ExitCode)" }
  exit 0
}
if ($env:TEST_PAGE -eq 'admin') { Unregister-ScheduledTask -TaskName DianmoClickSuite -Confirm:$false }
if ($env:TEST_PAGE -eq 'updates') { $env:DIANMO_FAKE_VERSION='0.0.1' }
python scripts/release/click-settings.py
$result = $LASTEXITCODE
Copy-Item "$dir/dianmo.log","$dir/settings.ini" settings-results -ErrorAction SilentlyContinue
exit $result
