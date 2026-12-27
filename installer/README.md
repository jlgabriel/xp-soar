# The installers

`install.ps1` is the one for Windows, with a window. `install.py` does the same work on macOS and Linux, from the Terminal: see [its steps](../docs/mac-linux.md).

## The window for Windows

Puts XP-Soar in the pilot's own copy of X-Plane 12's ASK 21. No file of Laminar's glider is given out: the few lines that change are changed in the copy.

![The window, with a copy just made](../docs/images/installer.png)

It finds X-Plane by the list that X-Plane's own installer keeps, makes the copy, puts the instrument in, updates it, changes one for the other and takes it out.
X-Plane may be open, with that very glider loaded: reload it afterwards. Windows may ask before opening it, because nobody has signed it.

## What it changes in the copy

| File | Change |
|---|---|
| `ASK21.acf` | One object more, 13 lines and the count, and the name (one the pilot gave is kept) |
| `ASK21_cockpit.obj` | One line less, `MAGNET magnet xpad`: in VR X-Plane hangs its own tablet on that arm |
| `plugins/xlua` | xLua 2 in place of xLua 1; the glider's own scripts stay and run with it |
| `plugins/xlua/scripts/XPSoar7` or `XPSoar` | The instrument, on the glider's tablet arm, with the ASK 21's polar |

What was there before is kept in the copy, in `xp-soar-before`. If a file cannot be written, everything is put back. When it does not recognise the glider it says why
and changes nothing; that can happen after Laminar changes the ASK 21.

## Files

- `install.ps1` is all of it, for the PowerShell that every Windows has; `Install XP-Soar.cmd` opens it. `-Do list|new|install|remove` works without the window.
- `make_package.py OUT --xlua DIR` makes the zip. DIR is [xLua 2](https://github.com/X-Plane/XLua/releases) unpacked, the folder with `win_x64`. 2.0.1-r1 is the one
  XP-Soar was tried with.
- `test_windows.py` holds `install.ps1` against `install.py`, byte by byte, on copies of the ASK 21 in your X-Plane:

      set XPLANE12=D:\X-Plane 12
      set XLUA2=C:\downloads\xlua2
      python -m pytest installer/test_windows.py

- `test_install.py` runs `install.py` as a pilot would, on a made-up X-Plane. It needs nothing, and runs on GitHub on macOS and Linux:

      python3 installer/test_install.py

- `try_window.ps1` uses the window by itself, on a made-up X-Plane.
