param([Parameter(Mandatory)][string]$Setup)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../crates/dianmo-win/tests/surface/touch.ps1"
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Dialog {
 [StructLayout(LayoutKind.Sequential)] public struct Point { public int x, y; }
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr parent,IntPtr after,string cls,string text);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out int pid);
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] static extern int GetDlgCtrlID(IntPtr h);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,System.Text.StringBuilder s,int n);
 public static IntPtr Button(IntPtr h,int id) { var b=GetDlgItem(h,id); if(b!=IntPtr.Zero && IsWindowVisible(b))return b;
   if(id!=1)return IntPtr.Zero;
   IntPtr ch=IntPtr.Zero; while((ch=FindWindowEx(h,ch,"Button",null))!=IntPtr.Zero){var s=new System.Text.StringBuilder(50);GetWindowText(ch,s,50);if(IsWindowVisible(ch) && (s.ToString()=="OK" || s.ToString()=="确定"))return ch;}return IntPtr.Zero; }
 public static string Inventory(int process) {var a=new System.Text.StringBuilder();IntPtr h=IntPtr.Zero;while((h=FindWindowEx(IntPtr.Zero,h,"#32770",null))!=IntPtr.Zero){int pid;GetWindowThreadProcessId(h,out pid);if(pid!=process)continue; a.AppendFormat(" dialog {0} visible={1}",h,IsWindowVisible(h));IntPtr b=IntPtr.Zero;while((b=FindWindowEx(h,b,"Button",null))!=IntPtr.Zero){var s=new System.Text.StringBuilder(80); GetWindowText(b,s,80);a.AppendFormat(" button={0}/{1}/{2}",GetDlgCtrlID(b),s,IsWindowVisible(b));}}return a.ToString();}
 public static IntPtr ForButton(int process,int id) { IntPtr h=IntPtr.Zero; while((h=FindWindowEx(IntPtr.Zero,h,"#32770",null))!=IntPtr.Zero){int pid;GetWindowThreadProcessId(h,out pid);var b=Button(h,id);if(pid==process && IsWindowVisible(h) && b!=IntPtr.Zero && IsWindowVisible(b))return h;}return IntPtr.Zero;}
 [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr parent,int id);
 [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(Point point);
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
}
'@
function Wait-Read($Body,$Label) {
  $deadline=[DateTime]::UtcNow.AddSeconds(35)
  do { $v=& $Body; if ($v) { return $v }; Start-Sleep -Milliseconds 100 } while ([DateTime]::UtcNow -lt $deadline)
  throw "Timed out waiting for $Label"
}
function Press($Process,$Id) {
  $iteration=@{n=0}
  $button=Wait-Read {
    $iteration.n++
    if ($iteration.n % 35 -eq 0) { Write-Host ([Dialog]::Inventory($Process.Id)) }
    $dialog=[Dialog]::ForButton($Process.Id,$Id)
    if ($dialog -eq [IntPtr]::Zero) {return}
    $b=[Dialog]::Button($dialog,$Id)
    if ($b -eq [IntPtr]::Zero) {return}
    [Dialog]::SetForegroundWindow($dialog)|Out-Null
    $r=New-Object T+RECT
    [void][T]::GetWindowRect($b,[ref]$r)
    $pt=New-Object Dialog+Point
    $pt.x=[int](($r.left+$r.right)/2); $pt.y=[int](($r.top+$r.bottom)/2)
    $hit=[Dialog]::WindowFromPoint($pt)
    if ($iteration.n % 35 -eq 0) {Write-Host "center $($pt.x),$($pt.y) hit=$hit wanted=$b"}
    if ($hit -eq $b) {return $pt}
  } "uninstaller dialog button id=$Id for PID $($Process.Id)"
  [T]::Click($button.x,$button.y)
  Write-Host "Clicked installer dialog button id=$Id"
}
$instance='ClickLifecycle'
$root="$env:LOCALAPPDATA/Dianmo-$instance"
$profileDir="$env:APPDATA/Dianmo-$instance"
$key="HKCU:/Software/Microsoft/Windows/CurrentVersion/Uninstall/Dianmo$instance"
$task="Dianmo$instance"
$exe="$root/dianmo.exe"
$shortcutShell=New-Object -ComObject WScript.Shell
function Install {
  $p=Start-Process $Setup -ArgumentList "/NORUN --instance $instance" -PassThru
  if (-not $p.WaitForExit(60000) -or $p.ExitCode) { throw 'Interactive installation failed' }
  $entry=Get-ItemProperty $key
  if ($entry.DisplayVersion -ne '0.2.7' -or -not (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue)) { throw 'Uninstall registration or task missing' }
}
function Uninstall($id,$code) {
  $p=Start-Process $exe -ArgumentList "--uninstall --instance $instance" -PassThru
  Press $p $id
  if ($id -ne 2) {Press $p 1}
  if (-not $p.WaitForExit(25000) -or $p.ExitCode -ne $code) {throw "Uninstaller expected $code, got $($p.ExitCode)"}
}
function VerifyRemoved {
  Wait-Read {(-not (Test-Path $root)) -and (-not (Test-Path $key)) -and (-not (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue))} 'files and system registration removed' | Out-Null
  foreach ($link in $links) { if (Test-Path $link.FullName) {throw "Shortcut remained: $($link.Name)"} }
}
Install
$dirs=@([Environment]::GetFolderPath('Desktop'),[Environment]::GetFolderPath('Programs'))
$links=@(Get-ChildItem -LiteralPath $dirs -Filter "*$instance*.lnk")
if ($links.Count -ne 3) {throw "Expected three shortcuts, got $($links.Name)"}
foreach ($link in $links) {
  $copy=Join-Path $env:RUNNER_TEMP ("link-"+[guid]::NewGuid().ToString("N")+".lnk")
  Copy-Item -LiteralPath $link.FullName -Destination $copy
  $item=$shortcutShell.CreateShortcut($copy)
  $bytes=[IO.File]::ReadAllBytes($link.FullName)
  Write-Host "Link bytes $($bytes.Length) flags $([BitConverter]::ToInt32($bytes,20))"
  if ($item.Arguments.Contains('--settings')) { $settingsLink=$link }
  Write-Host "Shortcut $($link.Name) -> $($item.TargetPath) $($item.Arguments) (installed at $((Get-Item $exe).FullName))"
  if (-not (Test-Path -LiteralPath $item.TargetPath) -or -not $item.Arguments.Contains($instance)) {throw "Invalid shortcut $($link.Name)"}
}
$env:DIANMO_NO='onboarding'
$appLink=$links | Where-Object {$_.DirectoryName -eq $dirs[0]} | Select-Object -First 1
Start-Process $appLink.FullName
Wait-Read { $app=Get-Process dianmo -ErrorAction SilentlyContinue | Where-Object {$_.Path -eq (Get-Item $exe).FullName}; foreach ($item in $app) {if ([T]::FindOf('DianmoKeyboard',$item.Id) -ne [IntPtr]::Zero){return $true}} } 'keyboard via Desktop shortcut' | Out-Null

if (-not $settingsLink) {throw 'Missing settings shortcut'}
Start-Process $settingsLink.FullName
Wait-Read { $app=Get-Process dianmo -ErrorAction SilentlyContinue | Where-Object {$_.Path -eq (Get-Item $exe).FullName}; foreach ($item in $app) {$h=[T]::FindOf('DianmoAppWindow',$item.Id);if ($h -ne [IntPtr]::Zero -and [T]::IsWindowVisible($h)) {return $true}} } 'visible settings through Start menu shortcut' | Out-Null
$marker=Join-Path $profileDir 'fixture.marker'
Set-Content $marker 'test-personal-data'
Uninstall 2 1602
if (-not (Test-Path $key) -or -not (Test-Path $exe) -or -not (Test-Path $marker)) {throw 'Cancel changed the installation'}
Write-Host 'PASS Cancel preserved the registration, binary and profile'
Uninstall 6 0
VerifyRemoved
if ((Get-Content $marker) -ne 'test-personal-data') {throw 'Keep removed profile data'}
Write-Host 'PASS Yes removed programs, links and task and kept user data'
Install
if ((Get-Content $marker) -ne 'test-personal-data') {throw 'Reinstall did not keep profile'}
Uninstall 7 0
VerifyRemoved
Wait-Read {-not (Test-Path $profileDir)} 'profile deletion' | Out-Null
Write-Host 'PASS Reinstall preserved data, then No deleted programs, links, task and profile'
