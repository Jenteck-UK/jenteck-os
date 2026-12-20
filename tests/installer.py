"""Run with python3 tests/installer.py. Never invoke a disk utility."""
import runpy
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

installer = Path(__file__).resolve().parents[1] / "desktop/rootfs-overlay/usr/bin/jenteck-install"
with patch.dict(sys.modules, {"gi": Mock(), "gi.repository": Mock(Gtk=SimpleNamespace(Window=object))}):
    module = runpy.run_path(str(installer))
eligible = module["eligible_disk"]
wizard = module["JenteckInstaller"]


class DiskTests(unittest.TestCase):
    def test_disk_filter(self):
        disk = dict(name="nvme0n1", type="disk", size=32 * 1024**3, ro=False, mountpoints=[])
        self.assertTrue(eligible(disk))
        for change in (dict(ro=True), dict(size=1), dict(mountpoints=["/mnt/live"]),
                       dict(type="loop"), dict(name="unknown"), dict(children=[
                           dict(type="part", mountpoints=["[SWAP]"])]),
                       dict(children=[dict(type="part", mountpoints=["/"])]),
                       dict(children=[dict(type="part", mountpoints=[None], children=[{}])])):
            self.assertFalse(eligible({**disk, **change}))

    def test_manual_cannot_start(self):
        ui = Mock()
        ui._radio_erase.get_active.return_value = False
        wizard._start_install(ui)
        ui._go_to.assert_called_once_with(2)

    def test_revalidation_and_layout(self):
        for sequence, swap in (("2", False), ("1", True), ("1", False)):
            ui = Mock(disk="/dev/vda", disk_sequence="1", use_swap=swap)
            commands = []

            def record(cmd):
                commands.append(cmd)
                if cmd.startswith("partprobe"):
                    raise StopIteration

            with patch.dict(wizard._do_install.__globals__, {
                "run": record, "subprocess": Mock(), "os": Mock(), "shutil": Mock(),
                "get_disks": lambda: [("/dev/vda", "32 GB", "test", sequence)]
            }):
                if sequence != "1":
                    with self.assertRaisesRegex(RuntimeError, "disk changed"):
                        wizard._do_install(ui)
                    self.assertFalse(commands)
                else:
                    with self.assertRaises(StopIteration):
                        wizard._do_install(ui)
                    self.assertEqual(any("mkpart swap" in c for c in commands), swap)


if __name__ == "__main__":
    unittest.main()
