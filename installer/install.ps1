<#
Put XP-Soar in the pilot's own copy of X-Plane 12's ASK 21, on Windows, with nothing else installed: no Python, no other plugin.
With no arguments it opens a window. Made for Windows PowerShell 5.1, which every Windows has; plain ASCII.

    install.ps1 -Do list    -XPlane DIR                     the copies of the ASK 21 there, and what each has
    install.ps1 -Do new     -XPlane DIR                     a copy of the ASK 21, made for XP-Soar
    install.ps1 -Do install -Copy DIR [-Instrument XPSoar7|XPSoar]     put it in, bring it up to date, or change it for the other
    install.ps1 -Do remove  -Copy DIR                       take it out; the glider is as it was before

The same work as reference.py, step by step, and test_windows.py holds the two against each other, byte by byte. What it
changes: one more object and the name in ASK21.acf; the magnet of the tablet arm out of ASK21_cockpit.obj; xLua 2 in place of
xLua 1; XP-Soar's folder among xLua's scripts. What was there before is kept in the copy's folder xp-soar-before. All is worked
out before the first file is written; if writing fails, what was written is undone. X-Plane's own ASK 21 is only read.
Text is handled as latin-1, which gives back every byte.
#>
param([ValidateSet('', 'list', 'new', 'install', 'remove')][string]$Do = '', [string]$XPlane = '', [string]$Copy = '',
    [ValidateSet('XPSoar7', 'XPSoar')][string]$Instrument = 'XPSoar7', [string]$Files = '')

$ErrorActionPreference = 'Stop'
if ($Do) { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false }
Set-StrictMode -Version 2
if (-not $Files) { $Files = Split-Path -Parent $MyInvocation.MyCommand.Path }
# PowerShell takes $acf and $ACF for the same name: these have names that nothing else has
$Latin1 = [Text.Encoding]::GetEncoding(28591)
$Numbers = [Globalization.CultureInfo]::InvariantCulture

$ACF_FILE = 'ASK21.acf'; $COCKPIT_FILE = 'ASK21_cockpit.obj'
$LIST_NAME = 'Schleicher ASK 21'; $NEW_NAME = 'Schleicher ASK 21 XP-Soar'
$BEFORE_DIR = 'xp-soar-before'
$IN_USE = '.in-use'  # added to the name of a file which had to make room while X-Plane had it open
$INSTRUMENTS = [ordered]@{ XPSoar7 = '7 inch'; XPSoar = '5.4 inch' }

$ARM = '0.188052 0.095418 0.941534'; $ARM_LEFT = '24'; $ARM_UP = '10'; $ARM_PROUD = '0.0018'
$HINGE = '0.004353 0.135487 0.520378'; $AXIS = '-1.000000 -0.000271 0.000000'
$CANOPY = 'sim/flightmodel2/misc/custom_slider_ratio[0]'
$ARM_OBJECT = 'instruments/xPad/xPad_arm.obj'
$MAGNET_LINE = 'MAGNET magnet xpad 0.187757 0.095384 0.943334'

# for the ASK 21; the polar was measured in X-Plane's own
$SETTINGS = [ordered]@{ size = '54'; own_vario = '1'; gust_compensation = '1'; polar_mass_kg = '541'; polar_turn_ms = '0.85'
    polar = '77 0.86, 80 0.86, 90 0.86, 100 0.90, 120 1.11, 140 1.50, 150 1.82, 160 2.23, 170 2.80' }
$OURS = [regex]'(?m)^(P _obja/\d+/_v10_att_file_stl )(\S*/scripts/(XPSoar7?)/3D/XPSoar7?\.obj)(\r?)$'

function Stop-With($text) { throw (New-Object InvalidOperationException $text) }  # why not, in words for the pilot
function Read-Bytes($path) { return , [IO.File]::ReadAllBytes($path) }
function Read-Text($path) { return $Latin1.GetString([IO.File]::ReadAllBytes($path)) }
function Test-Same($a, $b) {
    if ($a.Length -ne $b.Length) { return $false }
    return [Convert]::ToBase64String($a) -ceq [Convert]::ToBase64String($b)
}
function Count-Of($text, $what) { return ([regex]::Matches($text, [regex]::Escape($what))).Count }

# --- the texts -------------------------------------------------------------------------------------------------------

function Get-ObjectPath($instrument) { return "../plugins/xlua/scripts/$instrument/3D/$instrument.obj" }

function Add-Object($acf, $path) {
    $eol = if ($acf.Contains("`r`n")) { "`r`n" } else { "`n" }
    $counts = [regex]::Matches($acf, '(?m)^P _obja/count (\d+)')
    if ($counts.Count -ne 1) { Stop-With 'the list of objects in the aircraft file is not as expected' }
    $n = [int]$counts[0].Groups[1].Value
    if ($acf.Contains("P _obja/$n/") -or ($n -and -not $acf.Contains("P _obja/$($n - 1)/"))) {
        Stop-With 'the list of objects in the aircraft file is not as expected'
    }
    $zero = '0.000000000'
    $slot = [ordered]@{ _obj_flags = '16385'; _v10_att_body = '-1'; _v10_att_file_stl = $path; _v10_att_gear = '-1'
        _v10_att_phi_ref = $zero; _v10_att_psi_ref = $zero; _v10_att_the_ref = $zero; _v10_att_wing = '-1'
        _v10_att_x_acf_prt_ref = $zero; _v10_att_y_acf_prt_ref = $zero; _v10_att_z_acf_prt_ref = $zero
        _v10_is_internal = '0'; _v10_steers_with_gear = '0' }
    $lines = ''
    foreach ($k in $slot.Keys) { $lines += "P _obja/$n/$k $($slot[$k])$eol" }
    return $acf.Replace("P _obja/count $n$eol", $lines + "P _obja/count $($n + 1)$eol")
}

function Remove-Object($acf) {  # ours, which is the last one: nobody else's number changes
    $there = $OURS.Matches($acf)
    if ($there.Count -ne 1) { Stop-With 'there is not one XP-Soar in this copy' }
    $n = [int][regex]::Match($there[0].Value, '\d+').Value
    $eol = if ($acf.Contains("`r`n")) { "`r`n" } else { "`n" }
    if (-not $acf.Contains("P _obja/count $($n + 1)$eol")) {
        Stop-With 'objects were added to the glider after XP-Soar: take it out in Plane Maker, or make a new copy'
    }
    $acf = [regex]::Replace($acf, "(?m)^P _obja/$n/[^\n]*\n", '')
    return $acf.Replace("P _obja/count $($n + 1)$eol", "P _obja/count $n$eol")
}

function Set-Name($acf, $from, $to) {
    return [regex]::Replace($acf, "(?m)^P acf/_name $([regex]::Escape($from))(\r?)$", { param($m) "P acf/_name $to" + $m.Groups[1].Value })
}

function Remove-Magnet($cockpit) {  # the same text if it is already out; none if there is another one
    $lines = [regex]::Matches($cockpit, '(?m)^MAGNET magnet xpad [^\r\n]*\r?\n')
    if ($lines.Count -eq 0) { return $cockpit }
    if ($lines.Count -ne 1 -or -not $lines[0].Value.StartsWith($MAGNET_LINE, [StringComparison]::Ordinal)) { return $null }
    return $cockpit.Replace($lines[0].Value, '')
}

function Get-Settings($ini) {
    $out = [ordered]@{}
    foreach ($m in [regex]::Matches($ini, '(?m)^(\w+) =[ \t]*([^\r\n]*?)[ \t]*\r?$')) { $out[$m.Groups[1].Value] = $m.Groups[2].Value }
    return $out
}
function Set-Settings($ini, $values, $has) {
    foreach ($key in $values.Keys) {
        if (-not $has.Contains($key)) { continue }
        $line = "$key = $($values[$key])"
        $rx = [regex]"(?m)^$([regex]::Escape($key)) =[^\r\n]*"
        if ($rx.Matches($ini).Count -ne 1) { Stop-With "no setting $key" }
        $ini = $rx.Replace($ini, { param($m) $line })
    }
    return $ini
}

function Get-OnArm($obj) {  # the instrument's object at the end of the glider's tablet arm, moving with the canopy
    $back = (($HINGE.Split(' ') | ForEach-Object { (-[double]::Parse($_, $Numbers)).ToString('0.000000', $Numbers) }) -join ' ')
    $begin = "ANIM_begin`nANIM_trans $HINGE $HINGE`nANIM_rotate_begin $AXIS $CANOPY`n" +
        "ANIM_rotate_key 0 0`nANIM_rotate_key 0.3 0`nANIM_rotate_key 1 45`nANIM_rotate_end`n" +
        "ANIM_trans $back $back`nANIM_trans $ARM $ARM`n" +
        "ANIM_rotate 0 -1 0 $ARM_LEFT $ARM_LEFT 0 1 none`nANIM_rotate -1 0 0 $ARM_UP $ARM_UP 0 1 none`n" +
        "ANIM_trans 0 0 $ARM_PROUD 0 0 $ARM_PROUD`n"
    $rx = [regex]'# GROWN (\S+)'
    if (@(1, 3) -notcontains $rx.Matches($obj).Count) { Stop-With "XP-Soar's own object is damaged" }
    $obj = $rx.Replace($obj, { param($m) $v = [double]::Parse($m.Groups[1].Value, $Numbers).ToString('0.000000', $Numbers); "ANIM_trans 0 $v 0 0 $v 0" })
    foreach ($pair in @(@("# MOUNT_BEGIN`n", $begin), @("# MOUNT_END`n", "ANIM_end`n"))) {
        if ((Count-Of $obj $pair[0]) -ne 1) { Stop-With "XP-Soar's own object is damaged" }
        $obj = $obj.Replace($pair[0], $pair[1])
    }
    return $obj
}

# --- the folders -----------------------------------------------------------------------------------------------------

function Test-Original($folder) {
    $d = New-Object IO.DirectoryInfo ([IO.Path]::GetFullPath($folder).TrimEnd('\', '/'))
    return $d.Name -eq 'Schleicher ASK 21' -and $d.Parent -and $d.Parent.Name -eq 'Laminar Research'  # -eq: any case
}
function Test-Copy($folder) {  # Laminar's ASK 21, and not another author's? By its tablet arm
    if (-not (Test-Path -LiteralPath "$folder\$COCKPIT_FILE" -PathType Leaf) -or -not (Test-Path -LiteralPath "$folder\$ACF_FILE" -PathType Leaf)) { return $false }
    try { return (Read-Text "$folder\$ACF_FILE").Contains($ARM_OBJECT) } catch { return $false }
}
function Find-Copies($folder, $left = 5) {
    try { $entries = [IO.Directory]::GetFileSystemEntries($folder) } catch { return }
    $acfs = @($entries | Where-Object { $_ -like '*.acf' })
    if (@($acfs | Where-Object { [IO.Path]::GetFileName($_) -eq $ACF_FILE }).Count) {
        if (-not (Test-Original $folder) -and (Test-Copy $folder)) { $folder }
    }
    elseif ($left -and -not $acfs.Count) {
        foreach ($e in $entries) {
            $a = [IO.File]::GetAttributes($e)
            if (($a -band [IO.FileAttributes]::Directory) -and -not ($a -band [IO.FileAttributes]::ReparsePoint)) { Find-Copies $e ($left - 1) }
        }
    }
}
function Get-Installed($folder) {
    try { $there = $OURS.Matches((Read-Text "$folder\$ACF_FILE")) } catch { return $null }
    if ($there.Count) { return $there[0].Groups[3].Value }
    return $null
}
function Get-XPlaneOf($folder) {  # X-Plane's folder, from a glider's; none if it is not in one
    $d = New-Object IO.DirectoryInfo ([IO.Path]::GetFullPath($folder))
    while ($d) {
        if ($d.Name -eq 'Aircraft' -and $d.Parent -and [IO.Directory]::Exists("$($d.Parent.FullName)\Resources\plugins")) { return $d.Parent.FullName }
        $d = $d.Parent
    }
    return $null
}
function Find-XPlanes {  # where X-Plane's own installer says there is one
    $list = "$env:LOCALAPPDATA\x-plane_install_12.txt"
    if (-not [IO.File]::Exists($list)) { return }
    foreach ($line in [IO.File]::ReadAllLines($list)) {
        $dir = $line.Trim().Replace('/', '\').TrimEnd('\')
        if ($dir -and (Test-XPlane $dir)) { $dir }
    }
}
function Test-XPlane($dir) {  # Join-Path fails for a drive which is not there
    return [IO.File]::Exists("$dir\Aircraft\Laminar Research\Schleicher ASK 21\ASK21.acf")
}

function New-Copy($xplane) {
    $from = "$xplane\Aircraft\Laminar Research\Schleicher ASK 21"
    if (-not (Test-Path -LiteralPath "$from\$ACF_FILE")) { Stop-With "X-Plane's ASK 21 is not in $from" }
    $to = "$xplane\Aircraft\Extra Aircraft\$NEW_NAME"
    for ($i = 2; Test-Path -LiteralPath $to; $i++) { $to = "$xplane\Aircraft\Extra Aircraft\$NEW_NAME $i" }
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $to))
    Copy-Item -LiteralPath $from -Destination $to -Recurse
    return $to
}

# --- writing ---------------------------------------------------------------------------------------------------------

function Remove-InUse($folder) {  # what Write-File had to rename, once nothing uses it
    $xlua = "$folder\plugins\xlua"
    if (-not (Test-Path -LiteralPath $xlua)) { return }
    foreach ($old in [IO.Directory]::GetFiles($xlua, "*$IN_USE", 'AllDirectories')) { try { [IO.File]::Delete($old) } catch { } }
}
function Write-File($path, $data) {  # all of the file or none of it; Windows does not let go of a plugin in use, but lets it be renamed
    if ((Test-Path -LiteralPath $path -PathType Leaf) -and (Test-Same (Read-Bytes $path) $data)) { return }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    $new = "$path.new"
    try {
        [IO.File]::WriteAllBytes($new, $data)
        if (-not [IO.File]::Exists($path)) { [IO.File]::Move($new, $path); return }
        $old = "$path$IN_USE"  # not File.Replace: of a plugin in use it leaves a file ~RF....TMP
        [IO.File]::Delete($old)
        [IO.File]::Move($path, $old)
        try { [IO.File]::Move($new, $path) } catch { [IO.File]::Move($old, $path); throw }
        try { [IO.File]::Delete($old) } catch { }  # in use: Remove-InUse, next time
    }
    finally { [IO.File]::Delete($new) }
}
function Move-Folder($from, $to) {
    if ([IO.Directory]::Exists($to)) { [IO.Directory]::Delete($to, $true) }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
    [IO.Directory]::Move($from, $to)
}
function Get-Kept($folder, $path) {  # where what was there before is kept
    $kept = "$folder\$BEFORE_DIR" + $path.Substring($folder.Length)
    if ($kept -like '*.acf') { $kept += '.txt' }  # X-Plane lists every .acf it finds
    return $kept
}
function Get-Parts($source, $to) {  # each file under source, by its place under to
    $out = [ordered]@{}
    foreach ($f in [IO.Directory]::GetFiles($source, '*', 'AllDirectories')) {
        $at = $f.Substring($source.Length)
        if ([IO.Path]::GetFileName($at) -eq 'xlua2.xpl') { $at = $at.Substring(0, $at.Length - 9) + 'xlua.xpl' }
        $out["$to$at"] = $f
    }
    return $out
}

function Install-XPSoar($folder, $instrument) {
    $folder = [IO.Path]::GetFullPath($folder).TrimEnd('\')
    if (Test-Original $folder) { Stop-With "this is X-Plane's own ASK 21: use a copy of its folder" }
    foreach ($f in $ACF_FILE, $COCKPIT_FILE) { if (-not [IO.File]::Exists("$folder\$f")) { Stop-With "$f is not in this folder" } }
    if ([IO.Directory]::Exists("$folder\plugins\xlua2")) { Stop-With 'this copy already has an xLua 2 of its own' }
    if (-not [IO.File]::Exists("$Files\xlua2\win_x64\xlua2.xpl") -or -not [IO.File]::Exists("$Files\$instrument\$instrument.lua")) {
        Stop-With "XP-Soar's own files are not complete: unpack the whole zip first, then open the installer in the folder that comes out"
    }
    $xlua = "$folder\plugins\xlua"; $scripts = "$xlua\scripts"

    $text = Read-Text "$folder\$ACF_FILE"; $cockpit = Read-Text "$folder\$COCKPIT_FILE"
    if (-not $text.Contains($ARM_OBJECT)) { Stop-With "this ASK 21 has no tablet arm: is it X-Plane 12's?" }
    $there = $OURS.Matches($text)
    if ($there.Count -gt 1) { Stop-With 'this copy has more than one XP-Soar' }
    if ($there.Count) { $text = $OURS.Replace($text, { param($m) $m.Groups[1].Value + (Get-ObjectPath $instrument) + $m.Groups[4].Value }) }
    else {
        $text = Set-Name (Add-Object $text (Get-ObjectPath $instrument)) $LIST_NAME $NEW_NAME  # a name the pilot gave is kept
        if (-not $cockpit.Contains('MAGNET magnet xpad')) { Stop-With 'the cockpit file is not the one XP-Soar knows' }
    }
    $cockpit = Remove-Magnet $cockpit
    if ($null -eq $cockpit) { Stop-With 'the tablet arm is not where XP-Soar knows it' }
    $ini = Read-Text "$Files\$instrument\config.ini"
    $has = Get-Settings $ini
    $ini = Set-Settings $ini $SETTINGS $has
    foreach ($old in "$scripts\$instrument\config.ini", "$folder\$BEFORE_DIR\$instrument\config.ini") {
        if ([IO.File]::Exists($old)) { $ini = Set-Settings $ini (Get-Settings (Read-Text $old)) $has; break }  # what the pilot changed stays
    }
    $obj = Get-OnArm (Read-Text "$Files\$instrument\3D\$instrument.obj")

    $todo = [ordered]@{}
    $parts = Get-Parts "$Files\xlua2" $xlua
    foreach ($p in $parts.Keys) { $todo[$p] = Read-Bytes $parts[$p] }
    $parts = Get-Parts "$Files\$instrument" "$scripts\$instrument"
    foreach ($p in $parts.Keys) { $todo[$p] = Read-Bytes $parts[$p] }
    $todo["$scripts\$instrument\config.ini"] = $Latin1.GetBytes($ini)
    $todo["$scripts\$instrument\3D\$instrument.obj"] = $Latin1.GetBytes($obj)
    $todo["$folder\$COCKPIT_FILE"] = $Latin1.GetBytes($cockpit)
    $todo["$folder\$ACF_FILE"] = $Latin1.GetBytes($text)  # last: until then the copy flies as before

    Remove-InUse $folder
    $fresh = -not $there.Count
    $other = @($INSTRUMENTS.Keys | Where-Object { $_ -ne $instrument })[0]  # two would run at once
    Write-All $folder $todo $fresh "$scripts\$other" "$folder\$BEFORE_DIR\$other"
    return $fresh
}

function Write-All($folder, $todo, $keep, $aside_from, $aside_to) {  # data none: the file goes
    $longest = ($todo.Keys | Measure-Object Length -Maximum).Maximum + "\$BEFORE_DIR.acf.txt".Length
    if ($longest -ge 245) { Stop-With 'the path of this folder is too long for Windows: move or name the copy so that it is shorter' }
    $undo = @{}; $done = New-Object Collections.ArrayList; $moved = $false
    try {
        foreach ($path in $todo.Keys) {
            $undo[$path] = if ([IO.File]::Exists($path)) { Read-Bytes $path } else { $null }
            if ($keep -and $null -ne $undo[$path] -and -not (Test-Same $undo[$path] $todo[$path])) {
                $kept = Get-Kept $folder $path
                if (-not [IO.File]::Exists($kept)) { Write-File $kept $undo[$path] }
            }
        }
        if ($aside_from -and [IO.Directory]::Exists($aside_from)) { Move-Folder $aside_from $aside_to; $moved = $true }  # with the pilot's settings
        foreach ($path in $todo.Keys) {
            [void]$done.Add($path)
            if ($null -ne $todo[$path]) { Write-File $path $todo[$path] }
            elseif ([IO.File]::Exists($path)) {
                try { [IO.File]::Delete($path) }
                catch { [IO.File]::Delete("$path$IN_USE"); [IO.File]::Move($path, "$path$IN_USE") }
            }
        }
    }
    catch {
        $why = $_.Exception.Message
        $left = @()
        for ($i = $done.Count - 1; $i -ge 0; $i--) {
            try { if ($null -eq $undo[$done[$i]]) { [IO.File]::Delete($done[$i]) } else { Write-File $done[$i] $undo[$done[$i]] } }
            catch { $left += $done[$i] }
        }
        if ($moved) { try { [IO.Directory]::Move($aside_to, $aside_from) } catch { $left += $aside_from } }
        if ($left.Count) { Stop-With "a file could not be written ($why), and these could not be put back: $($left -join ', '). Use another copy" }
        Stop-With "a file could not be written, and nothing was changed ($why)"
    }
}

function Uninstall-XPSoar($folder) {
    $folder = [IO.Path]::GetFullPath($folder).TrimEnd('\')
    $instrument = Get-Installed $folder
    if (-not $instrument) { Stop-With 'this copy has no XP-Soar' }
    $xlua = "$folder\plugins\xlua"; $scripts = "$xlua\scripts"
    $todo = [ordered]@{}
    $text = Set-Name (Remove-Object (Read-Text "$folder\$ACF_FILE")) $NEW_NAME $LIST_NAME
    $todo["$folder\$ACF_FILE"] = $Latin1.GetBytes($text)  # first: from then on the copy asks for nothing of XP-Soar's
    $kept = Get-Kept $folder "$folder\$COCKPIT_FILE"
    if ([IO.File]::Exists($kept) -and (Remove-Magnet (Read-Text $kept)) -ceq (Read-Text "$folder\$COCKPIT_FILE")) { $todo["$folder\$COCKPIT_FILE"] = Read-Bytes $kept }
    $parts = Get-Parts "$Files\xlua2" $xlua
    foreach ($p in $parts.Keys) {
        $kept = Get-Kept $folder $p
        $todo[$p] = if ([IO.File]::Exists($kept)) { Read-Bytes $kept } else { $null }
    }
    Remove-InUse $folder
    Write-All $folder $todo $false "$scripts\$instrument" "$folder\$BEFORE_DIR\$instrument"
    foreach ($d in @([IO.Directory]::GetDirectories($xlua, '*', 'AllDirectories') | Sort-Object Length -Descending)) {
        if (-not [IO.Directory]::GetFileSystemEntries($d).Length -and $d -ne $scripts) { [IO.Directory]::Delete($d) }
    }
}

function Add-Tasks($folder) {  # the tasks folder, with one to begin with if there is none
    $xplane = Get-XPlaneOf $folder
    if (-not $xplane) { return $null }
    $tasks = "$xplane\Output\xp-soar\tasks"
    [void][IO.Directory]::CreateDirectory($tasks)
    if (-not @([IO.Directory]::GetFiles($tasks) | Where-Object { $_ -match '\.(cup|pln)$' }).Count -and [IO.Directory]::Exists("$Files\tasks")) {
        foreach ($f in [IO.Directory]::GetFiles("$Files\tasks", '*.cup')) { [IO.File]::Copy($f, "$tasks\$([IO.Path]::GetFileName($f))") }
    }
    return $tasks
}

# --- the window ------------------------------------------------------------------------------------------------------

function Show-Window {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [Windows.Forms.Application]::EnableVisualStyles()
    $form = New-Object Windows.Forms.Form -Property @{ Text = 'XP-Soar for the ASK 21'; ClientSize = '640,430'; StartPosition = 'CenterScreen'
        Font = (New-Object Drawing.Font 'Segoe UI', 9.75); FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; AutoScaleMode = 'Dpi' }
    function Add-Control($kind, $x, $y, $w, $h, $text) {
        $c = New-Object "Windows.Forms.$kind" -Property @{ Left = $x; Top = $y; Width = $w; Height = $h; Text = $text }
        $form.Controls.Add($c)
        return $c
    }
    [void](Add-Control Label 14 16 90 22 'X-Plane 12')
    $where = Add-Control ComboBox 106 12 420 26 ''
    $where.DropDownStyle = 'DropDownList'
    $browse = Add-Control Button 536 11 90 28 'Other...'
    [void](Add-Control Label 14 52 612 22 'Your copies of the ASK 21 (X-Plane''s own is never changed):')
    $list = Add-Control ListBox 14 76 612 130 ''
    $big = Add-Control RadioButton 14 216 200 24 'XP-Soar 7 inch, with tasks'
    $small = Add-Control RadioButton 220 216 200 24 'XP-Soar 5.4 inch'
    $big.Checked = $true
    $new = Add-Control Button 14 248 200 34 'Make a new copy with it'
    $put = Add-Control Button 220 248 200 34 'Put it in the copy chosen'
    $out = Add-Control Button 426 248 200 34 'Take XP-Soar out of it'
    $said = Add-Control TextBox 14 294 612 122 ''
    $said.Multiline = $true; $said.ReadOnly = $true; $said.ScrollBars = 'Vertical'
    $copies = New-Object Collections.ArrayList
    $say = { param($text) $said.Text = $text.Replace("`n", "`r`n"); $form.Refresh() }
    $chosen = { if ($small.Checked) { 'XPSoar' } else { 'XPSoar7' } }
    $refill = {
        param($select)
        $list.Items.Clear(); $copies.Clear()
        if ($where.SelectedItem) {
            foreach ($c in @(Find-Copies "$($where.SelectedItem)\Aircraft")) {
                [void]$copies.Add($c)
                Remove-InUse $c
                $has = Get-Installed $c
                $what = if ($has) { "has the $($INSTRUMENTS[$has])" } else { 'without XP-Soar' }
                [void]$list.Items.Add("$($c.Substring($where.SelectedItem.Length + 10))   ($what)")
                if ($c -eq $select) { $list.SelectedIndex = $list.Items.Count - 1 }
            }
        }
        $put.Enabled = $out.Enabled = $list.SelectedIndex -ge 0
        $new.Enabled = [bool]$where.SelectedItem
    }
    $try = {
        param($work)
        $form.Cursor = 'WaitCursor'
        try { & $work } catch { & $say "Nothing was changed: $($_.Exception.Message)." } finally { $form.Cursor = 'Default' }
    }
    $finish = {
        param($folder, $fresh)
        $tasks = Add-Tasks $folder
        & $refill $folder
        $name = $INSTRUMENTS[(& $chosen)]
        & $say ("Done: the $name is in $folder`nLoad that ASK 21 in X-Plane; if you are sitting in it now, choose Developer, Reload the Current Aircraft and Art." +
            $(if ($tasks -and (Get-Installed $folder) -eq 'XPSoar7') { "`nTasks (CUP and PLN files) go in $tasks" }))
    }
    $list.Add_SelectedIndexChanged({ $put.Enabled = $out.Enabled = $list.SelectedIndex -ge 0 })
    $where.Add_SelectedIndexChanged({ & $refill $null })
    $browse.Add_Click({
        $d = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = 'The folder of X-Plane 12' }
        if ($d.ShowDialog() -ne 'OK') { return }
        if (-not (Test-XPlane $d.SelectedPath)) { & $say "There is no X-Plane 12 with its ASK 21 in $($d.SelectedPath)"; return }
        if (-not $where.Items.Contains($d.SelectedPath)) { [void]$where.Items.Add($d.SelectedPath) }
        $where.SelectedItem = $d.SelectedPath
    })
    $new.Add_Click({ & $try { & $say 'Copying the ASK 21...'; $c = New-Copy $where.SelectedItem; & $finish $c (Install-XPSoar $c (& $chosen)) } })
    $put.Add_Click({ & $try { $c = $copies[$list.SelectedIndex]; & $finish $c (Install-XPSoar $c (& $chosen)) } })
    $out.Add_Click({ & $try { $c = $copies[$list.SelectedIndex]; Uninstall-XPSoar $c; & $refill $c; & $say "Done: $c is as it was before XP-Soar.`nYour settings are kept in its folder $BEFORE_DIR, in case it comes back." } })
    foreach ($dir in @(Find-XPlanes | Select-Object -Unique)) { [void]$where.Items.Add($dir) }
    if ($where.Items.Count) { $where.SelectedIndex = 0 } else { & $refill $null; & $say 'X-Plane 12 was not found by itself: choose its folder with Other...' }
    if ($where.Items.Count) { & $say 'Make a new copy with XP-Soar in it, or choose one of yours. X-Plane may be open.' }
    $form.Add_Shown({ $form.Activate() })
    [void]$form.ShowDialog()
}

switch ($Do) {
    'list' { foreach ($c in @(Find-Copies "$XPlane\Aircraft")) { "$c`t$(Get-Installed $c)" } }
    'new' { New-Copy $XPlane }
    'install' { $fresh = Install-XPSoar $Copy $Instrument; $tasks = Add-Tasks $Copy; "installed`t$fresh`t$tasks" }
    'remove' { Uninstall-XPSoar $Copy; 'removed' }
    default {
        try { Show-Window }
        catch {  # there is no console to say it in
            Add-Type -AssemblyName System.Windows.Forms
            [void][Windows.Forms.MessageBox]::Show("The installer cannot go on, and nothing was changed: $($_.Exception.Message)", 'XP-Soar')
            exit 1
        }
    }
}
