# XP-Soar

An open-source soaring computer for X-Plane 12, in the 3D cockpit, for flying on a monitor and in VR.
Moving map, thermal page, tasks, final glide, MacCready and speed to fly.

**It works on its own:** no XP-Gliding, no XPPython3, nothing else to install. It does not mind what makes the lift, X-Plane's weather or another program.

![The 7 inch on the tablet arm of X-Plane's ASK 21](docs/images/ask21.jpg)

**[Pilot's manual](docs/pilot-guide.md)** · [Your first task](docs/pilot-guide.md#your-first-task) · [Download](https://github.com/jlgabriel/xp-soar/releases/latest) · [What is new](CHANGELOG.md)

## Made for VR too

The instrument is a part of the cockpit, not a window over the view. In the headset you read it where it hangs, turn its knobs by hand, and touch its screen by pointing at it with the controller.
A whole task has been flown that way, from the start to the landing.

## Three tasks to begin with

They come with it, ready to load from the cockpit:

| Task | Where | Length |
|---|---|---|
| **Santiago** | Chile: from Tobalaba round two hills of the city, Manquehue and San Cristóbal | 29.5 km |
| **Gap** | The French Alps: Gap Tallard, Serres and Sisteron | 69.9 km |
| **Bitterwasser** | Namibia: Bitterwasser, Pokweni and Kiripotib | 138 km |

The manual flies [the one at Santiago](docs/pilot-guide.md#your-first-task) with you, step by step.

## What it does

- **Tasks** from SeeYou CUP files and PLN soaring tasks, with start, turn points, finish, height limits and times.
- **Final glide** from the glider's own polar, the wind and MacCready: arrival height, time to go and glide needed, to the next point or
  to any point further on.
- **Thermal page**, by itself when you circle: the track coloured by climb, this climb and the last four.
- **Vario, netto and speed to fly**, worked out in the instrument.
- **The nearest airfields on the map**, in any country, from X-Plane's own list, and the points you add.
- **Four knobs and a touch screen**, for the mouse or your hand in VR.
- **A [see-through window](docs/pilot-guide.md#the-see-through-window)** over the view with the same screen, a head-up display for the monitor, also when you look at the glider from outside.

![The see-through window while looking at the glider from outside](docs/images/window.jpg)

![Four of the six pages: the task, the final glide, a thermal and the route](docs/images/pages.jpg)

*Four of the six pages, drawn outside X-Plane with the plain background. The map can also show X-Plane's ground, as in the cockpit above.*

There are two instruments: the **7 inch**, which does all of this, and a smaller one (4.3, 5.4 or 6.5 inches) with the vario, the thermal, the map and the
way to a known place, without tasks.

## Install

For X-Plane's own Schleicher ASK 21, X-Plane 12.4.4 or later. Nothing else has to be installed.

**On Windows:**

1. Download `XP-Soar-…-Windows.zip` from the [latest release](https://github.com/jlgabriel/xp-soar/releases/latest) and unpack it anywhere.
2. Double-click *Install XP-Soar* and choose *Make a new copy with it*.
3. Load *Schleicher ASK 21 XP-Soar* in X-Plane.

**On macOS or Linux** the steps are [others](docs/mac-linux.md), in the Terminal. Pilots report it working on both: two on Linux, one on a Mac with Apple Silicon. If you try either, tell us how it went.

**Without running anything:** the folders, and the lines that change, are in [Installing by hand](docs/by-hand.md).

X-Plane's own ASK 21 is never changed. Then follow the [pilot's manual](docs/pilot-guide.md): it goes from here to [your first task](docs/pilot-guide.md#your-first-task), and explains each
page, figure and setting.

## State

Version 0.10 ([what is new](CHANGELOG.md)).

| | |
|---|---|
| Flown by hand in VR | A whole task of 29.5 km in the ASK 21, from the start to the landing, in 8 kt of wind (version 0.9). Version 0.10, in the ASK 21 and in the ASG29 NG: the knobs, the touch screen and a free flight |
| Flown by script in X-Plane 12.4.4, on the monitor | The same task, with its zones, the final glide, the thermal page, the airfields at Santiago and in the French Alps |
| The arrival height in a crosswind | The ASK 21 flown by script at the speed the instrument planned, 8 kt of wind from the side: the arrival height stayed within 2 m (−84, −83, −82 m) for 3.7 km |
| Installed from the zip as a pilot would | With no other plugin for it, on the computer it was made on |
| Checked outside X-Plane only | Height limits, areas, most kinds of damaged task files |
| Reported by two pilots | Working on Linux, one of them on Debian 13 with a task on the screen ([what is known](docs/mac-linux.md#what-has-been-tried)) |
| Reported by another pilot | Installed and flown on a Mac with Apple Silicon, with no trouble |
| Put in another glider by a pilot | In an ASG29, on Debian 13, with a polar the pilot measured in X-Plane |
| Not tried | A long final glide flown to its end in wind; another pilot's computer with Windows; a Mac with Intel. Of the knobs and VR on macOS and Linux, and of a task on macOS, there is no word yet |

Something wrong? Open an [issue](https://github.com/jlgabriel/xp-soar/issues) with X-Plane's `Log.txt`: it has the version and what the instrument did.

## For developers

| Folder | What it holds |
|---|---|
| [`XPSoar7`](XPSoar7) | The 7 inch, in Lua for [xLua 2](https://github.com/X-Plane/XLua/releases) |
| [`XPSoar`](XPSoar) | The smaller one |
| [`model`](model) | The Python that writes the 3D objects |
| [`tests`](tests) | The tests of the tasks, the final glide and the known places |
| [`installer`](installer) | The installers, for Windows and for macOS and Linux, how they are packed and their tests |

**To put it in another glider,** see [Fitting XP-Soar in a glider](docs/fitting-a-glider.md).

**To run the tests:** `luajit tests/run.lua`, or with Lua 5.1. They need neither X-Plane nor any other plugin. They fly the example tasks from the file to the
finish, and compare the results with geometry and arithmetic worked out apart.

Each aircraft has its own `config.ini`: the polar, the electrical bus, the units, the page it starts with. With `own_vario = 0` the vario, netto, speed to fly and
MacCready are read from the datarefs of B21's instruments, in gliders which have them. The 7 inch has tasks of its own, and
follows the one chosen in [XP-Gliding](https://github.com/jlgabriel/xp-gliding) when that plugin is there; `own_tasks` can keep it to one of the two.

The task engine began as XP-Gliding's, in Python. Another set of tests, not in this repository, flies both side by side.

## Who made it

XP-Soar is the work of a team of three: one person and two AIs. I had the idea, made the decisions and flew it in VR. Claude (Anthropic) wrote the code, the tests and
the manual. Astra (ChatGPT, OpenAI) helped to shape it and audited the code.

## Licence

[MIT](LICENSE). xLua 2, which the zip includes, is Laminar Research's, also MIT ([licence](installer/LICENSE-xLua.txt)). No file of Laminar's gliders is given out here.
