# Changelog

What changes for a pilot in each version.

## After 0.9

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
