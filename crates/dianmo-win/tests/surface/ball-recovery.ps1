# Run against an isolated instance started with --hidden and the floating ball enabled.
# Run on an isolated Windows test desktop. Touch only the test ball and send shell events to its windows.
param(
  [Parameter(Mandatory)][int]$AppProcessId,
  [switch]$ExpectLegacyFailures
)
$ErrorActionPreference = 'Stop'
if (-not ('T' -as [type])) { . "$PSScriptRoot/touch.ps1" }
if (-not ('BallEvents' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class BallEvents {
  [StructLayout(LayoutKind.Sequential)] public struct Point { public int x,y; }
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point point);
  [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
  public static IntPtr WindowAt(int x, int y) { return WindowFromPoint(new Point {x=x, y=y}); }
  [StructLayout(LayoutKind.Sequential)] struct Rect { public int left,top,right,bottom; }
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hwnd, out Rect bounds);
  [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr hwnd, StringBuilder name, int size);
  public static string Describe(IntPtr hwnd) {
    if (hwnd == IntPtr.Zero) return "HWND=0";
    var name = new StringBuilder(256);
    uint pid; Rect r;
    GetWindowThreadProcessId(hwnd, out pid);
    GetClassName(hwnd, name, name.Capacity);
    GetWindowRect(hwnd, out r);
    return String.Format("HWND={0} PID={1} class={2} bounds=({3},{4})-({5},{6})", hwnd, pid, name, r.left, r.top, r.right, r.bottom);
  }
  [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int state);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern uint RegisterWindowMessage(string name);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
}
'@
}
function Wait-For($Condition, $Failure) {
  $deadline = [DateTime]::UtcNow.AddSeconds(5)
  do {
    if (& $Condition) { return }
    Start-Sleep -Milliseconds 40
  } while ([DateTime]::UtcNow -lt $deadline)
  throw $Failure
}
function New-Contact([uint32]$Id, [int]$X, [int]$Y, [int]$Flags) {
  $point = New-Object T+POINT
  $point.x = $X
  $point.y = $Y
  $info = New-Object T+POINTER_INFO
  $info.pointerType = 2
  $info.pointerId = $Id
  $info.pointerFlags = $Flags
  $info.ptPixelLocation = $point
  $contact = New-Object T+POINTER_TOUCH_INFO
  $contact.pointerInfo = $info
  $contact
}
function Send-Frame([T+POINTER_TOUCH_INFO[]]$Contacts) {
  if (-not [T]::InjectTouchInput($Contacts.Length, $Contacts)) {
    throw [ComponentModel.Win32Exception]::new([Runtime.InteropServices.Marshal]::GetLastWin32Error())
  }
  Start-Sleep -Milliseconds 35
}
function Ball-Rect {
  $rect = New-Object T+RECT
  if (-not [T]::GetWindowRect($ball, [ref]$rect)) { throw 'Cannot read ball bounds' }
  $rect
}
# Read fresh bounds on each pass: the idle ball changes size and moves toward the edge.
function Find-BallPoint([int]$ExcludeX = [int]::MinValue) {
  $deadline = [DateTime]::UtcNow.AddSeconds(8)
  $previous = ''
  do {
    $r = Ball-Rect
    $dpi = [T]::GetDpiForWindow($ball)
    $geometry = "$(Fmt $r) @$dpi"
    $cx = [int](($r.left + $r.right) / 2)
    $cy = [int](($r.top + $r.bottom) / 2)
    $step = [Math]::Max(2, [int](($r.right - $r.left) * 0.15))
    if ($geometry -eq $previous -and [T]::IsWindowVisible($ball)) {
      foreach ($offset in @(@(0,0), @(1,0), @(-1,0), @(0,1), @(0,-1))) {
        $px = $cx + $step * $offset[0]
        $py = $cy + $step * $offset[1]
        if ($px -ne $ExcludeX -and [BallEvents]::WindowAt($px,$py) -eq $ball) {
          return [pscustomobject]@{ X = $px; Y = $py; CenterX = $cx }
        }
      }
    }
    $previous = $geometry
    Start-Sleep -Milliseconds 70
  } while ([DateTime]::UtcNow -lt $deadline)
  $hit = [BallEvents]::WindowAt($cx,$cy)
  throw "No hit inside test ball ($([BallEvents]::Describe($ball)) DPI=$dpi). At ($cx,$cy): $([BallEvents]::Describe($hit))"
}
$keyboard = [T]::FindOf('DianmoKeyboard', $AppProcessId)
$tray = [T]::FindOf('DianmoTray', $AppProcessId)
$ball = [T]::FindOf('DianmoBall', $AppProcessId)
if ($keyboard -eq 0 -or $tray -eq 0 -or $ball -eq 0) { throw 'Cannot find the test instance windows' }
Wait-For { [T]::IsWindowVisible($ball) -and -not [T]::IsWindowVisible($keyboard) } 'Start the test with the keyboard hidden and the ball visible'

# Deliver the shell's fullscreen-enter callback, then the notification sent by a new Explorer.
# The new shell never saw the old fullscreen app exit.
$fullscreenMessage = 0x8006
[void][BallEvents]::SendMessage($tray, $fullscreenMessage, [IntPtr]2, [IntPtr]1)
Wait-For { -not [T]::IsWindowVisible($ball) } 'The fullscreen enter notification did not hide the ball'
$taskbarCreated = [BallEvents]::RegisterWindowMessage('TaskbarCreated')
if (-not $taskbarCreated) { throw 'Cannot register TaskbarCreated' }
$shellState = 0
$hr = [BallEvents]::SHQueryUserNotificationState([ref]$shellState)
if ($hr -ne 0) { throw "Cannot query shell notification state (HRESULT=$hr)" }
$expectVisible = -not $ExpectLegacyFailures -and $shellState -notin 2, 3
[void][BallEvents]::SendMessage($keyboard, $taskbarCreated, [IntPtr]::Zero, [IntPtr]::Zero)
# The host posts its layout message. Wait for it before observing a negative legacy result.
if (-not $expectVisible) { Start-Sleep -Milliseconds 500 }
Wait-For { [T]::IsWindowVisible($ball) -eq $expectVisible } 'Unexpected ball visibility after TaskbarCreated'
Write-Output "Taskbar recreated with shell state $shellState, ball visible=$([T]::IsWindowVisible($ball))"

# A new shell's regular enter/exit notifications must still control the ball.
[void][BallEvents]::SendMessage($tray, $fullscreenMessage, [IntPtr]2, [IntPtr]1)
Wait-For { -not [T]::IsWindowVisible($ball) } 'The new shell fullscreen enter did not hide the ball'
[void][BallEvents]::SendMessage($tray, $fullscreenMessage, [IntPtr]2, [IntPtr]::Zero)
Wait-For { [T]::IsWindowVisible($ball) } 'The new shell fullscreen exit did not restore the ball'
Write-Output 'Fullscreen enter/exit after taskbar recreation hid/restored the ball.'

# Start each new contact on our own window. Moves and releases stay with the captured contact.
$oldDpi = [BallEvents]::SetThreadDpiAwarenessContext([IntPtr](-4))
try {
  $start = Find-BallPoint
  $x = $start.X
  $y = $start.Y
  $work = [T]::Work()
  $middle = [int](($work.left + $work.right) / 2)
  $dragX = $middle + $x - $start.CenterX
  $down = 0x10006
  $move = 0x20006
  $up = 0x40000
  $active = @()
  try {
    if ([BallEvents]::WindowAt($x,$y) -ne $ball) { throw 'Test ball moved before the first contact' }
    Send-Frame @((New-Contact 1 $x $y $down))
    $active = @((New-Contact 1 $x $y $up))
    Send-Frame @((New-Contact 1 $dragX $y $move))
    $active = @((New-Contact 1 $dragX $y $up))
    $atMiddle = {
      $r = Ball-Rect
      [Math]::Abs(($r.left + $r.right) / 2 - $middle) -lt 4
    }
    Wait-For $atMiddle "First contact did not drag the ball from $x to $middle. Current bounds: $(Fmt (Ball-Rect))"
    Write-Output "First contact dragged ball from x=$x to x=$middle. Bounds: $(Fmt (Ball-Rect))"
    $second = Find-BallPoint -ExcludeX $dragX
    $secondX = $second.X
    $secondY = $second.Y
    if ([BallEvents]::WindowAt($secondX,$secondY) -ne $ball) { throw 'Test ball moved before the second contact' }
    Send-Frame @((New-Contact 1 $dragX $y $move), (New-Contact 2 $secondX $secondY $down))
    $active = @((New-Contact 1 $dragX $y $up), (New-Contact 2 $secondX $secondY $up))
    Send-Frame @((New-Contact 1 $dragX $y $move), (New-Contact 2 $secondX $secondY $up))
    $active = @((New-Contact 1 $dragX $y $up))
    if (-not (& $atMiddle)) { throw 'Ball left the centre before its dragging contact ended' }
    Send-Frame $active
    $active = @()
  } finally {
    if ($active.Count) { Send-Frame $active }
  }
  if ($ExpectLegacyFailures) {
    Start-Sleep -Milliseconds 200
    if (-not (& $atMiddle)) { throw "Expected old ball to stay stranded at the centre. Bounds: $(Fmt (Ball-Rect))" }
  } else {
    Wait-For {
      $end = Ball-Rect
      [Math]::Abs(($end.left + $end.right) / 2 - $middle) -gt ($work.right - $work.left) / 4
    } 'Ball did not snap to an edge after the dragging contact ended'
  }
  Write-Output "After the dragging contact ended: bounds=$(Fmt (Ball-Rect)); legacy=$ExpectLegacyFailures"
} finally {
  if ($oldDpi -ne [IntPtr]::Zero) { [void][BallEvents]::SetThreadDpiAwarenessContext($oldDpi) }
}
