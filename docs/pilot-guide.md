# Pilot's manual

For XP-Soar 7, the 7 inch instrument, in X-Plane 12's own Schleicher ASK 21. The [smaller instrument](#the-smaller-instrument) is at the end.

- [New to gliding?](#new-to-gliding)
- [Install it](#install-it)
- [The instrument](#the-instrument)
- [The see-through window](#the-see-through-window), a head-up display over the view
- [Your first task](#your-first-task)
- [The six pages](#the-six-pages)
- [Tasks](#tasks)
- [Climbing](#climbing)
- [The final glide](#the-final-glide)
- [What the band over the map says](#what-the-band-over-the-map-says)
- [Airfields and your own points](#airfields-and-your-own-points)
- [Settings](#settings)
- [Keys and buttons](#keys-and-buttons)
- [Update it, change it, take it out](#update-it-change-it-take-it-out)
- [If something is wrong](#if-something-is-wrong)
- [The smaller instrument](#the-smaller-instrument)

## New to gliding?

If you know what a vario and MacCready are, go on to [Install it](#install-it).

A glider has no engine. In still air it is always coming down, slowly: the ASK 21 goes roughly 30 km for every 1000 m of height. To stay up, the pilot looks for air
that rises faster than the glider sinks, such as a *thermal*, a column of warm air, and circles in it to climb. Then comes a straight glide to the next one. A whole
flight is that, over and over: climb, glide, climb, glide.

So a glider pilot keeps asking four questions, and the instrument helps with each:

- **Is this air going up or down?** The *variometer*, or vario, shows how fast you climb or sink. It is the glider pilot's most important instrument. *Netto* takes away
  the glider's own sink and leaves what the air is doing.
- **Where is the best part of the climb?** When you circle, the [thermal page](#climbing) draws your track in colours: red is the best lift, blue is sink. Move your circle
  towards the red.
- **How fast should I fly?** Faster through sinking air, slower through rising air. FLY NOW gives you the speed. It depends on *MacCready*, the MC knob: the climb you
  expect in the next thermal. The stronger it is, the faster it pays to fly.
- **Can I get there from here?** This is the [final glide](#the-final-glide). ARRIVAL is the height you would have left over the point ahead. Green, you make it. Red, you
  need another climb first. It does not see the hills on the way, so keep some height in hand.

Pilots also fly *tasks*: a course through several points, against the clock. The map shows the way, and the instrument tells you when each point counts.

**To try it,** get a tow in the ASK 21, release, and glide towards an airfield while you watch ARRIVAL on page 2. If you find rising air, circle in it and see the number
grow. XP-Soar shows the lift but does not make it: that comes from X-Plane's weather, or from another program.

## Install it

You need Windows and X-Plane 12.4.4 or later. Nothing else has to be installed. On macOS and Linux [the steps](mac-linux.md) are others: pilots report it working on Linux and on a Mac with Apple Silicon.

1. Download `XP-Soar-…-Windows.zip` from the [latest release](https://github.com/jlgabriel/xp-soar/releases/latest) and unpack the whole zip anywhere, for example on the desktop.
2. Double-click **Install XP-Soar**. Windows may ask whether you trust it, because nobody has signed it. The program is the text file `files\install.ps1`, which you
   can read before you say yes.
3. See that the X-Plane at the top is yours, and choose **Make a new copy with it**.

![The installer, with a copy just made](images/installer.png)

X-Plane's own ASK 21 stays as it is. The copy is called **Schleicher ASK 21 XP-Soar**: choose it for your flight as any other aircraft. If X-Plane was open and the
copy is not among the aircraft, start X-Plane again.

If you would rather not run an installer, it can be [done by hand](by-hand.md).

## The instrument

![The 7 inch on the ASK 21's tablet arm](images/instrument.jpg)

It is on the tablet arm, at the right of the panel. It needs electricity: the switches **GENERAL** and **AVIONICS**, on the left of the panel, up.

- **On top, the point you look at:** its name, how far it is, and how many degrees to turn, left or right, from your track over the ground.
- **In the middle, the map,** with the task, the airfields and your track.
- **In the map's corner, the wind:** where it comes from, in degrees, and its speed in knots. The arrow points the way it blows. On the thermal page it is below,
  over the scale, as the average climb of the last 30 s takes its place on top.
- **Below, six figures,** which change with the page.

Dashes mean that a figure is not known. They are never a zero.

| Knob | What it does |
|---|---|
| PAGE | Next page, or the one before |
| ZOOM | Map closer or wider |
| POINT | Looks at another point of the task; on the page of tasks, moves along the list |
| MC | MacCready, up or down |

With the mouse, click the right half of a knob to turn it clockwise and the left half to turn it back. In VR, turn it with your hand. X-Plane's own tablet does not hang
on the arm in this copy of the glider, so that it does not cover the instrument.

The screen can be touched too: click it with the mouse or, in VR, point the controller's laser at it and press the trigger. What happens depends on where you touch:

| Touch | What it does |
|---|---|
| The top | Back to the point you fly to |
| The map | X-Plane's ground, or a plain black background, and back |
| The figures, below the map | Next page |
| The buttons of pages 5 and 6 | What they say |

**Flying to and looking at are different things.** Pink is the point you fly to. When POINT looks at another one, the top turns brown and says `LOOK`, and the task goes
on as it was.

## The see-through window

The same screen can open in a window over the view, as a head-up display, with the view showing through its dark pane. In the cockpit you need not look down at the panel. **From outside the glider,** where there is no panel at all, you can look at it from any side and go on flying your task.

![The see-through window while looking at the glider from outside](images/window.jpg)

**To open it,** give a key or a button to the command `xpsoar7/window`: in X-Plane's settings, *Keyboard* or *Joystick*, search for `xpsoar7`. The same key closes it.

- **Drag it** where you want it, and **pull its corner** to change its size. It stays so for the next flights, in every glider, open or closed as you left it.
- **Click on it** as on the instrument: the map, the figures, the top and the buttons do the same.
- It opens at the lower left, beside XP-Gliding's HUD if you have it. Without power in the glider it is an empty dark pane, like the instrument.
- **In VR** it shows on the monitor only, not in the headset: there you read the instrument in the cockpit.

## Your first task

The installer leaves three short tasks: Gap in the French Alps, Bitterwasser in Namibia, and the one used here, a triangle of 29.5 km at Santiago, Chile.

![Choosing the task; behind the start line; over it](images/first-task.jpg)

1. **Begin a flight at Tobalaba (SCTB)** with the *Schleicher ASK 21 XP-Soar*, by aerotow, by winch or in the air.
2. **Load the task.** Turn PAGE back once, to page 6. Turn POINT until *Santiago short triangle* is marked, and touch **LOAD**. The instrument shows page 5, with the
   points. Go on with PAGE to page 1.
3. **Go behind the start.** The start is a line across the airfield, and you cross it flying north, to the first point. South of it the band over the map says
   `START READY`.
4. **Cross the line.** It says `S TAKEN` for 8 s, the clock starts, and the top changes to the first turn point, Cerro Manquehue. Turn until the top says 0.
5. **Look at page 2.** ARRIVAL is the height you would have over the point if you glided there now. In red you do not reach it: find a climb first.
6. **Fly into each circle.** The band says `1 TAKEN` and the instrument goes on to the next point by itself.
7. **Go back to Tobalaba.** Inside the last circle it says `FINISHED`. Your time and speed stay on page 1.

XP-Soar shows the lift and does not make it. It comes from X-Plane's own weather or from another program.

## The six pages

![Task, final glide, thermal and route](images/pages.jpg)

From left to right, pages 1, 2, 3 and 5. They were drawn outside X-Plane, with the plain background.

**1. Task**

| | |
|---|---|
| TASK TIME, TASK SPEED | Since the start |
| TASK LEFT | Distance to the finish, through the points left |
| HEIGHT OVER | Your height over the ground of the point you look at; its label is beside it |
| GND SPEED | Over the ground |
| TOWARDS | The part of it that takes you to the point |

**2. Final glide:** [below](#the-final-glide). **3. Thermal:** [below](#climbing).

**4. Air**

| | |
|---|---|
| VARIO | How fast you gain energy: a pull on the stick alone does not show as a climb |
| NETTO | How fast the air itself rises or sinks |
| FLY NOW | The speed to fly in this air, with FASTER or SLOWER and by how much. None while you circle |
| MACCREADY | The climb you expect in the next thermal, set with MC |
| AIRSPEED, ALTITUDE | As the glider's instruments give them |

`TE GC` beside VARIO means that gusts which only change the airspeed are taken out.

**5. Route:** the points of the task, with their legs, zones and height limits. **6. Tasks:** the files in your tasks folder.

## Tasks

Put your `.cup` or `.pln` files in X-Plane's folder `Output/xp-soar/tasks`. If you add one while flying, touch **REFRESH** on page 6.

- **CUP** files are SeeYou's. The task has to be in the file, not only its waypoints.
- **PLN** soaring tasks are the flight plans that the SSC Task Generator, WeSimGlide's Task Builder and B21 Task Planner write.
- Areas (AAT) are flown as cylinders.

In flight:

- To begin again, fly over the start again before the first turn point.
- On page 5, **BACK** and **SKIP** change the point by hand. They ask for a second touch, as LOAD does when you are flying a task.
- The task and MacCready are remembered for the next flight, and the task begins again in it.

A task that has lost one of its points, in a damaged file, is not loaded. The files that could not be read come after the tasks: go to one with POINT, and the reason
is on top. X-Plane's `Log.txt` has it whole when it is too long for the screen.

### With XP-Gliding

[XP-Gliding](https://github.com/jlgabriel/xp-gliding) is a plugin that adds thermals, and it has tasks too. If you fly with it, load the task once, in its window: XP-Soar follows it, and
the band over the map says its name and length for a few seconds. The page you have open stays. It needs a version of XP-Gliding with this link; those up to 2.13 do not have it.

- **On page 6 are XP-Gliding's tasks** while you fly one of them. UNLOAD here is the same as *Clear* there, and then your own files are back.
- **A task that XP-Gliding only remembers from another day is not taken.** Click it in the window to fly it.
- **If you are flying a task of XP-Soar's own,** the band says `TOUCH TOP TO FLY` and the new one's name. Touch the top of the screen twice to change, or do nothing for 30 s to
  go on with yours. To load another of your own, or UNLOAD yours, is also a no to the one offered.
- **MacCready and the units** stay as they are on the instrument. While you fly the task, a change of MacCready on either side reaches the other.

**`LINK LOST`** says that XP-Gliding has stopped. The top still takes you to the point you were flying to, the route stays on the map in grey, and what XP-Gliding worked out is
dashes. When it is back in the same flight, the task goes on. If you do not want to wait, go to page 6 and touch **LET GO** twice.

## Climbing

Page 3 comes by itself after 15 s of circling, and the page before it after 20 s straight. The map comes close and shows your circles, coloured by climb: red
is the best and blue is sink. Move the circle towards the red side.

| | |
|---|---|
| AVG 30 s | Average climb of the last 30 s; blue until there are 30 s |
| THIS CLIMB | Average since you began to circle here |
| LAST 4 | Average of your last four climbs, a good guide for MC |
| GAINED | Height won in this climb |
| ARRIVAL | As on page 2, so that you see when you have enough |

## The final glide

Set MC to the climb you expect in the next thermal. For a cautious glide, set it low.

| | |
|---|---|
| ARRIVAL | The height you would have over the point, gliding at PLANNED. Green: you arrive. Yellow: you arrive, but too low over a point before it. Red: you do not |
| TIME TO GO | To the point you look at |
| GLIDE NOW | Metres forward for each metre down, over the last 30 s |
| NEEDED | The glide to get there from here, without wind. Compare it with GLIDE NOW |
| FLY NOW | The speed for the air you are in |
| PLANNED | The airspeed that ARRIVAL supposes |

- **To see the whole task,** turn POINT to the finish: ARRIVAL then goes through every point left.
- Where a zone has a least height, ARRIVAL is counted over it, and says `over min`.
- It takes the wind at the glider as the same all the way, and the air as neither rising nor sinking. It does not see the hills between you and the point, and adds no
  safety margin.

## What the band over the map says

| | |
|---|---|
| `GO BEHIND THE START`, `START READY` | Before the start |
| `S TAKEN`, `1 TAKEN`, `FINISHED` | The point counts |
| `CLIMB 120 m MORE BEFORE 2` | From here you would arrive under the least height of point 2 |
| `GLIDE PASSES 146 m UNDER 1` | You would arrive further on, but the way goes below point 1's ground |
| `1 TOO LOW: min 1981 m`, `TOO HIGH: max …` | You are outside the point's height limits. In red, you are in the zone and it does not count yet |
| `1 TOO LOW, NOT TAKEN` | You flew through the zone outside its limits |

## Airfields and your own points

The map shows the 50 airfields nearest to you, wherever you fly. They come from X-Plane; heliports, seaplane bases and closed airfields are left out. Without a task, the
instrument flies to the one nearest to where the flight began, and POINT goes on to the next one further away. If there is none within 150 km, it takes the
first that comes nearer. The place you choose stays until you change it or begin a new flight.

To add your own, write them in `Output/xp-soar/map_points.txt`, in X-Plane's folder: latitude, longitude and name, one per line. Without a name it is only a mark.

    -33.35077 -70.58216 Manquehue
    44.29750 6.03520 My ridge

Use a plain text editor. All your gliders share the file, and no update touches it. Reload the aircraft to see a change.

## Settings

They are in the copy of the glider, in `plugins/xlua/scripts/XPSoar7/config.ini`, with a comment for each. The ones a pilot may want:

| Setting | What it does |
|---|---|
| `aviation_units` | 1 = knots, feet and nautical miles |
| `speed_in_knots` | 1 = the speeds in knots, with the rest metric |
| `window` | 1 = the [see-through window](#the-see-through-window) is open the first time; after that it is as you left it |
| `map_track_up` | 1 = track up instead of north up |
| `auto_thermal` | 0 = the thermal page does not come by itself |
| `own_tasks` | 2 = never XP-Gliding's tasks; 0 = always XP-Gliding's, with its units |

Reload the aircraft to see a change. An update keeps your settings.

## Keys and buttons

Everything the knobs and the screen do is also an X-Plane command. In X-Plane's keyboard or joystick settings, look for `xpsoar7`. The most useful:

| Command | What it does |
|---|---|
| `xpsoar7/page_next`, `page_prev` | The pages |
| `xpsoar7/map_closer`, `map_wider` | The map |
| `xpsoar7/point_next`, `point_prev`, `follow` | Look at another point; back to the one you fly to |
| `xpsoar7/mc_up`, `mc_down` | MacCready |
| `xpsoar7/thermal` | The thermal page, and back |
| `xpsoar7/window` | The see-through window over the view, on or off |

`xpsoar7/task_skip` and `task_back` change the point at once, without asking for a second touch.

## Update it, change it, take it out

Unpack the new zip, open its installer and choose your copy in the list.

- **Put it in the copy chosen** brings it up to date. Your settings stay. From 0.9, the instrument also begins to follow the tasks you choose
  [in XP-Gliding](#with-xp-gliding), if you fly with it, and gives it your MacCready then; `own_tasks = 2` keeps it to its own.
- The same, with the other size marked, changes one instrument for the other.
- **Take XP-Soar out of it** leaves the copy as X-Plane's ASK 21. You can also delete the copy's folder.

If you are sitting in that glider, choose *Developer, Reload the Current Aircraft and Art* afterwards.

## If something is wrong

| | |
|---|---|
| The screen is dark | GENERAL and AVIONICS up; X-Plane 12.4.4 or later |
| `No task` | None is loaded: choose one on page 6 |
| Your file is not on page 6 | It has to be in `Output/xp-soar/tasks` and end in `.cup` or `.pln`. Touch REFRESH |
| The start does not count | Cross the line from behind, after `START READY`, towards the first point |
| The top shows dashes in place of the degrees to turn | You are nearly standing still |
| The installer does not recognise the glider | It says why and changes nothing. It can happen after X-Plane updates the ASK 21: look for a newer XP-Soar |

For anything else, open an [issue](https://github.com/jlgabriel/xp-soar/issues) and attach `Log.txt`, from X-Plane's folder. Copy it before you start X-Plane again, as it
begins a new one. It has the version and what the instrument did. It also has your folders' names and your other plugins: read it before you post it.

## The smaller instrument

Four pages: speeds and height; vario, netto, speed to fly and MacCready; the thermal; and the map with the way to a known place. It has no tasks. It has the same four
knobs, and three sizes, `size` in its `config.ini`: 43, 54 or 65, the diagonal of the screen in tenths of an inch.
