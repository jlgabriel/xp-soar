"""Put XP-Soar in a copy of X-Plane 12's own ASK 21, on macOS and Linux. Needs Python 3.9 or later and nothing else.

    python3 install.py "/path/to/X-Plane 12"             a copy of the ASK 21 with the 7 inch; again, brings it up to date
    python3 install.py "/path/to/X-Plane 12" --small     with the 5.4 inch, or changes that copy's 7 inch for it

It is run in the folder XP-Soar that comes out of the zip, beside `files`. docs/mac-linux.md goes step by step. The same work
as install.ps1, the installer for Windows: test_windows.py holds one against the other, byte by byte.

None of Laminar's files are given out with XP-Soar: the few lines they need are changed in the copy. X-Plane's own ASK 21 is
only read. In the copy:

    ASK21.acf             one more object, XP-Soar's, and the name in X-Plane's list
    ASK21_cockpit.obj     without the magnet of the tablet arm: in VR X-Plane hangs its own tablet there
    plugins/xlua          xLua 2 in place of xLua 1 (it runs the glider's own scripts too), and XP-Soar's folder in scripts

What was there before is kept in the copy's folder `xp-soar-before`. Everything is worked out and checked before the first
file is written; if writing fails, what was written is undone. Text is handled as latin-1, which gives back every byte.
"""
import argparse
import os
import re
import shutil
import sys
from pathlib import Path

ACF, COCKPIT = "ASK21.acf", "ASK21_cockpit.obj"
ORIGINAL = ("laminar research", "schleicher ask 21")
NAME, NEW_NAME = "Schleicher ASK 21", "Schleicher ASK 21 XP-Soar"
BEFORE = "xp-soar-before"
IN_USE = ".in-use"  # added to the name of a file which had to make room while X-Plane had it open
INSTRUMENTS = {"XPSoar7": "7 inch", "XPSoar": "5.4 inch"}  # folder and script: what the menu calls it

# The end of the glider's tablet arm and the arm's own turns, and the front canopy, which carries panel and arm.
ARM, ARM_LEFT, ARM_UP, ARM_PROUD = "0.188052 0.095418 0.941534", 24, 10, 0.0018
HINGE, AXIS = "0.004353 0.135487 0.520378", "-1.000000 -0.000271 0.000000"
CANOPY = "sim/flightmodel2/misc/custom_slider_ratio[0]"
ARM_OBJECT = "instruments/xPad/xPad_arm.obj"
MAGNET = "MAGNET magnet xpad 0.187757 0.095384 0.943334"

# The size and Gust Compensation were chosen in a headset. The polar was measured in X-Plane's own ASK 21.
SETTINGS = {
    "size": 54, "own_vario": 1, "gust_compensation": 1, "polar_mass_kg": 541, "polar_turn_ms": 0.85,
    "polar": "77 0.86, 80 0.86, 90 0.86, 100 0.90, 120 1.11, 140 1.50, 150 1.82, 160 2.23, 170 2.80",
}
INSIDE_AND_CLICKABLE = 16385
OURS = re.compile(r"(?m)^(P _obja/\d+/_v10_att_file_stl )(\S*/scripts/(XPSoar7?)/3D/XPSoar7?\.obj)(\r?)$")


class InstallError(Exception):
    """Why XP-Soar was not installed, in words for the pilot."""


def read(path):
    return Path(path).read_bytes().decode("latin-1")


def object_path(instrument):
    return f"../plugins/xlua/scripts/{instrument}/3D/{instrument}.obj"


def with_object(acf, path, position=(0.0, 0.0, 0.0), tilt=0.0, flags=INSIDE_AND_CLICKABLE):
    """The aircraft's text with one more object, the last. position in feet, as in the file."""
    eol = "\r\n" if "\r\n" in acf else "\n"
    counts = re.findall(r"(?m)^P _obja/count (\d+)", acf)
    if len(counts) != 1:
        raise InstallError("the list of objects in the aircraft file is not as expected")
    n = int(counts[0])
    if f"P _obja/{n}/" in acf or n and f"P _obja/{n - 1}/" not in acf:
        raise InstallError("the list of objects in the aircraft file is not as expected")
    slot = {
        "_obj_flags": flags, "_v10_att_body": -1, "_v10_att_file_stl": path,
        "_v10_att_gear": -1, "_v10_att_phi_ref": "0.000000000", "_v10_att_psi_ref": "0.000000000",
        "_v10_att_the_ref": f"{tilt:.9f}", "_v10_att_wing": -1,
        "_v10_att_x_acf_prt_ref": f"{position[0]:.9f}",
        "_v10_att_y_acf_prt_ref": f"{position[1]:.9f}",
        "_v10_att_z_acf_prt_ref": f"{position[2]:.9f}",
        "_v10_is_internal": 0, "_v10_steers_with_gear": 0,
    }
    lines = "".join(f"P _obja/{n}/{k} {v}{eol}" for k, v in slot.items())
    return acf.replace(f"P _obja/count {n}{eol}", lines + f"P _obja/count {n + 1}{eol}")


def with_name(acf, name):
    new, n = re.subn(r"(?m)^P acf/_name [^\r\n]*", lambda _: f"P acf/_name {name}", acf)
    if n != 1:
        raise InstallError("the aircraft file has no name")
    return new


def without_magnet(cockpit):
    """The cockpit without the arm's magnet; the same text if it is already out, None if there is another one."""
    lines = re.findall(r"(?m)^MAGNET magnet xpad [^\r\n]*\r?\n", cockpit)
    if not lines:
        return cockpit
    if len(lines) != 1 or not lines[0].startswith(MAGNET):
        return None
    return cockpit.replace(lines[0], "")


def with_settings(ini, values):
    """The settings text with these values; a key it does not have is an error."""
    for key, value in values.items():
        ini, n = re.subn(rf"(?m)^{re.escape(key)} =[^\r\n]*", lambda _: f"{key} = {value}", ini)
        if n != 1:
            raise InstallError(f"no setting {key}")
    return ini


def settings(ini):
    return dict(re.findall(r"(?m)^(\w+) =[ \t]*([^\r\n]*?)[ \t]*\r?$", ini))


def mounted(obj, begin, grow):
    """The instrument's object inside the mount's animation. All sizes keep the lower edge of the first 43, which had no
    knobs, and grow up (grow 1), or the upper one and grow down (-1)."""
    obj, n = re.subn(r"# GROWN (\S+)", lambda m: "ANIM_trans 0 {0:.6f} 0 0 {0:.6f} 0".format(grow * float(m[1])), obj)
    if n not in (3, 1):  # XP-Soar's three sizes, XP-Soar 7's one
        raise InstallError("XP-Soar's own object is damaged")
    for mark, new in (("# MOUNT_BEGIN\n", begin), ("# MOUNT_END\n", "ANIM_end\n")):
        if obj.count(mark) != 1:
            raise InstallError("XP-Soar's own object is damaged")
        obj = obj.replace(mark, new)
    return obj


def on_arm(obj):
    """At the end of the ASK 21's arm, in the aircraft's own axes, moving with the canopy."""
    back = " ".join(f"{-float(v):.6f}" for v in HINGE.split())
    return mounted(obj, f"ANIM_begin\nANIM_trans {HINGE} {HINGE}\nANIM_rotate_begin {AXIS} {CANOPY}\n"
                   "ANIM_rotate_key 0 0\nANIM_rotate_key 0.3 0\nANIM_rotate_key 1 45\nANIM_rotate_end\n"
                   f"ANIM_trans {back} {back}\nANIM_trans {ARM} {ARM}\n"
                   f"ANIM_rotate 0 -1 0 {ARM_LEFT} {ARM_LEFT} 0 1 none\nANIM_rotate -1 0 0 {ARM_UP} {ARM_UP} 0 1 none\n"
                   f"ANIM_trans 0 0 {ARM_PROUD} 0 0 {ARM_PROUD}\n", 1)  # up, clear of the microphone


def is_original(folder):
    folder = Path(folder).resolve()
    return (folder.parent.name.lower(), folder.name.lower()) == ORIGINAL


def is_copy(folder):
    """Is it Laminar's ASK 21, and not another author's? By its tablet arm."""
    try:
        return (Path(folder) / COCKPIT).is_file() and ARM_OBJECT in read(Path(folder) / ACF)
    except OSError:
        return False


def find_copies(aircraft, depth=5):
    """The folders with a copy of Laminar's ASK 21 under X-Plane's Aircraft folder; the original is left out."""
    found = []

    def look(folder, left):
        try:
            entries = list(os.scandir(folder))
        except OSError:
            return
        names = {e.name.lower() for e in entries}
        if ACF.lower() in names:
            if not is_original(folder) and is_copy(folder):
                found.append(Path(folder))
        elif left and not any(n.endswith(".acf") for n in names):  # inside another aircraft there is none
            for e in entries:
                if e.is_dir(follow_symlinks=False):
                    look(e.path, left - 1)

    look(aircraft, depth)
    return sorted(found, key=lambda p: str(p).lower())


def installed(folder):
    """Which instrument this copy has: "XPSoar7", "XPSoar" or None."""
    try:
        there = OURS.findall(read(Path(folder) / ACF))
    except OSError:
        return None
    return there[0][2] if there else None


def new_texts(folder, instrument, files):
    """The three texts to write, checked: aircraft, cockpit and settings; and the object on its arm."""
    acf, cockpit = read(folder / ACF), read(folder / COCKPIT)
    if ARM_OBJECT not in acf:
        raise InstallError("this ASK 21 has no tablet arm: is it X-Plane 12's?")
    there = OURS.findall(acf)
    if len(there) > 1:
        raise InstallError("this copy has more than one XP-Soar")
    if there:
        acf = OURS.sub(lambda m: m[1] + object_path(instrument) + m[4], acf)
    else:
        acf = with_object(acf, object_path(instrument))
        if re.search(rf"(?m)^P acf/_name {re.escape(NAME)}\r?$", acf):
            acf = with_name(acf, NEW_NAME)  # a name the pilot gave is kept
    if not there and "MAGNET magnet xpad" not in cockpit:
        raise InstallError("the cockpit file is not the one XP-Soar knows")
    cockpit = without_magnet(cockpit)
    if cockpit is None:
        raise InstallError("the tablet arm is not where XP-Soar knows it")
    ini = read(files / instrument / "config.ini")
    has = settings(ini)
    ini = with_settings(ini, {k: v for k, v in SETTINGS.items() if k in has})
    for old in folder / "plugins" / "xlua" / "scripts" / instrument, folder / BEFORE / instrument:
        if (old / "config.ini").is_file():  # what the pilot changed stays, also when it comes back after the other one
            ini = with_settings(ini, {k: v for k, v in settings(read(old / "config.ini")).items() if k in has})
            break
    return acf, cockpit, ini, on_arm(read(files / instrument / "3D" / f"{instrument}.obj"))


def tidy(folder):
    """Take away what `write` had to rename, once nothing uses it."""
    for old in (Path(folder) / "plugins" / "xlua").rglob("*" + IN_USE):
        try:
            old.unlink()
        except OSError:
            pass  # still in use: next time


def write(path, data):
    """All of the file or none of it. Windows does not let go of the xLua of the glider in use, but lets it be renamed."""
    if path.is_file() and path.read_bytes() == data:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    new = path.with_name(path.name + ".new")
    try:
        new.write_bytes(data)
        try:
            os.replace(new, path)
        except PermissionError:
            if not path.is_file():
                raise
            old = path.with_name(path.name + IN_USE)
            old.unlink(missing_ok=True)
            os.rename(path, old)
            try:
                os.replace(new, path)
            except OSError:
                os.rename(old, path)
                raise
    finally:
        new.unlink(missing_ok=True)


def install(folder, instrument, files):
    """Put `instrument` in the copy at `folder`, or bring the one it has up to date. files: the folder with XPSoar7,
    XPSoar and xlua2. The glider may be the one in use: X-Plane shows it after a reload. Raises InstallError, and then nothing has changed."""
    folder, files = Path(folder), Path(files)
    if instrument not in INSTRUMENTS:
        raise InstallError(f"no instrument {instrument}")
    if is_original(folder):
        raise InstallError("this is X-Plane's own ASK 21: duplicate its folder and use the copy")
    for name in (ACF, COCKPIT):
        if not (folder / name).is_file():
            raise InstallError(f"{name} is not in this folder")
    if (folder / "plugins" / "xlua2").exists():
        raise InstallError("this copy already has an xLua 2 of its own")
    source = files / "xlua2"
    if not (source / "win_x64" / "xlua2.xpl").is_file() or not (files / instrument / f"{instrument}.lua").is_file():
        raise InstallError("XP-Soar's own files are not complete: unpack it again")
    acf, cockpit, ini, obj = new_texts(folder, instrument, files)

    xlua, scripts = folder / "plugins" / "xlua", folder / "plugins" / "xlua" / "scripts"
    todo = {}  # path in the copy: what it will hold
    for path in sorted(source.rglob("*")):
        if path.is_file():
            to = path.relative_to(source)
            todo[xlua / (to.with_name("xlua.xpl") if to.name == "xlua2.xpl" else to)] = path.read_bytes()
    for path in sorted((files / instrument).rglob("*")):
        if path.is_file():
            todo[scripts / instrument / path.relative_to(files / instrument)] = path.read_bytes()
    todo[scripts / instrument / "config.ini"] = ini.encode("latin-1")
    todo[scripts / instrument / "3D" / f"{instrument}.obj"] = obj.encode("latin-1")
    todo[folder / COCKPIT] = cockpit.encode("latin-1")
    todo[folder / ACF] = acf.encode("latin-1")  # last: until then the copy flies as before

    tidy(folder)
    fresh = installed(folder) is None
    undo, done = {}, []
    other = scripts / next(i for i in INSTRUMENTS if i != instrument)  # two would run at once
    aside = folder / BEFORE / other.name
    try:
        for path, data in todo.items():
            undo[path] = path.read_bytes() if path.is_file() else None
            if fresh and undo[path] is not None and undo[path] != data:
                kept = folder / BEFORE / path.relative_to(folder)
                if kept.suffix == ".acf":  # X-Plane lists every .acf it finds
                    kept = kept.with_name(kept.name + ".txt")
                if not kept.exists():
                    write(kept, undo[path])
        if other.is_dir():  # with the pilot's settings, in case it comes back
            if aside.exists():
                shutil.rmtree(aside)
            aside.parent.mkdir(parents=True, exist_ok=True)
            shutil.move(other, aside)
            done.append(None)
        for path, data in todo.items():
            done.append(path)
            write(path, data)
    except OSError as e:
        for path in reversed(done):
            if path is None:
                shutil.move(aside, other)
            elif undo[path] is None:
                path.unlink(missing_ok=True)
            else:
                write(path, undo[path])
        raise InstallError(f"a file could not be written, and nothing was changed ({e})") from e
    return fresh


def make(xplane, instrument, files):
    """The copy of the ASK 21 with the instrument in it: a new one, or the one made before, brought up to date. Gives its folder
    and whether it is new. What fails in a new copy leaves no copy."""
    aircraft = Path(xplane) / "Aircraft"
    original, copy = aircraft / "Laminar Research" / NAME, aircraft / "Extra Aircraft" / NEW_NAME
    if not (original / ACF).is_file():
        raise InstallError(f"X-Plane 12's ASK 21 is not in {original}")
    new = not copy.exists()
    try:
        if new:
            shutil.copytree(original, copy)
        install(copy, instrument, files)
    except (OSError, InstallError):
        if new:
            shutil.rmtree(copy, ignore_errors=True)
        raise
    return copy, new


def add_tasks(xplane, files):
    """The folder for the pilot's tasks, with the example ones if it has none."""
    tasks = Path(xplane) / "Output" / "xp-soar" / "tasks"
    tasks.mkdir(parents=True, exist_ok=True)
    if not any(p.suffix.lower() in (".cup", ".pln") for p in tasks.iterdir()):
        for path in sorted((Path(files) / "tasks").glob("*.cup")):
            (tasks / path.name).write_bytes(path.read_bytes())
    return tasks


def main(args=None):
    ap = argparse.ArgumentParser(description="Put XP-Soar in a copy of X-Plane 12's own ASK 21.")
    ap.add_argument("xplane", type=Path, help="the folder of X-Plane 12")
    ap.add_argument("--small", action="store_true", help="the 5.4 inch instrument, without tasks, in place of the 7 inch")
    ap.add_argument("--files", type=Path, default=Path(__file__).resolve().parent / "files", help="the folder files of the zip, if it is not here")
    a = ap.parse_args(args)
    instrument = "XPSoar" if a.small else "XPSoar7"
    try:
        copy, new = make(a.xplane, instrument, a.files)
        tasks = add_tasks(a.xplane, a.files)
    except (OSError, InstallError) as e:
        print(f"XP-Soar was not installed: {e}", file=sys.stderr)
        return 1
    print(f"Done: the {INSTRUMENTS[instrument]} is in {copy}" + ("" if new else ", which was there already"))
    print(f'In X-Plane, choose the aircraft "{NEW_NAME}".')
    print(f"Tasks (CUP and PLN files) go in {tasks}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
