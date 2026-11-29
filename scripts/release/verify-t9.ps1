# Exercise the installed keyboard and read back what it typed into our own edit control.
param(
  [Parameter(Mandatory)][string]$Exe,
  [Parameter(Mandatory)][ValidatePattern('^Verify[0-9a-f]{32}$')][string]$Instance
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class T9Window {
    [StructLayout(LayoutKind.Sequential)] struct Point { public int X, Y; }
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr hwnd, ref Point p);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll", SetLastError=true)] static extern IntPtr SendMessageTimeout(IntPtr hwnd, uint msg, UIntPtr wp, IntPtr lp, uint flags, uint timeout, out UIntPtr result);
    public static IntPtr FindKeyboard(int processId) {
        IntPtr hwnd = IntPtr.Zero;
        while ((hwnd = FindWindowEx(IntPtr.Zero, hwnd, "DianmoKeyboard", null)) != IntPtr.Zero) {
            uint pid;
            GetWindowThreadProcessId(hwnd, out pid);
            if (pid == processId) return hwnd;
        }
        return IntPtr.Zero;
    }
    public static void Pointer(IntPtr hwnd, uint msg, double x, double y) {
        double scale = GetDpiForWindow(hwnd) / 96.0;
        var p = new Point { X = (int)Math.Round(x * scale), Y = (int)Math.Round(y * scale) };
        if (!ClientToScreen(hwnd, ref p)) throw new Exception("Invalid keyboard HWND");
        int xy = (p.Y << 16) | (p.X & 0xffff);
        uint pointerId = 0x7000, inContact = 4u << 16;
        UIntPtr result;
        if (SendMessageTimeout(hwnd, msg, (UIntPtr)(pointerId | (msg == 0x247 ? 0u : inContact)), (IntPtr)xy, 2, 3000, out result) == IntPtr.Zero)
            throw new Win32Exception(Marshal.GetLastWin32Error());
    }
}
'@
$profileDir = Join-Path $env:APPDATA "Dianmo-$Instance"
$settings = Join-Path $profileDir 'settings.ini'
$keymap = Join-Path $profileDir 'verify-t9-keymap.txt'
$log = Join-Path $profileDir 'dianmo.log'
$previous = if (Test-Path $settings) { [IO.File]::ReadAllBytes($settings) }
$engineStarts = @(Select-String $log -Pattern 'librime [0-9.]+ started in').Count
$app = $null
$previousDpi = [T9Window]::SetThreadDpiAwarenessContext([IntPtr](-4))
$form = [Windows.Forms.Form]::new()
try {
  $edit = [Windows.Forms.TextBox]::new()
  $form.Controls.Add($edit)
  $form.Text = "Dianmo T9 verification $Instance"
  $form.Show()
  Set-Content $settings -Encoding ascii -Value @('schema=t9', 'onboarded=true', 'auto_show=false', 'appbar=false', 'auto_update=false')
  $start = [Diagnostics.ProcessStartInfo]::new($Exe, "--no-elevate --instance $Instance")
  $start.UseShellExecute = $false
  $start.Environment['DIANMO_KEYMAP'] = $keymap
  $start.Environment['DIANMO_NO'] = 'focus,clipboard,ball'
  $app = [Diagnostics.Process]::Start($start)
  $deadline = [DateTime]::UtcNow.AddSeconds(25)
  do {
    if ($app.HasExited) { throw 'Test keyboard exited before becoming ready' }
    $keyboard = [T9Window]::FindKeyboard($app.Id)
    $keys = @{}
    foreach ($line in (Get-Content $keymap -ErrorAction SilentlyContinue)) {
      if ($line -match '^(t9_[1-9]) ([0-9.]+) ([0-9.]+)$') { $keys[$Matches[1]] = @([double]$Matches[2], [double]$Matches[3]) }
    }
    $started = @(Select-String $log -Pattern 'librime [0-9.]+ started in').Count -gt $engineStarts
    if ($keyboard -ne [IntPtr]::Zero -and $keys.Count -eq 9 -and $started) { break }
    [Windows.Forms.Application]::DoEvents()
    Start-Sleep -Milliseconds 100
  } while ([DateTime]::UtcNow -lt $deadline)
  if ($keyboard -eq [IntPtr]::Zero -or $keys.Count -ne 9 -or -not $started) { throw "T9 not ready (HWND $keyboard, keys $($keys.Count), Rime $started)" }

  $form.Activate()
  [void]$edit.Focus()
  function Send-KeyGesture([int]$digit, [int]$holdMs = 0, [double]$slide = 0) {
    [Windows.Forms.Application]::DoEvents()
    if ([T9Window]::GetForegroundWindow() -ne $form.Handle -or -not $edit.Focused) { throw 'Test edit control lost focus' }
    $x, $y = $keys["t9_$digit"]
    [T9Window]::Pointer($keyboard, 0x246, $x, $y)  # WM_POINTERDOWN
    if ($holdMs) { Start-Sleep -Milliseconds $holdMs }
    if ($slide) { [T9Window]::Pointer($keyboard, 0x245, ($x + $slide), $y) }  # WM_POINTERUPDATE
    if ([T9Window]::GetForegroundWindow() -ne $form.Handle) { throw 'Test window lost foreground before release' }
    [T9Window]::Pointer($keyboard, 0x247, ($x + $slide), $y)  # WM_POINTERUP
  }
  foreach ($digit in 6, 4, 4, 2, 6) { Send-KeyGesture $digit }
  Send-KeyGesture 2 600
  $row = $keys['t9_5'][1] - $keys['t9_2'][1]
  Send-KeyGesture 2 600 (0.8 * $row)
  $deadline = [DateTime]::UtcNow.AddSeconds(3)
  do {
    [Windows.Forms.Application]::DoEvents()
    if ($edit.Text -ceq '你好2a') { break }
    Start-Sleep -Milliseconds 20
  } while ([DateTime]::UtcNow -lt $deadline)
  if ($edit.Text -cne '你好2a') { throw "Expected 你好2a after tapping 64426 and holding 2 twice, got [$($edit.Text)]" }
  Write-Host "Installed T9 keyboard typed [$($edit.Text)] in the test editor"
} finally {
  try {
    if ($app -and -not $app.HasExited) {
      $quit = Start-Process $Exe -ArgumentList "--quit --instance $Instance" -PassThru -Wait
      if ($quit.ExitCode -or -not $app.WaitForExit(5000)) { throw 'Test keyboard did not quit' }
    }
  } finally {
    $form.Dispose()
    if ($previousDpi -ne [IntPtr]::Zero) { [void][T9Window]::SetThreadDpiAwarenessContext($previousDpi) }
    if ($null -ne $previous) { [IO.File]::WriteAllBytes($settings, $previous) }
    else { Remove-Item $settings -ErrorAction SilentlyContinue }
    Remove-Item $keymap -ErrorAction SilentlyContinue
  }
}
