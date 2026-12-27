# XP-Soar

A soaring computer for X-Plane 12, drawn in the 3D cockpit: moving map, vario, thermal track, tasks and final glide.
It works on its own, whatever makes the lift: X-Plane or another program.

![The 7 inch on the tablet arm of X-Plane's ASK 21](docs/images/ask21.jpg)

## What it does

- **Tasks** from SeeYou CUP files and PLN soaring tasks, with start, turn points, finish, height limits and times.
- **Final glide** from the glider's own polar, the wind and MacCready: arrival height, time to go and glide needed, to the next point or
  to any point further on.
- **Thermal page**, by itself when you circle: the track coloured by climb, this climb and the last four.
- **Vario, netto and speed to fly**, worked out in the instrument.
- **Four knobs and a touch screen**, for the mouse or the hand in VR.

![Tasks; the route; looking at the finish; a thermal; finished; the finish seen from another glider](docs/images/pages.jpg)

There are two instruments: the **7 inch**, which does all of this, and a smaller one (4.3, 5.4 or 6.5 inches) with the vario, the thermal, the map and the
way to a known point, without tasks.

## Install

For X-Plane's own Schleicher ASK 21, on Windows, X-Plane 12.4.4 or later. Nothing else has to be installed.

1. Unpack the XP-Soar zip anywhere.
2. Double-click *Install XP-Soar* and choose *Make a new copy with it*.
3. Load *Schleicher ASK 21 XP-Soar* in X-Plane.

X-Plane's own ASK 21 is never changed. The [pilot's guide](docs/pilot-guide.md) explains the pages, the knobs and where the tasks go.

## State

| | |
|---|---|
| X-Plane 12.4.4 on Windows, on the monitor | A whole task flown by script in the ASK 21, with no other plugin for it, in calm air |
| Wind, height limits, damaged task files | Checked outside X-Plane only |
| The instrument with its own tasks, flown by hand or in VR | Not yet |
| macOS and Linux | Not tried; the installer is for Windows |

## For developers

| Folder | What it holds |
|---|---|
| [`XPSoar7`](XPSoar7) | The 7 inch, in Lua for [xLua 2](https://github.com/X-Plane/XLua/releases) |
| [`XPSoar`](XPSoar) | The smaller one |
| [`model`](model) | The Python that writes the 3D objects |
| [`installer`](installer) | The Windows installer, how it is packed and its tests |

Each aircraft has its own `config.ini`: the polar, the electrical bus, the units, the page it starts with. With `own_vario = 0` the vario, netto, speed to fly and
MacCready are read from the datarefs of B21's instruments, in gliders which have them. With `own_tasks = 0` the 7 inch shows the task of
[XP-Gliding](https://github.com/jlgabriel/xp-gliding) in place of its own.

The tests that fly the task engine step by step against XP-Gliding's are not in this repository.

## Licence

[MIT](LICENSE). xLua 2, which the zip includes, is Laminar Research's, also MIT ([licence](installer/LICENSE-xLua.txt)). The summits in `map_points.txt` are
© OpenStreetMap contributors (ODbL). No file of Laminar's gliders is given out here.
