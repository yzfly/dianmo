# Run on the Default desktop of a disposable windows-11-arm runner, with a staged Dianmo exe and its Rime files.
param([Parameter(Mandatory)][string]$Exe)
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or [Environment]::OSVersion.Version.Build -lt 22000) {
  throw 'This test configures tablet posture on a disposable Windows 11 runner'
}
$Exe = (Resolve-Path $Exe).Path
. "$PSScriptRoot/../../crates/dianmo-win/tests/surface/touch.ps1"
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Tablet {
  [StructLayout(LayoutKind.Sequential)] struct Point { public int x,y; }
  [StructLayout(LayoutKind.Sequential)] struct Rect { public int left,top,right,bottom; }
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
  [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h,uint flags);
  [DllImport("user32.dll")] static extern int GetWindowRgnBox(IntPtr h,out Rect r);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h,out Rect r);
  [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h,IntPtr order,int x,int y,int w,int height,uint flags);
  [DllImport("user32.dll")] static extern void keybd_event(byte k,byte scan,uint flags,UIntPtr extra);
  public static void Key(byte key){keybd_event(key,0,0,UIntPtr.Zero);keybd_event(key,0,2,UIntPtr.Zero);}
  public static IntPtr Hit(int x,int y){return GetAncestor(WindowFromPoint(new Point{x=x,y=y}),2);}
  public static int Edge(IntPtr h){Rect bounds,region; if(!GetWindowRect(h,out bounds)) throw new Exception("Taskbar missing");
    int kind=GetWindowRgnBox(h,out region); if(kind!=2 && kind!=3) throw new Exception("Tablet clipping region missing"); return bounds.top+region.top;}
}
'@
[Tablet]::SetThreadDpiAwarenessContext([IntPtr](-4)) | Out-Null
function Process-Of([IntPtr]$Window) {
  [uint32]$ownerId = 0
  [T]::GetWindowThreadProcessId($Window, [ref]$ownerId) | Out-Null
  Get-Process -Id $ownerId
}
function Wait-For($Predicate, $Failure) {
  $deadline = [DateTime]::UtcNow.AddSeconds(15)
  do { if (& $Predicate) { return }; Start-Sleep -Milliseconds 80 } while ([DateTime]::UtcNow -lt $deadline)
  throw $Failure
}
function Desktop {
  [T]::ShowWindow($inputWindow, 0) | Out-Null
  $shell.MinimizeAll()
  Start-Sleep -Milliseconds 600
}
function Application {
  if ((Process-Of ([T]::GetForegroundWindow())).Name -eq 'SearchHost') { [Tablet]::Key(27) }
  [T]::ShowWindow($inputWindow, 3) | Out-Null
  [Tablet]::Key(18)
  [Tablet]::SetForegroundWindow($inputWindow) | Out-Null
  [Tablet]::SetWindowPos($inputWindow, [IntPtr](-1), 0,0,0,0, 0x43) | Out-Null
  Start-Sleep -Milliseconds 400
  $cover = Process-Of ([Tablet]::Hit(200,95))
  if ($cover.Name -eq 'SearchHost') {
    [Tablet]::Key(27)
    Start-Sleep -Milliseconds 400
    if ((Process-Of ([Tablet]::Hit(200,95))).Id -eq $cover.Id) { Stop-Process -Id $cover.Id -Force }
    [Tablet]::Key(18)
    [Tablet]::SetForegroundWindow($inputWindow) | Out-Null
  }
  Wait-For { [Tablet]::Hit(200,95) -eq $inputWindow } 'Cannot focus test input window'
  [T]::Click(200,95)
  [Tablet]::SetWindowPos($inputWindow, [IntPtr](-2), 0,0,0,0, 0x13) | Out-Null
  Wait-For { [T]::GetForegroundWindow() -eq $inputWindow } 'Test input window did not acquire focus'
}
function Measure-Edge {
  Start-Sleep -Seconds 1
  $edge = [Tablet]::Edge($tray)
  if ([Tablet]::Hit($center,$edge) -ne $tray -or [Tablet]::Hit($center,($edge-1)) -eq $tray) {
    throw "Taskbar clipping boundary $edge disagrees with screen hit testing"
  }
  $edge
}
function Verify($Phase, $Expected) {
  Wait-For {
    $r = New-Object T+RECT
    if (-not [T]::GetWindowRect($keyboard,[ref]$r) -or -not [T]::IsWindowVisible($keyboard)) { return $false }
    $actualWork = [T]::Work().bottom
    $expectedWork = if ($reserve) { $r.top } else { $desktopWork }
    [Tablet]::Edge($tray) -eq $Expected -and $r.bottom -eq $Expected -and $actualWork -eq $expectedWork
  } "appbar=$reserve $Phase failed to align keyboard or work area with taskbar at $Expected"
  Write-Host "appbar=$reserve $Phase keyboard.bottom=$Expected work.bottom=$([T]::Work().bottom)"
}

# Apply Windows' unattended privacy experience policy to this runner's first-use screen.
reg add 'HKLM\Software\Policies\Microsoft\Windows\OOBE' /v DisablePrivacyExperience /t REG_DWORD /d 1 /f | Out-Null
$overlay = Process-Of ([T]::GetForegroundWindow())
if ($overlay.Name -eq 'WWAHost') { Stop-Process -Id $overlay.Id -Force; Start-Sleep -Seconds 3 }
$priority = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
$explorer = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
Set-ItemProperty $priority ConvertibleSlateMode 0 -Type DWord
Set-ItemProperty $priority ConvertibilityEnabled 1 -Type DWord
Set-ItemProperty "$explorer\Advanced" ExpandableTaskbar 1 -Type DWord
Set-ItemProperty $explorer TabletPostureTaskbar 1 -Type DWord
Get-Process explorer | Stop-Process -Force
Start-Sleep -Seconds 3
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer }
Start-Sleep -Seconds 6
$shell = New-Object -ComObject Shell.Application
$tray = [T]::FindWindow('Shell_TrayWnd',[NullString]::Value)
$center = [int]([T]::Work().right / 2)
$instance = 'Tablet' + [Guid]::NewGuid().ToString('N')
$profileDir = Join-Path $env:APPDATA "Dianmo-$instance"
New-Item $profileDir -ItemType Directory | Out-Null
$fixture = Join-Path $env:RUNNER_TEMP "$instance.ps1"
$fixtureLog = Join-Path $env:RUNNER_TEMP "$instance.log"
@'
Add-Type -AssemblyName System.Windows.Forms
$form = [Windows.Forms.Form]::new()
$form.Text = 'Dianmo tablet test'
$form.WindowState = 'Maximized'
$inputBox = [Windows.Forms.TextBox]::new()
$inputBox.Multiline = $true
$inputBox.Dock = 'Fill'
$form.Controls.Add($inputBox)
[Windows.Forms.Application]::Run($form)
'@ | Set-Content $fixture
$fixtureProcess = Start-Process pwsh -WindowStyle Hidden -RedirectStandardError $fixtureLog -ArgumentList "-NoProfile -STA -File `"$fixture`"" -PassThru
try {
  Wait-For {
    if ($fixtureProcess.HasExited) { throw "Test input process exited $($fixtureProcess.ExitCode)" }
    [T]::FindWindow([NullString]::Value, 'Dianmo tablet test') -ne [IntPtr]::Zero
  } 'Test window missing'
  $inputWindow = [T]::FindWindow([NullString]::Value, 'Dianmo tablet test')
  Application
  $collapsed = Measure-Edge
  Desktop
  $expanded = Measure-Edge
  if ($collapsed -le $expanded) { throw "Taskbar did not transition ($expanded, $collapsed)" }
  $desktopWork = [T]::Work().bottom
  $env:DIANMO_NO = 'focus,onboarding'
  foreach ($reserve in $true,$false) {
    Set-Content "$profileDir/settings.ini" "appbar=$($reserve.ToString().ToLowerInvariant())`nshow_ball=false`nauto_update=false" -Encoding ascii
    $app = Start-Process $Exe -ArgumentList "--hidden --no-elevate --instance $instance" -PassThru
    try {
      Wait-For { [T]::FindOf('DianmoKeyboard', $app.Id) -ne [IntPtr]::Zero } 'Keyboard process did not create a window'
      $keyboard = [T]::FindOf('DianmoKeyboard', $app.Id)
      [T]::PostMessage($keyboard,0x8001,[IntPtr]1,[IntPtr]0) | Out-Null
      Verify 'opened on desktop' $expanded
      Application
      Verify 'taskbar collapsed while typing' $collapsed
      [T]::PostMessage($keyboard,0x8001,[IntPtr]2,[IntPtr]0) | Out-Null
      Wait-For { -not [T]::IsWindowVisible($keyboard) } 'Keyboard did not hide'
      [T]::PostMessage($keyboard,0x8001,[IntPtr]1,[IntPtr]0) | Out-Null
      Verify 'opened above collapsed taskbar' $collapsed
      Desktop
      Verify 'returned to desktop' $expanded
    } finally {
      Start-Process $Exe -ArgumentList "--quit --instance $instance" -Wait
      if (-not $app.WaitForExit(5000)) { throw 'Test app did not exit' }
    }
    Wait-For { [T]::Work().bottom -eq $desktopWork } 'Keyboard reservation persisted after quit'
  }
} finally {
  if ($inputWindow) { [T]::PostMessage($inputWindow,0x10,[IntPtr]0,[IntPtr]0) | Out-Null }
  if (-not $fixtureProcess.WaitForExit(5000)) { Stop-Process -Id $fixtureProcess.Id -Force }
  Remove-Item $profileDir -Recurse -Force
  if (Test-Path $fixtureLog) { Get-Content $fixtureLog; Remove-Item $fixtureLog }
  Remove-Item $fixture
}
