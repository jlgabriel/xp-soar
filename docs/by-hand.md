# Installing by hand

For those who would rather not run an installer. It puts the 7 inch in your own copy of X-Plane 12's ASK 21, on Windows, macOS or Linux, and gives the same result as the
installer. The folders alone are not enough: a few lines change in four text files.

The easy way is still the installer, for [Windows](pilot-guide.md#install-it) or for [macOS and Linux](mac-linux.md). Both are text files you can read first, neither changes
X-Plane's own ASK 21, and they keep the files they replace in the copy's folder `xp-soar-before`.

These steps are for XP-Soar 0.10 and the ASK 21 of X-Plane 12.4.4. Use a plain text editor, such as Notepad++. A word processor may damage the files.

## 1. The copy

1. Copy the folder `Aircraft/Laminar Research/Schleicher ASK 21` to `Aircraft/Extra Aircraft`, and call the copy `Schleicher ASK 21 XP-Soar`. All that follows is done in the copy.
2. Download `XP-Soar-…-Windows.zip` from the [latest release](https://github.com/jlgabriel/xp-soar/releases/latest) and unpack it. It has what the three systems need, in its folder `files`.

## 2. The folders

The copy's folder `plugins/xlua` has to end like this:

    plugins/xlua/
        init.lua               from files/xlua2, in place of the old one
        include/               from files/xlua2
        win_x64/xlua.xpl       from files/xlua2, where it is called xlua2.xpl
        mac_x64/xlua.xpl       the same
        lin_x64/xlua.xpl       the same
        scripts/
            ask21_basics/      the glider's own: leave it
            ask21_sound/       the glider's own: leave it
            ask21_variometer/  the glider's own: leave it
            XPSoar7/           the whole folder files/XPSoar7

Each `xlua2.xpl` takes the name `xlua.xpl` and the place of the old one. Do not leave both.

For the three example tasks, copy the files of `files/tasks` to `Output/xp-soar/tasks`, in X-Plane's folder. Make the folder if it is not there.

## 3. The aircraft: `ASK21.acf`

Find the line `P _obja/count 24` and put these in its place:

```text
P _obja/24/_obj_flags 16385
P _obja/24/_v10_att_body -1
P _obja/24/_v10_att_file_stl ../plugins/xlua/scripts/XPSoar7/3D/XPSoar7.obj
P _obja/24/_v10_att_gear -1
P _obja/24/_v10_att_phi_ref 0.000000000
P _obja/24/_v10_att_psi_ref 0.000000000
P _obja/24/_v10_att_the_ref 0.000000000
P _obja/24/_v10_att_wing -1
P _obja/24/_v10_att_x_acf_prt_ref 0.000000000
P _obja/24/_v10_att_y_acf_prt_ref 0.000000000
P _obja/24/_v10_att_z_acf_prt_ref 0.000000000
P _obja/24/_v10_is_internal 0
P _obja/24/_v10_steers_with_gear 0
P _obja/count 25
```

If your count is another number, write yours in place of 24 in the first 13 lines, and yours plus one in the last.

To tell the copy from the original in X-Plane's list, find `P acf/_name Schleicher ASK 21` and write:

```text
P acf/_name Schleicher ASK 21 XP-Soar
```

## 4. Its place on the tablet arm: `XPSoar7.obj`

It is in `plugins/xlua/scripts/XPSoar7/3D`. Three lines near the end change.

In place of `# MOUNT_BEGIN`:

```text
ANIM_begin
ANIM_trans 0.004353 0.135487 0.520378 0.004353 0.135487 0.520378
ANIM_rotate_begin -1.000000 -0.000271 0.000000 sim/flightmodel2/misc/custom_slider_ratio[0]
ANIM_rotate_key 0 0
ANIM_rotate_key 0.3 0
ANIM_rotate_key 1 45
ANIM_rotate_end
ANIM_trans -0.004353 -0.135487 -0.520378 -0.004353 -0.135487 -0.520378
ANIM_trans 0.188052 0.095418 0.941534 0.188052 0.095418 0.941534
ANIM_rotate 0 -1 0 24 24 0 1 none
ANIM_rotate -1 0 0 10 10 0 1 none
ANIM_trans 0 0 0.0018 0 0 0.0018
```

In place of `# GROWN 0.044750`:

```text
ANIM_trans 0 0.044750 0 0 0.044750 0
```

In place of `# MOUNT_END`:

```text
ANIM_end
```

## 5. The ASK 21's figures: `config.ini`

It is in `plugins/xlua/scripts/XPSoar7`. These five settings are there already, with other values. Give them these:

```ini
own_vario = 1
gust_compensation = 1
polar = 77 0.86, 80 0.86, 90 0.86, 100 0.90, 120 1.11, 140 1.50, 150 1.82, 160 2.23, 170 2.80
polar_mass_kg = 541
polar_turn_ms = 0.85
```

## 6. X-Plane's tablet in VR: `ASK21_cockpit.obj`

Delete the line that begins with `MAGNET magnet xpad`. With it, in VR X-Plane hangs its own tablet in the same place. On a monitor it makes no difference.

## See that it works

In X-Plane, choose the **Schleicher ASK 21 XP-Soar**, and put the switches **GENERAL** and **AVIONICS** up. From here on everything is as in the
[pilot's manual](pilot-guide.md#the-instrument).

| You see | Look at |
|---|---|
| No instrument on the arm | Step 3: the path of the object, and the count |
| The instrument away from the arm, or not moving with the canopy | Step 4 |
| The instrument, but its screen stays dark with the switches up | Step 2: the names of the `.xpl` files. Then look for `XP-Soar` in `Log.txt`, in X-Plane's folder |
| No netto, speed to fly or arrival | Step 5 |

## Afterwards

The installers know a copy made by hand: either can bring it up to date, and your settings stay. By hand, repeat steps 2 and 4 with the new zip, and keep your `config.ini` apart
while you do. To take XP-Soar out, delete the copy.

**What has been tried:** these steps, followed one by one outside X-Plane, give the same files as the installer, all but xLua 2's changelog and licence, which X-Plane does not read. Nobody has told us yet of a copy made this way.
If something fails, open an [issue](https://github.com/jlgabriel/xp-soar/issues) with `Log.txt`.
