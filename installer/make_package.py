"""Pack XP-Soar with its Windows installer.

    python make_package.py OUT [--xlua DIR]      OUT/XP-Soar/ and OUT/XP-Soar-<version>-Windows.zip

Nothing of Laminar's gliders goes in. xLua 2 (MIT, Laminar Research) is not in this repository: DIR, or the environment's
XLUA2, is its unpacked plugin folder, the one with win_x64 and init.lua.
"""
import argparse
import os
import shutil
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
VERSION = (ROOT / "VERSION").read_text("utf-8").strip()
XLUA = Path(os.environ.get("XLUA2", ROOT / "xlua2"))
SKIP = shutil.ignore_patterns("example_scripts", "scripts", "docs", "__pycache__")


def make(out, xlua=XLUA):
    if not (Path(xlua) / "win_x64" / "xlua2.xpl").is_file():
        raise SystemExit(f"xLua 2 is not in {xlua}: say where with --xlua, or in XLUA2")
    package = Path(out) / "XP-Soar"
    if package.exists():
        shutil.rmtree(package)
    files = package / "files"
    files.mkdir(parents=True)
    shutil.copy2(HERE / "Install XP-Soar.cmd", package)
    shutil.copy2(HERE / "README-pilot.txt", package / "README.txt")
    shutil.copy2(ROOT / "LICENSE", package)
    shutil.copy2(HERE / "install.ps1", files)
    shutil.copytree(HERE / "tasks", files / "tasks")
    for instrument in ("XPSoar7", "XPSoar"):
        shutil.copytree(ROOT / instrument, files / instrument)
        shutil.copy2(ROOT / "map_points.txt", files / instrument)
    shutil.copytree(xlua, files / "xlua2", ignore=SKIP)
    shutil.copy2(HERE / "LICENSE-xLua.txt", files / "xlua2")
    return package


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("out", type=Path)
    ap.add_argument("--xlua", type=Path, default=XLUA)
    a = ap.parse_args()
    package = make(a.out, a.xlua)
    target = a.out / f"XP-Soar-{VERSION}-Windows.zip"
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as z:
        for path in sorted(package.rglob("*")):
            if path.is_file():
                z.write(path, path.relative_to(package.parent).as_posix())
    print(target, f"{target.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
