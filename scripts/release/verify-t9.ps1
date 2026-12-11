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
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hwnd, int how);
    [DllImport("user32.dll")] public static extern IntPtr SendMessageW(IntPtr hwnd, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int w, int h, uint flags);
    public static void Topmost(IntPtr hwnd, bool on) {
        if (!SetWindowPos(hwnd, new IntPtr(on ? -1 : -2), 0, 0, 0, 0, 0x13))
            throw new Exception("Could not change z-order of test window " + hwnd);
    }
    [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint thread, ref GuiInfo gui);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr hwnd, ref Point p);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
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
    public static int[] KeyPoint(IntPtr keyboard, double x, double y) {
        double scale = GetDpiForWindow(keyboard) / 96.0;
        var point = new Point { X=(int)Math.Round(x * scale), Y=(int)Math.Round(y * scale) };
        if (!ClientToScreen(keyboard, ref point)) throw new Exception("Invalid keyboard HWND");
        IntPtr target = WindowFromPoint(point);
        if (target != keyboard) throw new Exception("Touch target at " + point.X + "," + point.Y + " is HWND " + target + ", expected keyboard HWND " + keyboard);
        return new int[] { point.X, point.Y };
    }
}
'@
$profileDir = Join-Path $env:APPDATA "Dianmo-$Instance"
$settings = Join-Path $profileDir 'settings.ini'
$keymap = Join-Path $profileDir 'verify-t9-keymap.txt'
$settingsMap = Join-Path $profileDir 'verify-t9-settings.txt'
$log = Join-Path $profileDir 'dianmo.log'
$previous = if (Test-Path $settings) { [IO.File]::ReadAllBytes($settings) }
$engineStarts = @(Select-String $log -Pattern 'librime [0-9.]+ started in').Count
$app = $editorProcess = $null
$oldDpi = [T9Window]::SetThreadDpiAwarenessContext([IntPtr](-4))
function Read-Keys {
  $keys = @{}
  foreach ($line in (Get-Content $keymap -ErrorAction SilentlyContinue)) {
    if ($line -match '^(t9_[1-9]) ([0-9.]+) ([0-9.]+)$') { $keys[$Matches[1]] = @([double]$Matches[2], [double]$Matches[3]) }
  }
  $keys
}
function Format-Bounds($r) { "($($r.left),$($r.top))-($($r.right),$($r.bottom))" }
function Keyboard-Rect {
  $bounds = [T+RECT]::new()
  if (-not [T]::GetWindowRect($keyboard, [ref]$bounds)) { throw 'Test keyboard window unavailable' }
  $bounds
}
function Candidate-InkHeight([double]$top, [double]$bottom) {
  # Only the first candidate is blue. Measure its ink on the left half of the real window.
  $origin = [T9Window]::KeyPoint($keyboard, 10, $top)
  $image = [Drawing.Bitmap]::new([int]($width / 2), [int](($bottom - $top) * $scale))
  try {
    $graphics = [Drawing.Graphics]::FromImage($image)
    try { $graphics.CopyFromScreen($origin[0], $origin[1], 0, 0, $image.Size) }
    finally { $graphics.Dispose() }
    $first = $image.Height
    $last = -1
    for ($y = 0; $y -lt $image.Height; $y++) {
      for ($x = 0; $x -lt $image.Width; $x++) {
        $pixel = $image.GetPixel($x, $y)
        if ($pixel.B -gt $pixel.R + 100 -and $pixel.B -gt $pixel.G + 65) {
          $first = [Math]::Min($first, $y)
          $last = $y
          break
        }
      }
    }
    [Math]::Max(0, $last - $first + 1)
  } finally { $image.Dispose() }
}
function Wait-For($Check, $Description) {
  $until = [DateTime]::UtcNow.AddSeconds(5)
  do {
    if (& $Check) { return }
    Start-Sleep -Milliseconds 40
  } while ([DateTime]::UtcNow -lt $until)
  throw "Timed out waiting for $Description"
}
function Toggle-Floating([bool]$enable) {
  # The test editor can cover the settings sidebar when this background process opens Settings.
  [void][T9Window]::ShowWindow($form, 0) # SW_HIDE
  [void][T]::PostMessage($keyboard, 0x8001, 2, 0)
  Wait-For { -not [T]::IsWindowVisible($keyboard) } 'keyboard to hide'
  Remove-Item $settingsMap -ErrorAction SilentlyContinue
  Start-Process $Exe -ArgumentList "--settings --no-elevate --instance $Instance" -Wait
  foreach ($control in '键盘', 'floating_keyboard') {
    $pattern = '^' + [regex]::Escape($control) + "`t"
    Wait-For {
      (Test-Path -LiteralPath $settingsMap) -and (Select-String -LiteralPath $settingsMap -Pattern $pattern -Quiet)
    } "settings control $control"
    $row = (Select-String $settingsMap -Pattern $pattern).Line -split "`t"
    $panel = [T]::FindOf('DianmoAppWindow', $app.Id)
    [T9Window]::Topmost($panel, $true)
    [void][T9Window]::SetForegroundWindow($panel)
    $point = [T9Window]::KeyPoint($panel, [double]$row[1], [double]$row[2])
    [T]::Click($point[0], $point[1])
  }
  $value = $enable.ToString().ToLowerInvariant()
  Wait-For { Select-String $settings -Pattern "^floating_keyboard=$value$" -Quiet } "floating_keyboard=$value"
  [void][T]::PostMessage($panel, 0x10, 0, 0)
  Wait-For { -not [T]::IsWindowVisible($panel) } 'settings to close'
  [void][T]::PostMessage($keyboard, 0x8001, 1, 0)
  Wait-For { [T]::IsWindowVisible($keyboard) } 'keyboard to reappear'
}
try {
  $originalWork = [T]::Work()
  # Exercise the AppBar on disposable runners. Keep personal machines' work areas untouched.
  $reserveSpace = ($env:RUNNER_ENVIRONMENT -eq 'github-hosted').ToString().ToLowerInvariant()
  Set-Content $settings -Encoding ascii -Value @('schema=t9', 'height=1.5', 'candidate_size=xlarge', 'onboarded=true', 'auto_show=false', "appbar=$reserveSpace", 'auto_update=false')
  $start = [Diagnostics.ProcessStartInfo]::new($Exe, "--no-elevate --instance $Instance")
  $start.UseShellExecute = $false
  $start.Environment['DIANMO_KEYMAP'] = $keymap
  $start.Environment['DIANMO_SETTINGSMAP'] = $settingsMap
  $start.Environment['DIANMO_NO'] = 'focus,clipboard,ball,settings-checks'
  $app = [Diagnostics.Process]::Start($start)
  $deadline = [DateTime]::UtcNow.AddSeconds(25)
  do {
    if ($app.HasExited) { throw 'Test keyboard exited before becoming ready' }
    $keyboard = [T]::FindOf('DianmoKeyboard', $app.Id)
    $keys = Read-Keys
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
  function Focus-Editor {
    [void][T9Window]::ShowWindow($form, 5) # SW_SHOW
    [T9Window]::Topmost($form, $true)
    [void][T9Window]::SetForegroundWindow($form)
    if (-not [T9Window]::Focused($edit)) {
      $click = [T9Window]::EditorClickPoint($edit)
      [T]::Click($click[0], $click[1])
    }
    $deadline = [DateTime]::UtcNow.AddSeconds(3)
    while (-not [T9Window]::Focused($edit) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 30 }
    [T9Window]::Topmost($form, $false)
  }
  Focus-Editor
  function Assert-EditorFocus {
    if (-not [T9Window]::Focused($edit)) { throw "Test textbox HWND $edit did not retain foreground focus (foreground $([T]::GetForegroundWindow()), expected $form)" }
  }
  function Send-TouchFrame($point, [int]$flags) {
    $pixel = New-Object T+POINT
    $pixel.x = $point[0]
    $pixel.y = $point[1]
    $info = New-Object T+POINTER_INFO
    $info.pointerType = 2 # PT_TOUCH
    $info.pointerId = 1
    $info.pointerFlags = $flags
    $info.ptPixelLocation = $pixel
    $contact = New-Object T+POINTER_TOUCH_INFO
    $contact.pointerInfo = $info
    if (-not [T]::InjectTouchInput(1, [T+POINTER_TOUCH_INFO[]]@($contact))) {
      $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
      throw "InjectTouchInput failed at $($point -join ',') (flags $flags, Win32 $errorCode)"
    }
  }
  function Send-KeyGesture([int]$digit, [int]$holdMs = 0, [double]$slide = 0) {
    Assert-EditorFocus
    $x, $y = $keys["t9_$digit"]
    $startPoint = [T9Window]::KeyPoint($keyboard, $x, $y)
    $endPoint = [T9Window]::KeyPoint($keyboard, $x + $slide, $y)
    Send-TouchFrame $startPoint 0x10006 # DOWN | INRANGE | INCONTACT
    $point = $startPoint
    try {
      $held = [Diagnostics.Stopwatch]::StartNew()
      do {
        Start-Sleep -Milliseconds 30
        Send-TouchFrame $startPoint 0x20006 # UPDATE | INRANGE | INCONTACT
      } while ($held.ElapsedMilliseconds -lt $holdMs)
      if ($slide) {
        Start-Sleep -Milliseconds 20
        Send-TouchFrame $endPoint 0x20006
        $point = $endPoint
      }
      Assert-EditorFocus
      Start-Sleep -Milliseconds 20
      Send-TouchFrame $point 0x40000 # UP at the last UPDATE position
    } catch {
      try { Send-TouchFrame $point 0x48000 } catch {} # UP | CANCELED
      throw
    }
    Start-Sleep -Milliseconds 50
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

  function Placement-Key {
    $line = (Select-String -LiteralPath $keymap -Pattern '^floating ').Line
    if (-not $line) { throw 'Placement button missing from the idle toolbar' }
    $fields = $line -split ' '
    @([double]$fields[1], [double]$fields[2])
  }
  $dockedKey = Placement-Key
  $docked = Keyboard-Rect
  $dockedWork = [T]::Work()
  Toggle-Floating $true
  $floating = Keyboard-Rect
  Wait-For { ([T]::Work()).Equals($originalWork) } 'the full work area in floating mode'
  $area = [T]::Work()
  $width = $floating.right - $floating.left
  $height = $floating.bottom - $floating.top
  if ($width -ge ($docked.right - $docked.left)) { throw "Floating keyboard is not compact: $(Format-Bounds $floating)" }
  Focus-Editor
  Assert-EditorFocus
  # Clicking the restored editor can place its caret in the middle of the previous test text.
  $endOfText = [IntPtr]([T]::Text($edit).Length)
  [void][T9Window]::SendMessageW($edit, 0xB1, $endOfText, $endOfText) # EM_SETSEL
  $scale = [T]::GetDpiForWindow($keyboard) / 96.0
  $grip = [T9Window]::KeyPoint($keyboard, $width / (2 * $scale), $height / $scale - 16)
  # Move toward the opposite side and keep every injected touch inside the work area.
  $left = if ($floating.left - $area.left -gt ($area.right - $floating.right)) { $area.left } else { $area.right - $width }
  $top = if ($floating.top - $area.top -gt ($area.bottom - $floating.bottom)) { $area.top } else { $area.bottom - $height }
  $end = @([int]($grip[0] + $left - $floating.left), [int]($grip[1] + $top - $floating.top))
  Send-TouchFrame $grip 0x10006
  try {
    Start-Sleep -Milliseconds 60
    Send-TouchFrame $end 0x20006
    Start-Sleep -Milliseconds 60
    Send-TouchFrame $end 0x40000
  } catch {
    try { Send-TouchFrame $end 0x48000 } catch {}
    throw
  }
  Wait-For {
    $moved = Keyboard-Rect
    [Math]::Abs($moved.left - $left) -le 2 -and [Math]::Abs($moved.top - $top) -le 2
  } 'keyboard to follow the grip horizontally and vertically'
  Assert-EditorFocus
  $keys = Read-Keys
  foreach ($digit in 6, 4, 4, 2, 6) { Send-KeyGesture $digit }
  Wait-For { Select-String $keymap -Pattern '^expand ' -Quiet } 'candidate bar after typing 64426'
  $chevron = (Select-String $keymap -Pattern '^expand ').Line -split ' '
  $barHeight = 2 * [double]$chevron[2]
  $rowHeight = $keys['t9_5'][1] - $keys['t9_2'][1]
  Add-Type -AssemblyName System.Drawing
  $stripInk = Candidate-InkHeight 1 $barHeight
  $point = [T9Window]::KeyPoint($keyboard, [double]$chevron[1], [double]$chevron[2])
  [T]::Click($point[0], $point[1])
  Wait-For { (Candidate-InkHeight 1 $barHeight) -eq 0 } 'the candidate strip to give way to the grid'
  $gridInk = Candidate-InkHeight $barHeight ($barHeight + $rowHeight)
  if ($gridInk -lt 8 -or [Math]::Abs($stripInk - $gridInk) -gt 2) {
    throw "First candidate ink height is ${stripInk}px in the strip and ${gridInk}px in the expanded grid"
  }
  Write-Host "Tall floating keyboard drew the first candidate at ${stripInk}px in the strip and ${gridInk}px in the grid"
  $point = [T9Window]::KeyPoint($keyboard, 35, $barHeight + $rowHeight / 2)
  [T]::Click($point[0], $point[1])
  Assert-Typed '你好2a你好'
  Send-KeyGesture 5 600
  Assert-Typed '你好2a你好5'
  $floatingKey = Placement-Key
  $moved = Keyboard-Rect
  Toggle-Floating $false
  Wait-For { ([T]::Work()).Equals($dockedWork) } 'the original docked work area'
  $restored = Keyboard-Rect
  if ($restored.left -ne $docked.left -or $restored.right -ne $docked.right -or $restored.bottom -ne $docked.bottom) {
    throw "Could not restore docking: $(Format-Bounds $restored), expected $(Format-Bounds $docked)"
  }
  Focus-Editor
  Assert-EditorFocus
  function Tap-Placement($coords, $expectedSetting, $expectedWidth) {
    $point = [T9Window]::KeyPoint($keyboard, $coords[0], $coords[1])
    Write-Host "Tap placement at client ($coords), screen ($point), window $(Format-Bounds (Keyboard-Rect))"
    Send-TouchFrame $point 0x10006
    try {
      Start-Sleep -Milliseconds 30
      Send-TouchFrame $point 0x20006
      Start-Sleep -Milliseconds 20
      Send-TouchFrame $point 0x40000
    } catch {
      try { Send-TouchFrame $point 0x48000 } catch {}
      throw
    }
    Wait-For {
      $rect = Keyboard-Rect
      ($rect.right - $rect.left) -eq $expectedWidth -and
        (Select-String -LiteralPath $settings -Pattern "^floating_keyboard=$expectedSetting$" -Quiet)
    } "toolbar to set floating_keyboard=$expectedSetting and width $expectedWidth"
    Assert-EditorFocus
  }
  Tap-Placement $dockedKey 'true' $width
  Wait-For { ([T]::Work()).Equals($originalWork) } 'the AppBar to release the work area'
  Wait-For { (Keyboard-Rect).Equals($moved) } "the floating toolbar at $(Format-Bounds $moved), current $(Format-Bounds (Keyboard-Rect))"
  Tap-Placement $floatingKey 'false' ($docked.right - $docked.left)
  Wait-For { ([T]::Work()).Equals($dockedWork) } 'toolbar to restore the docked work area'
  Write-Host 'Toolbar switched between floating and docked with editor focus preserved and settings saved'
  Write-Host "Floating T9 moved from $(Format-Bounds $floating) to $(Format-Bounds $moved); typed 你好5 into the original editor and restored docking"
} catch {
  Get-Content -LiteralPath $settingsMap -TotalCount 8 -ErrorAction SilentlyContinue | Out-Host
  Get-Content -LiteralPath $log -Tail 24 -ErrorAction SilentlyContinue | Out-Host
  throw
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
    if ($oldDpi -ne [IntPtr]::Zero) { [void][T9Window]::SetThreadDpiAwarenessContext($oldDpi) }
    if ($null -ne $previous) { [IO.File]::WriteAllBytes($settings, $previous) }
    else { Remove-Item $settings -ErrorAction SilentlyContinue }
    Remove-Item $keymap, $settingsMap -ErrorAction SilentlyContinue
  }
}
