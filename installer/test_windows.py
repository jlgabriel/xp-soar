"""The Windows installer (install.ps1) against reference.py, byte by byte, on copies of X-Plane's own ASK 21 (read, never
written), run by the PowerShell that comes with Windows.

    python -m pytest test_windows.py      needs XPLANE12, X-Plane 12's folder, and XLUA2 (see make_package.py)
"""
import ctypes
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import pytest

import make_package
import reference as core

ASK21 = Path(os.environ.get("XPLANE12", "X-Plane 12")) / "Aircraft" / "Laminar Research" / "Schleicher ASK 21"
SCRIPTS = Path("plugins/xlua/scripts")
pytestmark = [
    pytest.mark.skipif(sys.platform != "win32", reason="for Windows"),
    pytest.mark.skipif(not ASK21.is_dir() or not (make_package.XLUA / "win_x64").is_dir(), reason="needs XPLANE12 and XLUA2"),
]


@pytest.fixture
def copy(tmp_path):
    """A pilot's copy, only with what matters here."""
    folder = tmp_path / "Aircraft" / "Extra Aircraft" / "My ASK 21"
    (folder / "plugins").mkdir(parents=True)
    for name in (core.ACF, core.COCKPIT):
        shutil.copy2(ASK21 / name, folder)
    shutil.copytree(ASK21 / "plugins" / "xlua", folder / "plugins" / "xlua")
    return folder


def tree(folder):
    return {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob("*") if p.is_file()}


def spoil(copy, name, old, new):
    path = copy / name
    text = core.read(path)
    assert old in text
    path.write_bytes(text.replace(old, new).encode("latin-1"))


@pytest.fixture
def tmp_path():
    """Short: pytest's own, with the name of the test in it, is longer than Windows lets a path be."""
    with tempfile.TemporaryDirectory(prefix="xps", ignore_cleanup_errors=True) as folder:
        yield Path(folder).resolve()


@pytest.fixture(scope="session")
def package(tmp_path_factory):
    return make_package.make(tmp_path_factory.mktemp("with a space, and ñ"))


def run(package, *args, local=None):
    p = subprocess.run(["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", package / "files" / "install.ps1", *map(str, args)],
                       capture_output=True, env={**os.environ, **({"LOCALAPPDATA": str(local)} if local else {})}, timeout=120)
    return p.returncode, p.stdout.decode("utf-8", "replace").strip(), p.stderr.decode("cp850", "replace").replace("\r\n", "")


def put(package, folder, instrument="XPSoar7"):
    code, out, err = run(package, "-Do", "install", "-Copy", folder, "-Instrument", instrument)
    assert code == 0, err
    return out


def twin(folder):
    other = folder.with_name(folder.name + " twin")
    shutil.copytree(folder, other)
    return other


def set_mine(folder, instrument="XPSoar7", **values):
    ini = folder / SCRIPTS / instrument / "config.ini"
    ini.write_bytes(core.with_settings(core.read(ini), values).encode("latin-1"))


def test_the_same_bytes_as_core_all_along(copy, package):
    """New, again, one instrument for the other and back, with the pilot's own settings; then out."""
    before, other, files = tree(copy), twin(copy), package / "files"
    for instrument in ("XPSoar7", "XPSoar7", "XPSoar", "XPSoar7"):
        fresh = core.install(other, instrument, files)
        assert put(package, copy, instrument).split("\t")[1] == str(fresh)
        assert tree(copy) == tree(other)
        for folder in (copy, other):
            set_mine(folder, instrument, map_width_km=50)
    code, _, err = run(package, "-Do", "remove", "-Copy", copy)
    assert code == 0, err
    after = tree(copy)
    kept = {n for n in after if n.startswith(core.BEFORE)}
    assert {n: d for n, d in after.items() if n not in kept} == before
    assert not list((copy / SCRIPTS).glob("XPSoar*"))
    put(package, copy)  # and it comes back as the pilot had it
    assert core.settings(core.read(copy / SCRIPTS / "XPSoar7" / "config.ini"))["map_width_km"] == "50"


def test_the_pilots_name_and_line_ends_stay(copy, package):
    acf = copy / core.ACF
    text = core.with_name(core.read(acf), r"Mine $1 \1").replace("\r\n", "\n").replace("\n", "\r\n")
    acf.write_bytes(text.encode("latin-1"))
    before, other = tree(copy), twin(copy)
    core.install(other, "XPSoar7", package / "files")
    put(package, copy)
    assert tree(copy) == tree(other)
    assert run(package, "-Do", "remove", "-Copy", copy)[0] == 0
    assert (copy / core.ACF).read_bytes() == before[core.ACF]


@pytest.mark.parametrize("name, old, new, why", [
    (core.COCKPIT, core.MAGNET, "MAGNET magnet xpad 0.2 0.1 0.9", "arm is not where"),
    (core.COCKPIT, "MAGNET magnet xpad", "# none", "cockpit file"),
    (core.ACF, core.ARM_OBJECT, "other.obj", "no tablet arm"),
    (core.ACF, "P _obja/count 24", "P _obja/count 23", "list of objects"),
    (core.ACF, "P _obja/count 24", "P _obja/count 30", "list of objects"),
])
def test_a_glider_it_does_not_know_is_left_alone(copy, package, name, old, new, why):
    spoil(copy, name, old, new)
    before = tree(copy)
    code, _, err = run(package, "-Do", "install", "-Copy", copy)
    assert code and why in err
    assert tree(copy) == before


def test_a_path_too_long_is_told_before_anything_is_written(copy, package):
    deep = copy.with_name("a" * 110)
    copy.rename(deep)
    before = tree(deep)
    code, _, err = run(package, "-Do", "install", "-Copy", deep)
    assert code and "too long" in err and tree(deep) == before


def test_the_original_is_refused(tmp_path, copy, package):
    original = tmp_path / "Aircraft" / "Laminar Research" / "Schleicher ASK 21"
    shutil.copytree(copy, original)
    before = tree(tmp_path)
    for path in (original, str(original).upper() + "\\", original / "plugins" / ".."):
        code, _, err = run(package, "-Do", "install", "-Copy", path)
        assert code and "X-Plane's own" in err
    assert tree(tmp_path) == before


def test_objects_added_after_ours_are_not_renumbered(copy, package):
    put(package, copy)
    acf = copy / core.ACF
    acf.write_bytes(core.with_object(core.read(acf), "other.obj").encode("latin-1"))
    before = tree(copy)
    code, _, err = run(package, "-Do", "remove", "-Copy", copy)
    assert code and "Plane Maker" in err and tree(copy) == before


def test_the_glider_in_use_can_be_changed_and_cleared(copy, package):
    """With its xLua really loaded in a program, as X-Plane has it."""
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.LoadLibraryExW.restype, k.FreeLibrary.argtypes = ctypes.c_void_p, [ctypes.c_void_p]
    before = set(tree(copy))
    put(package, copy)
    lib = copy / "plugins" / "xlua" / "win_x64" / "xlua.xpl"
    ours = lib.read_bytes()
    held = k.LoadLibraryExW(str(lib), None, 1)  # DONT_RESOLVE_DLL_REFERENCES
    assert held
    try:
        assert run(package, "-Do", "remove", "-Copy", copy)[0] == 0
        assert lib.read_bytes() == (ASK21 / "plugins" / "xlua" / "win_x64" / "xlua.xpl").read_bytes()
        left = {n for n in tree(copy) if not n.startswith(core.BEFORE)} - before
        assert left == {"plugins/xlua/win_x64/xlua.xpl" + core.IN_USE}  # and nothing of Windows's own (File.Replace left one)
    finally:
        k.FreeLibrary(held)
    put(package, copy)
    assert lib.read_bytes() == ours and not list(copy.rglob("*" + core.IN_USE))


@pytest.mark.parametrize("held", [core.ACF, "plugins/xlua/win_x64/xlua.xpl"])
def test_a_file_that_cannot_be_written_leaves_the_copy_as_it_was(copy, package, held):
    before = tree(copy)
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.CreateFileW.restype, k.CloseHandle.argtypes = ctypes.c_void_p, [ctypes.c_void_p]
    handle = k.CreateFileW(str(copy / held), 0x80000000, 1, None, 3, 0, None)  # others may read, not write nor rename
    try:
        code, _, err = run(package, "-Do", "install", "-Copy", copy)
    finally:
        k.CloseHandle(handle)
    assert code and "nothing was changed" in err
    assert {n: d for n, d in tree(copy).items() if not n.startswith(core.BEFORE)} == before
    put(package, copy)
    assert core.installed(copy) == "XPSoar7"


def test_a_new_copy_the_list_and_the_tasks_folder(tmp_path, copy, package):
    xplane = tmp_path / "X-Plane ñ 12"
    original = xplane / "Aircraft" / "Laminar Research" / "Schleicher ASK 21"
    shutil.copytree(copy, original)
    (xplane / "Resources" / "plugins").mkdir(parents=True)
    before = tree(original)
    first, second = (Path(run(package, "-Do", "new", "-XPlane", xplane)[1]) for _ in range(2))
    assert (first.name, second.name) == ("Schleicher ASK 21 XP-Soar", "Schleicher ASK 21 XP-Soar 2") and tree(first) == before
    tasks = put(package, first).split("\t")[2]
    assert Path(tasks) == xplane / "Output" / "xp-soar" / "tasks" and len(list(Path(tasks).iterdir())) == 3
    one, *others = Path(tasks).iterdir()
    one.rename(Path(tasks) / "mine.CUP")
    for path in others:
        path.unlink()
    put(package, second, "XPSoar")
    assert [p.name for p in Path(tasks).iterdir()] == ["mine.CUP"]
    (xplane / "Aircraft" / "NHA").mkdir()  # another author's ASK 21, the same file name
    (xplane / "Aircraft" / "NHA" / core.ACF).write_text("P acf/_name ASK 21\n")
    rows = dict((line + "\t").split("\t")[:2] for line in run(package, "-Do", "list", "-XPlane", xplane)[1].splitlines())
    assert rows == {str(first): "XPSoar7", str(second): "XPSoar"}
    assert {str(p) for p in core.find_copies(xplane / "Aircraft")} == set(rows)
    assert tree(original) == before


def test_what_is_given_out(package):
    names = {p.relative_to(package).as_posix() for p in package.rglob("*") if p.is_file()}
    assert {"Install XP-Soar.cmd", "README.txt", "LICENSE", "files/install.ps1", "files/xlua2/LICENSE-xLua.txt", "files/XPSoar7/nav.lua",
            "files/tasks/santiago-short-triangle.cup", "files/XPSoar7/places.lua", "files/XPSoar/places.lua"} <= names
    assert not [n for n in names if n.endswith((".acf", ".py", ".pyc")) or "probe" in n or n.endswith(core.COCKPIT)]
    assert (package / "files" / "install.ps1").read_bytes().isascii()  # PowerShell 5.1 reads anything else by the PC's own table
    assert core.settings(core.read(package / "files" / "XPSoar7" / "config.ini"))["own_tasks"] == "1"
