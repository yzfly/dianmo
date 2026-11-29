# Run against an isolated instance started with --hidden and the floating ball enabled.
# Send events only to that process's windows. Explorer and the user's desktop stay running.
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
public static class BallEvents {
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
function Send-Contact($Kind, $Id, $X, $Y) {
  $point = (($Y -band 0xffff) -shl 16) -bor ($X -band 0xffff)
  [void][BallEvents]::SendMessage($ball, $Kind, [IntPtr]$Id, [IntPtr]$point)
}
function Ball-Rect {
  $rect = New-Object T+RECT
  if (-not [T]::GetWindowRect($ball, [ref]$rect)) { throw 'Cannot read ball bounds' }
  $rect
}
$keyboard = [T]::FindOf('DianmoKeyboard', $AppProcessId)
$tray = [T]::FindOf('DianmoTray', $AppProcessId)
$ball = [T]::FindOf('DianmoBall', $AppProcessId)
if ($keyboard -eq 0 -or $tray -eq 0 -or $ball -eq 0) { throw 'Cannot find the test instance windows' }
Wait-For { [T]::IsWindowVisible($ball) -and -not [T]::IsWindowVisible($keyboard) } 'Start the test with the keyboard hidden and the ball visible'

# A second contact ends while the first is dragging. Release near the centre; the ball must snap.
$bounds = Ball-Rect
$work = [T]::Work()
$x = [int](($bounds.left + $bounds.right) / 2)
$y = [int](($bounds.top + $bounds.bottom) / 2)
$middle = [int](($work.left + $work.right) / 2)
Send-Contact 0x0246 501 $x $y
Send-Contact 0x0246 502 $x $y
Send-Contact 0x0245 501 $middle $y
Send-Contact 0x0247 502 $x $y
Send-Contact 0x0247 501 $middle $y
$end = Ball-Rect
$distance = [Math]::Abs(($end.left + $end.right) / 2 - $middle)
$snapped = $distance -gt ($work.right - $work.left) / 4
Write-Output "Two-contact release snapped back to edge: $snapped"
if ($snapped -eq $ExpectLegacyFailures.IsPresent) { throw "Unexpected two-contact result (expected legacy failures: $ExpectLegacyFailures)" }

# Deliver the shell's fullscreen-enter callback, then the notification sent by a new Explorer.
# The new shell never saw the old fullscreen app exit.
$fullscreenMessage = 0x8006
[void][BallEvents]::SendMessage($tray, $fullscreenMessage, [IntPtr]2, [IntPtr]1)
Wait-For { -not [T]::IsWindowVisible($ball) } 'The fullscreen enter notification did not hide the ball'
$taskbarCreated = [BallEvents]::RegisterWindowMessage('TaskbarCreated')
if (-not $taskbarCreated) { throw 'Cannot register TaskbarCreated' }
$shellState = 0
$hr = [BallEvents]::SHQueryUserNotificationState([ref]$shellState)
if ($hr -ne 0 -or $shellState -in 2, 3) { throw "Requires a desktop without an active fullscreen app (HRESULT=$hr state=$shellState)" }
[void][BallEvents]::SendMessage($keyboard, $taskbarCreated, [IntPtr]::Zero, [IntPtr]::Zero)
# The host posts its layout message. Wait for it before observing a negative legacy result.
if ($ExpectLegacyFailures) { Start-Sleep -Milliseconds 500 }
Wait-For { [T]::IsWindowVisible($ball) -ne $ExpectLegacyFailures.IsPresent } 'Unexpected ball visibility after TaskbarCreated'
Write-Output "Taskbar recreated on ordinary desktop: ball visible=$([T]::IsWindowVisible($ball))"

# A new shell's regular enter/exit notifications must still control the ball.
[void][BallEvents]::SendMessage($tray, $fullscreenMessage, [IntPtr]2, [IntPtr]1)
Wait-For { -not [T]::IsWindowVisible($ball) } 'The new shell fullscreen enter did not hide the ball'
[void][BallEvents]::SendMessage($tray, $fullscreenMessage, [IntPtr]2, [IntPtr]::Zero)
Wait-For { [T]::IsWindowVisible($ball) } 'The new shell fullscreen exit did not restore the ball'
Write-Output 'Fullscreen enter/exit after taskbar recreation hid/restored the ball.'
