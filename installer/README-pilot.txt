XP-Soar for X-Plane 12's ASK 21 (Windows)

A soaring computer for the 3D cockpit: map, vario, thermal, task and final glide. It works on its own, whatever makes the lift.
Needs X-Plane 12.4.4 or later. Nothing else has to be installed.

1. Unpack the whole zip anywhere, for example on the desktop.
2. Double-click "Install XP-Soar". Windows may ask whether you trust it: the program is the text file files\install.ps1,
   which you can read before you say yes.
3. Choose "Make a new copy with it". X-Plane's own ASK 21 stays as it is; the new one is called "Schleicher ASK 21 XP-Soar".
4. Load that glider in X-Plane. It is among the aircraft as "Schleicher ASK 21 XP-Soar".

The pilot's manual, with a first task step by step: https://github.com/jlgabriel/xp-soar/blob/main/docs/pilot-guide.md

Tasks: put your .cup and .pln files in the folder Output\xp-soar\tasks of X-Plane. On page 6 touch REFRESH to read
it again, also in flight. Three short ones are there to begin with: Gap (France), Bitterwasser (Namibia), Santiago (Chile).

To update: unpack the new zip, open its installer, choose your copy and "Put it in the copy chosen". Your settings stay.
From 0.9: the instrument now follows a task you choose in XP-Gliding too; own_tasks = 2 in config.ini keeps it to its own.
To change one size for the other: the same, with the other one marked.
To take it out: choose your copy and "Take XP-Soar out of it"; or delete the copy.

If something fails, X-Plane's Log.txt has the version and what the instrument did:
attach it to an issue at https://github.com/jlgabriel/xp-soar/issues

Files changed in the copy are kept in its folder xp-soar-before. License: MIT (LICENSE). xLua 2: MIT, Laminar Research
(files\xlua2\LICENSE-xLua.txt).
