# Run on a disposable Windows desktop with a complete Dianmo installation.
param([Parameter(Mandatory)][string]$Exe)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../crates/dianmo-win/tests/surface/touch.ps1"
Add-Type -AssemblyName System.Windows.Forms
Add-Type -Name ClipboardKeys -Namespace Test -MemberDefinition @'
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    public static extern void keybd_event(byte key, byte scan, uint flags, System.IntPtr extra);
'@
function Pump([int]$milliseconds) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 25
    } while ($timer.ElapsedMilliseconds -lt $milliseconds)
}
function WaitFor([scriptblock]$condition, [string]$description) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $value = & $condition
        if ($value) { return $value }
        Pump 50
    } while ($timer.Elapsed.TotalSeconds -lt 8)
    throw "Timed out waiting for $description"
}

$instance = 'Privacy' + [Guid]::NewGuid().ToString('N')
$profileDir = Join-Path $env:APPDATA "Dianmo-$instance"
New-Item -ItemType Directory $profileDir | Out-Null
$previousKeymap = $env:DIANMO_KEYMAP
$form = [Windows.Forms.Form]::new()
try {
    @('auto_show=false','clip_history=true','clip_skip_passwords=true','onboarded=true',
      'auto_update=false','show_ball=false','appbar=false') | Set-Content "$profileDir/settings.ini"
    $env:DIANMO_KEYMAP = "$profileDir/keymap.txt"
    $dm = Start-Process $Exe -ArgumentList "--hidden --no-elevate --instance $instance" -PassThru
    $hwnd = WaitFor { [T]::FindOf('DianmoKeyboard', $dm.Id).ToInt64() } 'keyboard window'

    $form.Text = 'Clipboard privacy test'
    foreach ($name in 'normal','password') {
        $field = [Windows.Forms.TextBox]::new()
        $field.Name = $name
        $field.Text = "Synthetic $name"
        $field.UseSystemPasswordChar = $name -eq 'password'
        $field.Dock = 'Top'
        # WinForms blocks native password copying. Simulate an app with its own copy handler.
        $field.Add_KeyDown({
            param($sender, $eventArgs)
            if ($eventArgs.Control -and $eventArgs.KeyCode -eq 'C') {
                # Use the plain control's native WM_COPY without moving focus out of the source field.
                $copy = $sender.FindForm().Controls['normal']
                $saved = $copy.Text
                $copy.Text = $sender.Text
                $copy.SelectAll()
                $copy.Copy()
                $copy.Text = $saved
                $sender.Tag = $true
                $eventArgs.SuppressKeyPress = $true
            }
        })
        $form.Controls.Add($field)
    }
    $form.Show()
    $form.Activate()
    foreach ($name in 'normal','password') {
        $field = $form.Controls[$name]
        $point = $field.PointToScreen([Drawing.Point]::new(8, 8))
        [T]::Click($point.X, $point.Y)
        Pump 1000
        if (!$field.Focused) { throw "$name field did not receive focus" }
        [Test.ClipboardKeys]::keybd_event(0x11, 0, 0, 0) # Ctrl+C
        [Test.ClipboardKeys]::keybd_event(0x43, 0, 0, 0)
        [Test.ClipboardKeys]::keybd_event(0x43, 0, 2, 0)
        [Test.ClipboardKeys]::keybd_event(0x11, 0, 2, 0)
        WaitFor { $field.Tag } "$name copy" | Out-Null
        if ([Windows.Forms.Clipboard]::GetText() -ne $field.Text) { throw "Clipboard did not contain the $name sample" }
        Pump 400
    }
    $form.Hide()
    [T]::PostMessage($hwnd, 0x8001, 1, 0) | Out-Null # Show keyboard.
    $button = WaitFor {
        Get-Content $env:DIANMO_KEYMAP -ErrorAction SilentlyContinue | Where-Object { $_ -match '^clipboard ' }
    } 'clipboard button'
    function ClickKey([string]$row) {
        $null, $x, $y = $row.Split(' ')
        $bounds = [T+RECT]::new()
        [T]::GetWindowRect($hwnd, [ref]$bounds) | Out-Null
        $scale = [T]::GetDpiForWindow($hwnd) / 96
        [T]::Click($bounds.left + [double]$x * $scale, $bounds.top + [double]$y * $scale)
    }
    ClickKey $button
    Pump 200
    # Opening settings makes Dianmo emit a fresh hit map for the visible clipboard panel.
    Start-Process $Exe -ArgumentList "--settings --no-elevate --instance $instance" -Wait
    WaitFor { Select-String '^clearclips |^clip0 ' $env:DIANMO_KEYMAP } 'clipboard panel' | Out-Null
    $cards = @(Select-String '^clip\d+ ' $env:DIANMO_KEYMAP)
    if ($cards.Count -ne 1) { throw "Expected one clipboard history entry after normal and password copies, got $($cards.Count)" }
    [T]::PostMessage([T]::FindOf('DianmoAppWindow', $dm.Id), 0x10, 0, 0) | Out-Null
    $form.Show()
    $form.Activate()
    $normal = $form.Controls['normal']
    $normal.Clear()
    $normal.Focus() | Out-Null
    Pump 300
    ClickKey $cards[0].Line
    WaitFor { $normal.Text -eq 'Synthetic normal' } 'ordinary sample pasted from the sole history entry' | Out-Null
    Write-Output 'PASS: the only entry in Dianmo history pasted the ordinary sample'
} finally {
    $env:DIANMO_KEYMAP = $previousKeymap
    $form.Dispose()
    if ($dm -and !$dm.HasExited) { $dm.Kill(); $dm.WaitForExit() }
    Remove-Item $profileDir -Recurse -Force
}
