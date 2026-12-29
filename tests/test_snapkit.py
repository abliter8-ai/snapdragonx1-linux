import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import snapkit

PURWA = "lenovo-ideacentre-mini-x-purwa"
DTB = snapkit.ROOT / "device-tree" / "purwa-lenovo-ideacentre-mini-01q8x10.dtb"
FIRMWARE = snapkit.ROOT / "firmware" / PURWA


class Kit(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.tmp = Path(folder.name)

    def test_device_tree_is_the_tested_one(self):
        self.assertEqual(snapkit.digest(DTB), snapkit.profile(PURWA)["dtb_sha256"])
        self.assertEqual(len(snapkit.firmware_names(DTB)), 5)

    def test_every_profile_has_its_device_tree(self):
        for path in (snapkit.ROOT / "profiles").glob("*.json"):
            device = json.loads(path.read_text())
            tree = snapkit.ROOT / "device-tree" / device["dtb"]
            model = snapkit.dt_properties(tree.read_bytes())["/model"].rstrip(b"\0").decode()
            self.assertEqual(model, device["model"], path.name)
            self.assertGreaterEqual(len(snapkit.firmware_names(tree)), 5, path.name)

    def test_capture_finds_the_known_set(self):
        snapkit.capture(FIRMWARE, DTB, self.tmp / "out")
        self.assertEqual((self.tmp / "out/firmware.json").read_text(), (FIRMWARE / "firmware.json").read_text())

    def test_capture_refuses_missing_and_conflicting_files(self):
        with self.assertRaises(SystemExit):
            snapkit.capture(self.tmp, DTB, self.tmp / "out")
        for name in ("old", "new"):
            for entry in snapkit.load(FIRMWARE / "firmware.json")["files"]:
                path = self.tmp / "two" / name / Path(entry["path"]).name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes((FIRMWARE / entry["path"]).read_bytes() + (b"x" if name == "new" else b""))
        with self.assertRaises(SystemExit):
            snapkit.capture(self.tmp / "two", DTB, self.tmp / "out2")

    def test_probe_matches_only_the_right_board(self):
        info = {"product_name": "91B6001CUK", "board_name": "3796"}
        self.assertEqual(snapkit.match_profile(info)["id"], PURWA)
        self.assertIsNone(snapkit.match_profile({**info, "board_name": "1"}))

    def test_write_is_read_back(self):
        image, disk = self.tmp / "image", self.tmp / "disk"
        image.write_bytes(bytes(range(256)) * 40000)
        disk.write_bytes(b"\xff" * 12_000_000)
        self.assertTrue(snapkit.write_and_check(image, disk))
        self.assertEqual(disk.stat().st_size, 12_000_000)
        real = snapkit.digest
        with mock.patch.object(snapkit, "digest", lambda p, *a, **k: "bad" if k.get("limit") else real(p)):
            self.assertFalse(snapkit.write_and_check(image, disk))

    def test_download_with_a_wrong_hash_is_refused(self):
        source = self.tmp / "file"
        source.write_bytes(b"abc")
        item = {"name": "file", "size": 3, "sha256": "0" * 64, "url": source.as_uri()}
        with mock.patch.object(snapkit, "CACHE", self.tmp / "cache"), self.assertRaises(SystemExit):
            snapkit.fetch(item)
        self.assertFalse((self.tmp / "cache/file").exists())

    def test_downloads_are_complete(self):
        groups = json.loads((snapkit.ROOT / "downloads.json").read_text())
        for item in [i for g in groups.values() for i in g.get("packages", [g])]:
            self.assertRegex(item["sha256"], r"^[0-9a-f]{64}$")
            self.assertTrue(item["url"].startswith("https://") and item["size"] > 0)


if __name__ == "__main__":
    unittest.main()
