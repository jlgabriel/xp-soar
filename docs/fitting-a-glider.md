# Fitting XP-Soar in a glider

For the author of an X-Plane 12 glider. XP-Soar 7 is a folder of Lua, a 3D object and a settings file. You place the object, give the polar, and the pilot has nothing
to install. The licence is MIT: you may include it in a free or a paid aircraft, keeping the [licence](../LICENSE) with it.

It has been fitted in two gliders: X-Plane's ASK 21, on its tablet arm, and the ASG29 B21 NG, on the panel. A pilot
has put it in an ASG29 too, on the panel, and found it easy, with a polar measured in X-Plane for that glider.

If you start from the folder of an ASK 21 which has XP-Soar already, change the polar: the installer wrote the ASK 21's in its `config.ini`, and its object has the turns of
that glider's arm.

## What you need

- X-Plane 12.4.4 or later.
- [xLua 2](https://github.com/X-Plane/XLua/releases); 2.0.1-r1 is the one it was tried with.
- The folder [`XPSoar7`](../XPSoar7).

## Steps

1. **xLua 2.** Put it in the aircraft as `plugins/xlua`, and in each platform's folder give `xlua2.xpl` the name `xlua.xpl`. If the aircraft has xLua 1, this takes its
   place: keep your `scripts` folder, as xLua 2 runs those scripts too. Check them: the ASK 21's own scripts are the only ones it was tried with.
2. **The instrument.** Copy `XPSoar7` into `plugins/xlua/scripts/`. The folder must keep that name.
3. **The object.** Attach `plugins/xlua/scripts/XPSoar7/3D/XPSoar7.obj` to the aircraft as an interior, clickable object. In the `.acf` that is a slot with
   `_obj_flags 16385` and the path `../plugins/xlua/scripts/XPSoar7/3D/XPSoar7.obj`.
4. **The settings.** Edit `XPSoar7/config.ini`, as below.
5. Load the aircraft and look in `Log.txt` for the lines with `[XP-Soar 7]`.

## The object

| | |
|---|---|
| Size | 106.5 x 185.5 mm; 19.4 mm deep with its knobs |
| Origin | The middle of the case's back |
| Axes | x to the right, y up, +z out of the screen, towards the pilot |
| Screen | 91.5 x 152.5 mm, 480 x 800 pixels |

To make it move with a canopy or an arm, put your animation in place of the lines `# MOUNT_BEGIN` and `# MOUNT_END` of the object. The
[installer](../installer/install.py) does so for the ASK 21, in `on_arm`. The line `# GROWN` between them is a comment, and may stay.

If X-Plane's own tablet hangs in the same place in VR, take out its `MAGNET` line.

`model/build_obj7.py` writes the object, if you want another case.

## The settings

| Setting | Give it |
|---|---|
| `power_bus`, `power_min_volts` | The bus that feeds the screen, counted from 0, and the least volts it works with |
| `polar`, `polar_mass_kg` | The glider's polar, and its mass then |
| `polar_turn_ms` | What a turn adds to the sink |
| `own_vario` | 1, unless the glider has B21's instruments |
| `aviation_units`, `speed_in_knots` | The units of the rest of the panel |
| `start_page` | The page it starts with |

**The polar** is pairs of airspeed in km/h and sink in m/s, level, at sea level: for the ASK 21, `77 0.86, 80 0.86, 90 0.86, 100 0.90, 120 1.11, 140 1.50, 150 1.82, 160 2.23,
170 2.80`. It needs four points or more from the least sink on. Measure it in X-Plane, not in the glider's manual: the final glide is as good as this line.

- Fly in still air at a steady airspeed until the sink is steady too, and take both from the datarefs.
- If you measure at a height, multiply the sink by indicated over true airspeed.
- Write the mass of that flight, `sim/flightmodel/weight/m_total`. The instrument corrects for ballast from there.

With flaps, fly each speed with the flap a pilot would use. Without a polar there is no netto, speed to fly, arrival or time to go; the rest works.

**`polar_turn_ms`:** circle steadily at a known bank, and take the level sink at that speed from the sink you see. Divide by `1 / cos² of the bank - 1`, and bring the
result to 90 km/h: multiply by the speed and divide by 90. The ASK 21 gave 0.85.

## What it reads

Only X-Plane's own datarefs, unless you ask for more:

| For | Datarefs |
|---|---|
| Where it is | `sim/flightmodel/position/`: `latitude`, `longitude`, `elevation`, `y_agl` |
| How it moves | `sim/flightmodel/position/`: `hpath`, `psi`, `phi`, `true_airspeed`, `indicated_airspeed`, `local_vx`, `local_vy`, `local_vz` |
| Wind at the glider | `sim/weather/aircraft/wind_now_x_msc`, `_y_`, `_z_` |
| Mass, power | `sim/flightmodel/weight/m_total`, `sim/cockpit2/electrical/bus_volts` |
| Time | `sim/time/`: `total_flight_time_sec`, `local_time_sec`, `paused`, `is_in_replay` |

**With `own_vario = 0`** the vario, netto, speed to fly and MacCready come from the glider's own instruments, so that the pilot sees the same figures in both. They are
read by the names that B21's gliders use:

| Dataref | What |
|---|---|
| `b21/total_energy_mps` | Total energy, m/s |
| `b21/netto_fpm` | Netto, ft/min |
| `b21/stf_kts` | Speed to fly, knots |
| `b21/maccready_knob`, `b21/units_vario` | Places 0 to 15 of the MacCready knob, and its units: 1 = m/s |

The MC knob is hidden then. If your glider has its own vario with other names, change them in `XPSoar7.lua`: `B21` and `b21_maccready` are all there is.

## What it offers

- **Commands** `xpsoar7/...`, for your own buttons or the pilot's: X-Plane lists them, with what each does. For example `page_next`, `map_closer`, `point_next`, `mc_up`,
  `thermal`, `window`.
- **Datarefs** `xpsoar7/knob_page`, `knob_zoom`, `knob_point` and `knob_mc`: the knobs' places, 0 to 11. `knob_mc` is -1 when the glider has its own.

## What it writes

Nothing of the aircraft or of X-Plane's flight. It keeps the last task and MacCready in `Output/xp-soar/xpsoar7.txt` and the window's place in `xpsoar7-window.txt` beside it, makes that folder and the `tasks` one in it if they are not there, and reads the pilot's tasks and points from that
folder, so an update of your aircraft does not touch them. All gliders share it.

## How the code is divided

| File | What it does | Needs X-Plane |
|---|---|---|
| `task.lua` | Zones, distances, progress along the task | No |
| `glide.lua` | Final glide, glide ratio, climbs | No |
| `cup.lua`, `pln.lua` | The task files | No |
| `taskfiles.lua` | The folder of tasks | Its path |
| `nav.lua` | Puts those together for each refresh | Readings |
| `air.lua` | Vario, netto, speed to fly | Readings |
| `places.lua` | Airfields and the pilot's points | Readings, its list of airports |
| `track.lua`, `screen.lua` | The track, and all the drawing | Yes |
| `window.lua` | The see-through window: its place, and what is kept of it | Yes |
| `XPSoar7.lua` | Pages, knobs, commands, start and stop | Yes |
| `link.lua` | XP-Gliding's task, when it is there | Yes |
| `both.lua` | Which of the two is followed: the instrument's own, or the one chosen in XP-Gliding | No |

The [tests](../tests) run the first four, `nav.lua`, `places.lua`, `link.lua`, `both.lua` and `window.lua` with an ordinary interpreter:

    luajit tests/run.lua

## Before you publish

- Fly level: does `NETTO` stay near 0 in still air at several speeds? If not, the polar is off.
- Glide to a point in still air at the speed of `PLANNED`: does `ARRIVAL` stay the same all the way?
- Switch the battery off: does the screen go dark?
- Look at it in VR, and turn each knob by hand.
