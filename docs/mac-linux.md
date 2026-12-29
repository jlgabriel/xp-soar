# Installing on macOS and Linux

**Pilots report XP-Soar working on both: two on Linux, and one on a Mac with Apple Silicon.** The instrument is written for both, and the xLua 2
in the zip has their files. What is known and what is not is [at the end](#what-has-been-tried). If you try it, [tell us how it went](https://github.com/jlgabriel/xp-soar/issues), also when it works.

The window of *Install XP-Soar* is for Windows only. Here a small Python program does the same: it makes a copy of X-Plane's ASK 21 and puts the instrument in the copy.
X-Plane's own ASK 21 is only read. It takes four steps, in the Terminal.
If you would rather not run it, it can be [done by hand](by-hand.md).

## What you need

- X-Plane 12.4.4 or later, with its own Schleicher ASK 21.
- On a Mac, macOS 15 (Sequoia) or later: xLua 2 is built for it, and on an older one it may not load. The files are for Apple Silicon and Intel; nobody has told us of an Intel one yet.
- On Linux, one with glibc 2.34 or later, as Ubuntu 22.04 has: xLua 2 asks for it.
- Python 3.9 or later. Write `python3 --version` in the Terminal to see yours. Most Linux systems have it. If a Mac offers to install the *command line developer
  tools*, accept: they are Apple's, and Python comes with them.

## Install it

1. **Download** `XP-Soar-…-Windows.zip` from the [latest release](https://github.com/jlgabriel/xp-soar/releases/latest) and unpack it. The name says Windows, but it has
   what the three systems need. You get a folder called `XP-Soar`.

2. **Go to that folder in the Terminal.** Write `cd` and a space, drag the folder `XP-Soar` from its window into the Terminal, and press Enter. For example:

       cd ~/Downloads/XP-Soar

3. **Get the installer.** It is [one text file](../installer/install.py), which you can read first:

       curl -LO https://raw.githubusercontent.com/jlgabriel/xp-soar/main/installer/install.py

4. **Run it.** Write `python3 install.py` and a space, drag X-Plane's folder into the Terminal, and press Enter. If you write the folder yourself, put it in quotes:

       python3 install.py "/path/to/X-Plane 12"

It answers `Done`, and says where the copy and the folder for your tasks are.

In X-Plane, choose the **Schleicher ASK 21 XP-Soar**. If X-Plane was open and does not list it, start X-Plane again. From here on everything is as in the
[pilot's manual](pilot-guide.md#the-instrument), beginning with [your first task](pilot-guide.md#your-first-task).

## Afterwards

| To | Do this |
|---|---|
| Update it | Unpack the new zip and give the same steps. Your settings and tasks stay |
| Have the smaller instrument, without tasks | Add `--small` at the end of step 4. Without it, the 7 inch comes back |
| Take it out | Delete the folder `Aircraft/Extra Aircraft/Schleicher ASK 21 XP-Soar`. Your tasks, in `Output/xp-soar`, are apart |

## If something is wrong

| You see | Do this |
|---|---|
| `XP-Soar was not installed:` and why | Nothing was left half done. Do what it says and run it again |
| `X-Plane 12's ASK 21 is not in …` | The folder of step 4 is not X-Plane's. It is the one that has `Aircraft` and `Resources` in it |
| `XP-Soar's own files are not complete` | `install.py` has to be in the folder `XP-Soar`, beside the folder `files` |
| `Permission denied`, or `Operation not permitted` | Your user cannot write in X-Plane's folder. On a Mac, see also *System Settings, Privacy & Security, Files and Folders*, for the Terminal. Do not use `sudo` |
| The ASK 21 loads, but the instrument is dark or missing | Switches **GENERAL** and **AVIONICS** up. If it stays so, look for `xlua` and `XP-Soar` in `Log.txt`, in X-Plane's folder |

For anything else, open an [issue](https://github.com/jlgabriel/xp-soar/issues) with your system, its version and `Log.txt`.

## What has been tried

| | |
|---|---|
| What the installer writes | The same, byte by byte, as the one for Windows, on X-Plane's ASK 21 |
| The installer on macOS and Linux | On GitHub's computers with each [change](https://github.com/jlgabriel/xp-soar/actions), on a made-up X-Plane folder |
| The tasks, the final glide and the reading of the folder of tasks | The same way, on both |
| In X-Plane on Linux | By two pilots, in December 2026. One: the installer worked, and the screen shows the map, the nearest airfield and the speed to fly. The other, on Debian 13: it works, also in an ASG29, and the screen shows the thermal page with the example task of Bitterwasser. No word yet of the knobs or VR |
| In X-Plane on macOS | By one pilot, in December 2026, on a Mac with Apple Silicon: it installed without trouble, and the pilot was flying with it. No word yet of the knobs, a task or VR, nor of a Mac with Intel |
