# Pilot's guide

For XP-Soar 7, the 7 inch instrument. The [smaller one](#the-smaller-instrument) is at the end.

## The screen

- **On top, the point you look at:** its name, how far it is, and how many degrees to turn left or right from your track over the ground.
- **In the middle, the map,** with the task and your track. One line over it says what matters most: `START READY`, `1 TAKEN`, `CLIMB 120 m MORE BEFORE 2`.
  That a point was taken is said for 8 s.
- **Beside the map, the wind:** where it comes from, in degrees, and its speed in knots. The arrow points the way it blows. On the thermal page it is below, over
  the scale, as the average climb of the last 30 s takes its place on top.
- **Below, six figures,** which change with the page.

Dashes mean that a figure is not known. They are never a zero.

## The knobs

| Knob | What it does |
|---|---|
| PAGE | Next page, or the one before |
| ZOOM | Map closer or wider |
| POINT | Looks at another point of the task; on the page of tasks, moves along the list |
| MC | MacCready, up or down |

With the mouse, click the right half of a knob to turn it clockwise and the left half to turn it back. Every action is also an X-Plane command, `xpsoar7/...`, for
a key or a joystick button.

**Flying to and looking at are different things.** Pink is the point you fly to. When POINT looks at another one, the top says `LOOK`, and the task goes on as
it was. Touch the top to come back.

## The pages

| Page | What it shows |
|---|---|
| 1 Task | Task time and speed, distance left, height over the point, ground speed, speed towards it |
| 2 Final glide | Arrival height, time to go, glide of the last 30 s, glide needed, speed to fly now, speed the arrival supposes |
| 3 Thermal | This climb, the last four, height gained, vario, arrival. It comes by itself after 15 s of circling and goes after 20 s straight |
| 4 Air | Vario, netto, speed to fly, MacCready, airspeed, altitude |
| 5 Route | The points of the task, with their legs, zones and height limits |
| 6 Tasks | The files in your tasks folder |

On pages 1 to 4, touch the figures for the next page and the map to change between X-Plane's ground and a plain background.

## Fly a task

1. Put your `.cup` or `.pln` files in X-Plane's folder `Output/xp-soar/tasks`. The installer leaves three to begin with: Gap in the French
   Alps, Bitterwasser in Namibia and Santiago in Chile.
2. Go to page 6, Tasks. Choose one with POINT and touch **LOAD**. If you add a file while flying, touch **REFRESH**.
3. Fly behind the start line until it says `START READY`, then over the line. The clock starts there.
4. Fly into each zone. The instrument goes on to the next point by itself.
5. At the finish, time and speed stay on the screen.

- To begin again, fly over the start again before the first turn point.
- On page 5, **BACK** and **SKIP** change the point by hand. They ask for a second touch, as LOAD does when you are flying a task.
- The task and MacCready are remembered for the next flight, and the task begins again in it.

PLN soaring tasks are the flight plans that the SSC Task Generator, WeSimGlide's Task Builder and B21 Task Planner write. Areas (AAT) are flown as cylinders.

A task that has lost one of its points, in a damaged file, is not loaded: page 6 lists the file with the reason. The files that could not be
read come after the tasks: go to one with POINT, and the reason is on top. X-Plane's `Log.txt` has it whole when
it is too long for the screen.

## The final glide

**ARRIVAL** is the height you would have over the point, or over the least height its zone allows, gliding at the speed MacCready asks for. It takes the wind at the
glider as the same all the way, and the air as neither rising nor sinking. If you look further than the next point, it follows the task through each one.

- **PLANNED** is the airspeed that arrival supposes; **FLY NOW** is the one for the air you are in.
- **NEEDED** is the glide to get there from here, without wind. Compare it with **GLIDE NOW**.
- `GLIDE PASSES 146 m UNDER 1` means you would arrive further on, but too low over point 1.

## Settings

They are in the copy of the glider, in `plugins/xlua/scripts/XPSoar7/config.ini`, with a comment for each. The ones a pilot may want:

| Setting | What it does |
|---|---|
| `aviation_units` | 1 = knots, feet and nautical miles |
| `speed_in_knots` | 1 = the speeds in knots, with the rest metric |
| `window` | 1 = the screen also in a see-through window over the view |
| `map_track_up` | 1 = track up instead of north up |

Reload the aircraft to see a change. An update keeps your settings.

## Airfields and your own points

The map shows the 50 airfields nearest to you, wherever you fly. They come from X-Plane; heliports, seaplane bases and closed airfields are left out. Without a task, the
instrument flies to the one nearest to where the flight began, and POINT goes on to the next one further away. If there is none within 150 km, it takes the
first that comes nearer. The place you choose stays until you change it or begin a new flight.

To add your own, write them in `Output/xp-soar/map_points.txt`, in X-Plane's folder: latitude, longitude and name, one per line. Without a name it is only a mark.

    -33.35077 -70.58216 Manquehue
    44.29750 6.03520 My ridge

Use a plain text editor. All your gliders share the file, and no update touches it. Reload the aircraft to see a change.

## The smaller instrument

Four pages: speeds and height; vario, netto, speed to fly and MacCready; the thermal; and the map with the way to a known place. It has the same four knobs, and
three sizes, `size` in its `config.ini`: 43, 54 or 65, the diagonal of the screen in tenths of an inch.
