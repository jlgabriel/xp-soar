# Changelog

What changes for a pilot in each version.

## 0.10

- **A task chosen in XP-Gliding comes to the 7 inch by itself.** With a version of XP-Gliding that has this link, choose a task in its window, or begin one of its adventures: the instrument
  follows it on the page you have open, and says its name and length for a few seconds. Clear it there, or UNLOAD here, and the instrument's own tasks are back on page 6. There is nothing to
  set, and without XP-Gliding all is as before. If you are flying a task of the instrument's own, it asks first.
  **If you update from 0.9,** this comes with it, whatever you had: to keep the two apart, as before, put `own_tasks = 2` in `config.ini`.
- **LINK LOST.** If XP-Gliding stops while you fly its task, the instrument says so in red and keeps the route and the way to your point, in place of going over to
  the nearest airfield. The figures that need XP-Gliding are dashes. When it comes back in the same flight, the task goes on.
- **MacCready does not jump** when a task comes from XP-Gliding: the one on the instrument stays, and XP-Gliding takes it. The units stay as they are too.
- **The see-through window stays where you put it.** The screen over the view (the command `xpsoar7/window`), also a head-up display in the views from outside, now keeps its place, its size
  and whether it was open. It opens smaller, on a dark pane, beside XP-Gliding's HUD.
- **It makes its folder,** `Output/xp-soar/tasks`, if it is not there, so an aircraft that comes with the instrument in it needs no installer.
- **Steps to install it on [macOS and Linux](docs/mac-linux.md),** with an installer in Python. Pilots report it working on Linux and on a Mac with Apple Silicon.
- **[Installing by hand](docs/by-hand.md):** the folders and the lines that change, for those who would rather not run an installer.

## 0.9

The first public version, for X-Plane 12.4.4 or later on Windows, in X-Plane's own Schleicher ASK 21.

- **The 7 inch instrument,** on the tablet arm: moving map over X-Plane's ground, task, final glide, thermal, and vario with netto and speed to fly. Four knobs and a touch screen, for the mouse or the hand in VR.
- **Tasks** from SeeYou CUP files and PLN soaring tasks, with start, turn points, finish, height limits and times.
- **Final glide** with the ASK 21's polar, the wind and MacCready, to the next point or through the task to any later one.
- **The thermal page** comes by itself when you circle, with the track coloured by climb and the wind.
- **The nearest airfields** on the map, in any country, and the points you add.
- **A smaller instrument** (5.4 inches as installed) with the vario, the thermal, the map and the way to a known place, without tasks.
- **An installer** that makes a copy of the ASK 21 and puts the instrument in it. X-Plane's own glider is not changed, and nothing else has to be installed.

What is not tried yet:

- A long final glide flown to its end in wind. For 3.7 km of one, in 8 kt from the side, the arrival height stayed within 2 m.
- macOS and Linux. The installer is for Windows only.
- Another pilot's computer. If something fails, `Log.txt`, in X-Plane's folder, has the version and what the instrument did: attach it to an [issue](https://github.com/jlgabriel/xp-soar/issues).
