"""install.py, as a pilot on macOS or Linux runs it, on a made-up X-Plane. Needs neither X-Plane nor xLua 2.

    python3 test_install.py

What it writes in X-Plane's real ASK 21 is held against the installer for Windows in test_windows.py.
"""
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import install

HERE = Path(__file__).resolve().parent
ACF = "\n".join(["P acf/_name Schleicher ASK 21", "P _obja/0/_v10_att_file_stl instruments/xPad/xPad_arm.obj", "P _obja/count 1", "END", ""])


class AsAPilot(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="xps")
        self.addCleanup(folder.cleanup)
        self.here = Path(folder.name).resolve()
        self.xplane = self.here / "X-Plane ñ 12"
        self.original = self.xplane / "Aircraft" / "Laminar Research" / "Schleicher ASK 21"
        self.copy = self.xplane / "Aircraft" / "Extra Aircraft" / "Schleicher ASK 21 XP-Soar"
        old = self.original / "plugins" / "xlua"
        for system in ("mac_x64", "lin_x64", "win_x64"):
            (old / system).mkdir(parents=True)
            (old / system / "xlua.xpl").write_bytes(b"xLua 1")
        (old / "scripts" / "ask21").mkdir(parents=True)
        (old / "scripts" / "ask21" / "ask21.lua").write_text("-- the glider's own\n")
        (self.original / install.ACF).write_bytes(ACF.encode())
        (self.original / install.COCKPIT).write_bytes(f"I\n800\nOBJ\n{install.MAGNET}\nTRIS 0 3\n".encode())
        # the zip, unpacked, with install.py put in it
        self.package = self.here / "Down loads" / "XP-Soar"
        files = self.package / "files"
        for name in ("XPSoar7", "XPSoar"):
            shutil.copytree(HERE.parent / name, files / name)
        shutil.copytree(HERE / "tasks", files / "tasks")
        for system in ("mac_x64", "lin_x64", "win_x64"):
            (files / "xlua2" / system).mkdir(parents=True)
            (files / "xlua2" / system / "xlua2.xpl").write_bytes(b"xLua 2 for " + system.encode())
        shutil.copy2(HERE / "install.py", self.package)

    def run_it(self, *more):
        return subprocess.run([sys.executable, "install.py", str(self.xplane), *more], cwd=self.package, capture_output=True, text=True, timeout=60)

    def tree(self, folder):
        return {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob("*") if p.is_file()}

    def test_a_copy_with_the_instrument_and_the_original_as_it_was(self):
        before = self.tree(self.original)
        p = self.run_it()
        self.assertEqual((p.returncode, p.stderr), (0, ""))
        self.assertEqual(self.tree(self.original), before)
        got = self.tree(self.copy)
        self.assertIn(b"P acf/_name Schleicher ASK 21 XP-Soar\n", got["ASK21.acf"])
        self.assertIn(b"P _obja/count 2\n", got["ASK21.acf"])
        self.assertNotIn(b"MAGNET", got["ASK21_cockpit.obj"])
        for system in ("mac_x64", "lin_x64", "win_x64"):
            self.assertEqual(got[f"plugins/xlua/{system}/xlua.xpl"], b"xLua 2 for " + system.encode())
        self.assertEqual(got["plugins/xlua/scripts/ask21/ask21.lua"], before["plugins/xlua/scripts/ask21/ask21.lua"])
        at = "../plugins/xlua/scripts/XPSoar7/3D/XPSoar7.obj"
        self.assertIn(at.encode(), got["ASK21.acf"])
        self.assertTrue((self.copy / at[3:]).is_file())  # X-Plane counts from the folder objects
        self.assertEqual(len(list((self.xplane / "Output" / "xp-soar" / "tasks").iterdir())), 3)

    def test_again_keeps_the_pilots_settings_and_tasks(self):
        self.run_it()
        ini = self.copy / "plugins/xlua/scripts/XPSoar7/config.ini"
        ini.write_bytes(install.with_settings(install.read(ini), {"map_width_km": 50}).encode("latin-1"))
        tasks = self.xplane / "Output" / "xp-soar" / "tasks"
        for path in list(tasks.iterdir())[1:]:
            path.unlink()
        before, p = self.tree(self.copy), self.run_it()
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("there already", p.stdout)
        self.assertEqual(self.tree(self.copy), before)
        self.assertEqual(len(list(tasks.iterdir())), 1)
        self.assertEqual(self.run_it("--small").returncode, 0)
        self.assertEqual(install.installed(self.copy), "XPSoar")

    def test_what_cannot_be_done_is_told_and_leaves_no_copy(self):
        (self.original / install.COCKPIT).write_text("another one\n")
        p = self.run_it()
        self.assertEqual(p.returncode, 1)
        self.assertIn("not installed: the cockpit file", p.stderr)
        self.assertFalse(self.copy.exists())
        shutil.rmtree(self.package / "files")
        self.assertIn("not complete", self.run_it().stderr)
        self.xplane = self.here / "elsewhere"
        self.assertIn("ASK 21 is not in", self.run_it().stderr)
        self.assertFalse(self.xplane.exists())


if __name__ == "__main__":
    unittest.main()
