# Exercise an installed, isolated keyboard and read what it typed into a dedicated editor.
param(
  [Parameter(Mandatory)][string]$Exe,
  [Parameter(Mandatory)][ValidatePattern('^Verify[0-9a-f]{32}$')][string]$Instance
)
$ErrorActionPreference = 'Stop'
if (-not ('T' -as [type])) { . "$PSScriptRoot/../../crates/dianmo-win/tests/surface/touch.ps1" }
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class T9Window {
    [StructLayout(LayoutKind.Sequential)] struct Point { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct GuiInfo {
        public uint Size, Flags;
        public IntPtr Active, Focus, Capture, Menu, MoveSize, Caret;
        public int CaretLeft, CaretTop, CaretRight, CaretBottom;
    }
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr hwnd, uint cmd);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint thread, ref GuiInfo gui);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr hwnd, ref Point p);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr hwnd, uint msg, IntPtr wp, IntPtr lp);
    public static bool Focused(IntPtr edit) {
        var gui = new GuiInfo { Size = (uint)Marshal.SizeOf(typeof(GuiInfo)) };
        return GetGUIThreadInfo(0, ref gui) && gui.Focus == edit;
    }
    public static int[] EditorClickPoint(IntPtr edit) {
        var point = new Point { X=10, Y=10 };
        if (!ClientToScreen(edit, ref point) || WindowFromPoint(point) != edit)
            throw new Exception("The test edit control is not visible at its click point");
        return new int[] { point.X, point.Y };
    }
    public static void Pointer(IntPtr keyboard, uint msg, double x, double y) {
        double scale = GetDpiForWindow(keyboard) / 96.0;
        var point = new Point { X=(int)Math.Round(x * scale), Y=(int)Math.Round(y * scale) };
        if (!ClientToScreen(keyboard, ref point)) throw new Exception("Invalid keyboard HWND");
        int xy = (point.Y << 16) | (point.X & 0xffff);
        int pointer = 501 | (msg == 0x247 ? 0 : 4 << 16);
        // The installed keyboard returns LRESULT(0) after handling WM_POINTER.
        SendMessage(keyboard, msg, (IntPtr)pointer, (IntPtr)xy);
    }
}
'@
$profileDir = Join-Path $env:APPDATA "Dianmo-$Instance"
$settings = Join-Path $profileDir 'settings.ini'
$keymap = Join-Path $profileDir 'verify-t9-keymap.txt'
$log = Join-Path $profileDir 'dianmo.log'
$previous = if (Test-Path $settings) { [IO.File]::ReadAllBytes($settings) }
$engineStarts = @(Select-String $log -Pattern 'librime [0-9.]+ started in').Count
$app = $editorProcess = $null
try {
  Set-Content $settings -Encoding ascii -Value @('schema=t9', 'onboarded=true', 'auto_show=false', 'appbar=false', 'auto_update=false')
  $start = [Diagnostics.ProcessStartInfo]::new($Exe, "--no-elevate --instance $Instance")
  $start.UseShellExecute = $false
  $start.Environment['DIANMO_KEYMAP'] = $keymap
  $start.Environment['DIANMO_NO'] = 'focus,clipboard,ball'
  $app = [Diagnostics.Process]::Start($start)
  $deadline = [DateTime]::UtcNow.AddSeconds(25)
  do {
    if ($app.HasExited) { throw 'Test keyboard exited before becoming ready' }
    $keyboard = [T]::FindOf('DianmoKeyboard', $app.Id)
    $keys = @{}
    foreach ($line in (Get-Content $keymap -ErrorAction SilentlyContinue)) {
      if ($line -match '^(t9_[1-9]) ([0-9.]+) ([0-9.]+)$') { $keys[$Matches[1]] = @([double]$Matches[2], [double]$Matches[3]) }
    }
    $started = @(Select-String $log -Pattern 'librime [0-9.]+ started in').Count -gt $engineStarts
    if ($keyboard -ne [IntPtr]::Zero -and $keys.Count -eq 9 -and $started) { break }
    Start-Sleep -Milliseconds 80
  } while ([DateTime]::UtcNow -lt $deadline)
  if ($keyboard -eq [IntPtr]::Zero -or $keys.Count -ne 9 -or -not $started) { throw "T9 not ready (HWND $keyboard, keys $($keys.Count), Rime $started)" }

  # Keep the editor's STA message loop independent of the gesture driver, even while it waits.
  $editorCode = @'
Add-Type -AssemblyName System.Windows.Forms
$form = New-Object Windows.Forms.Form
$form.Text = $env:DIANMO_TEST_EDITOR
$form.TopMost = $true
$form.StartPosition = 'Manual'
$form.Left = 24
$form.Top = 24
$edit = New-Object Windows.Forms.TextBox
$edit.Dock = 'Fill'
$edit.Multiline = $true
$form.Controls.Add($edit)
$form.Add_Shown({ $form.Activate(); [void]$edit.Focus() })
[Windows.Forms.Application]::Run($form)
'@
  $title = "T9 editor $Instance"
  $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($editorCode))
  $start = [Diagnostics.ProcessStartInfo]::new("$env:WINDIR/System32/WindowsPowerShell/v1.0/powershell.exe", "-NoProfile -NonInteractive -STA -EncodedCommand $encoded")
  $start.UseShellExecute = $false
  $start.CreateNoWindow = $true
  $start.Environment['DIANMO_TEST_EDITOR'] = $title
  $editorProcess = [Diagnostics.Process]::Start($start)
  $deadline = [DateTime]::UtcNow.AddSeconds(12)
  do {
    $form = [T9Window]::FindWindow([NullString]::Value, $title)
    $editorPid = [uint32]0
    [void][T]::GetWindowThreadProcessId($form, [ref]$editorPid)
    if ($editorPid -eq $editorProcess.Id) { $edit = [T9Window]::GetWindow($form, 5) } # GW_CHILD
    if ($edit -and [T]::IsWindowVisible($edit)) { break }
    if ($editorProcess.HasExited) { throw "Editor exited early ($($editorProcess.ExitCode))" }
    Start-Sleep -Milliseconds 50
  } while ([DateTime]::UtcNow -lt $deadline)
  if (-not $edit -or -not [T]::IsWindowVisible($edit)) { throw 'Editor did not create its textbox' }
  [void][T9Window]::SetForegroundWindow($form)
  if (-not [T9Window]::Focused($edit)) {
    $click = [T9Window]::EditorClickPoint($edit)
    [T]::Click($click[0], $click[1])
  }
  $deadline = [DateTime]::UtcNow.AddSeconds(3)
  while (-not [T9Window]::Focused($edit) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 30 }
  function Assert-EditorFocus {
    if (-not [T9Window]::Focused($edit)) { throw "Test textbox HWND $edit did not retain foreground focus (foreground $([T]::GetForegroundWindow()), expected $form)" }
  }
  function Send-KeyGesture([int]$digit, [int]$holdMs = 0, [double]$slide = 0) {
    Assert-EditorFocus
    $x, $y = $keys["t9_$digit"]
    [T9Window]::Pointer($keyboard, 0x246, $x, $y)
    if ($holdMs) { Start-Sleep -Milliseconds $holdMs }
    if ($slide) { [T9Window]::Pointer($keyboard, 0x245, ($x + $slide), $y) }
    Assert-EditorFocus
    [T9Window]::Pointer($keyboard, 0x247, ($x + $slide), $y)
  }
  function Assert-Typed($expected) {
    $deadline = [DateTime]::UtcNow.AddSeconds(3)
    do {
      $actual = [T]::Text($edit)
      if ($actual -ceq $expected) { return }
      Start-Sleep -Milliseconds 20
    } while ([DateTime]::UtcNow -lt $deadline)
    throw "Expected [$expected] in test textbox, got [$actual]"
  }
  Write-Host "Testing keyboard HWND $keyboard DPI $([T]::GetDpiForWindow($keyboard)) and editor HWND $edit"
  foreach ($digit in 6, 4, 4, 2, 6) { Send-KeyGesture $digit }
  Send-KeyGesture 2 600
  Assert-Typed '你好2'
  $row = $keys['t9_5'][1] - $keys['t9_2'][1]
  Send-KeyGesture 2 600 (0.8 * $row)
  Assert-Typed '你好2a'
  Write-Host 'Installed T9 keyboard typed [你好2a] in the test editor'
} finally {
  try {
    if ($editorProcess -and -not $editorProcess.HasExited) {
      [void]$editorProcess.CloseMainWindow()
      if (-not $editorProcess.WaitForExit(2000)) { $editorProcess.Kill() }
    }
    if ($app -and -not $app.HasExited) {
      $quit = Start-Process $Exe -ArgumentList "--quit --instance $Instance" -PassThru -Wait
      if ($quit.ExitCode -or -not $app.WaitForExit(5000)) { throw 'Test keyboard did not quit' }
    }
  } finally {
    if ($null -ne $previous) { [IO.File]::WriteAllBytes($settings, $previous) }
    else { Remove-Item $settings -ErrorAction SilentlyContinue }
    Remove-Item $keymap -ErrorAction SilentlyContinue
  }
}
