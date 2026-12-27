<#
The installer's window, opened by its .cmd and used as a pilot would, on a made-up X-Plane with a copy of the ASK 21's files.
For us: it is not packed. Leaves pictures in -Pictures.
    powershell -ExecutionPolicy Bypass -File try_window.ps1 -Package OUT\XP-Soar -XPlane DIR -Pictures DIR
#>
param([Parameter(Mandatory)][string]$Package, [Parameter(Mandatory)][string]$XPlane, [Parameter(Mandatory)][string]$Pictures)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing, System.Windows.Forms
Add-Type 'using System; using System.Runtime.InteropServices; public class W { [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f); [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr a, IntPtr b);
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr a, IntPtr b);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr a, System.Text.StringBuilder b); }'
[void][W]::SetProcessDPIAware()
$E = [Windows.Automation.AutomationElement]
$app = Join-Path ([IO.Path]::GetTempPath()) "xps-window-$PID"
[void](New-Item -ItemType Directory $app)
[IO.File]::WriteAllText("$app\x-plane_install_12.txt", $XPlane.Replace('\', '/') + "/`r`nZ:/gone/X-Plane 12/`r`n")
$was = $env:LOCALAPPDATA
$env:LOCALAPPDATA = $app
Start-Process -FilePath "$Package\Install XP-Soar.cmd"  # not hidden: its window would be too
$env:LOCALAPPDATA = $was
$by = New-Object Windows.Automation.PropertyCondition($E::NameProperty, 'XP-Soar for the ASK 21')
$win = $null
for ($i = 0; $i -lt 60 -and -not $win; $i++) { Start-Sleep -Milliseconds 500; $win = $E::RootElement.FindFirst('Children', $by) }
if (-not $win) { throw 'the window did not open' }
function All { $win.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition) }
function Named($name) { All | Where-Object { $_.Current.Name -eq $name } | Select-Object -First 1 }
function Handle($e) { [IntPtr]$e.Current.NativeWindowHandle }
function Click($name) { [void][W]::PostMessage((Handle (Named $name)), 0xF5, [IntPtr]::Zero, [IntPtr]::Zero) }  # BM_CLICK
function Rows {  # LB_GETCOUNT, LB_GETTEXT, LB_GETCURSEL
    $h = Handle (All | Where-Object { $_.Current.ClassName -match 'LISTBOX' } | Select-Object -First 1)
    $n = [int][W]::SendMessage($h, 0x18B, [IntPtr]::Zero, [IntPtr]::Zero); $at = [int][W]::SendMessage($h, 0x188, [IntPtr]::Zero, [IntPtr]::Zero)
    for ($i = 0; $i -lt $n; $i++) { $b = New-Object Text.StringBuilder 600; [void][W]::SendMessage($h, 0x189, [IntPtr]$i, $b); "$(if ($i -eq $at) { '>' } else { ' ' }) $b" }
}
function Said {  # the text box, by its place under the buttons
    $t = All | Where-Object { $_.Current.ClassName -match 'EDIT' } | Sort-Object { $_.Current.BoundingRectangle.Y } | Select-Object -Last 1
    $p = $null
    if ($t.TryGetCurrentPattern([Windows.Automation.ValuePattern]::Pattern, [ref]$p)) { $p.Current.Value } else { $t.Current.Name }
}
function Press($name) {
    $was = Said; Click $name
    for ($i = 0; $i -lt 60; $i++) { Start-Sleep -Milliseconds 300; $now = Said; if ($now -ne $was -and $now -match '^(Done|Nothing)') { break } }
}
function Picture($name) {
    $r = $win.Current.BoundingRectangle
    $b = New-Object Drawing.Bitmap ([int]$r.Width), ([int]$r.Height)
    $g = [Drawing.Graphics]::FromImage($b); $dc = $g.GetHdc()
    [void][W]::PrintWindow([IntPtr]$win.Current.NativeWindowHandle, $dc, 2); $g.ReleaseHdc($dc); $b.Save("$Pictures\$name.png")
}
function Tell($what) { "-- $what"; (Said); Rows }
try {
    Start-Sleep 1
    Tell 'open'; Picture 'window_open'
    Press 'Make a new copy with it'; Tell 'a new copy'; Picture 'window_new'
    Click 'XP-Soar 5.4 inch'; Press 'Put it in the copy chosen'; Tell 'the other instrument'
    Press 'Take XP-Soar out of it'; Tell 'out'; Picture 'window_out'
}
finally {
    $win.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close()
    Remove-Item -Recurse $app
}
