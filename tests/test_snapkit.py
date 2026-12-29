import argparse
import contextlib
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import snapkit

PURWA = "lenovo-ideacentre-mini-x-purwa"
DTB = snapkit.ROOT / "device-tree" / "purwa-lenovo-ideacentre-mini-01q8x10.dtb"
FIRMWARE = snapkit.ROOT / "firmware" / PURWA
LENOVO = {"product_name": "91B6001CUK", "board_name": "3796", "model": "Lenovo IdeaCentre Mini 01Q8X10 (Purwa)"}
HP = "hp-omnibook-5"  # a profile without product and board names
USB4 = "7.3.6-omarchy-usb4"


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

    def test_device_tree_never_outranks_the_hardware(self):
        self.assertEqual(snapkit.match_profile(LENOVO)["id"], PURWA)
        for change in ({"product_name": "OTHER"}, {"board_name": "OTHER"}, {"product_name": "OTHER", "board_name": "OTHER"}):
            self.assertIsNone(snapkit.match_profile({**LENOVO, **change}), change)
        # A name that cannot be read contradicts nothing.
        self.assertEqual(snapkit.match_profile({"model": LENOVO["model"]})["id"], PURWA)
        self.assertEqual(snapkit.match_profile({**LENOVO, "board_name": ""})["id"], PURWA)
        # Started with another machine's menu entry: the hardware still says what it is.
        self.assertEqual(snapkit.match_profile({**LENOVO, "model": snapkit.profile(HP)["model"]})["id"], PURWA)
        self.assertEqual(snapkit.match_profile({"product_name": "HP", "board_name": "1", "model": snapkit.profile(HP)["model"]})["id"], HP)

    def kit(self, info, profile=None, source=None, machine="aarch64"):
        """Run the kit command on a pretend machine. Returns None, or the reason it stopped."""
        args = argparse.Namespace(profile=profile, source=source, out=str(self.tmp / "kit"), hostname=None, ssh_key=None, untested=True)
        made = mock.Mock(side_effect=lambda kit, *a: kit.mkdir())
        shutil.rmtree(self.tmp / "kit", ignore_errors=True)
        with mock.patch.object(snapkit, "this_machine", lambda: info), mock.patch.object(snapkit, "make_kit", made), \
                mock.patch.object(snapkit.sys, "platform", "linux"), mock.patch.object(snapkit.platform, "machine", lambda: machine), \
                mock.patch.object(snapkit, "capture"), contextlib.redirect_stdout(io.StringIO()):
            try:
                snapkit.kit_command(args)
            except SystemExit as error:
                self.assertFalse(made.called)
                self.assertFalse((self.tmp / "kit").exists())
                return str(error)

    def test_capture_takes_the_npu_firmware_that_windows_uses(self):
        names = ["qcom/x/Board/cdsp_dtb.mbn", "qcom/x/Board/qccdsp8380.mbn"]
        def run(packages):
            with tempfile.TemporaryDirectory() as folder, mock.patch.object(snapkit, "firmware_names", return_value=names):
                for package, content in packages.items():
                    path = Path(folder, "in", package)
                    path.mkdir(parents=True)
                    (path / "qccdsp8380.mbn").write_text(content)
                    (path / "cdsp_dtbs.elf").write_text("tree")
                with contextlib.redirect_stdout(io.StringIO()):
                    snapkit.capture(Path(folder, "in"), "any.dtb", Path(folder, "out"))
                return [Path(folder, "out", n).read_text() for n in names]
        old, new = "qcsubsys_ext_cdsp8380.inf_arm64_1", "qcnspmcdm_ext_cdsp8380.inf_arm64_"
        self.assertEqual(run({old: "old", new + "1": "new"}), ["tree", "new"])
        for unclear in ({new + "1": "a", new + "2": "b"}, {old: "old", new + "1": "new", "other": "x"}):
            with self.assertRaises(SystemExit):
                run(unclear)

    def test_models_with_the_same_names_are_told_apart(self):
        name = "Microsoft Surface Pro, 11th Edition"
        lcd, oled = (snapkit.profile(f"microsoft-surface-pro-11-{v}") for v in ("lcd", "oled"))
        machine = {"product_name": name, "board_name": name}
        plus = machine | {"processor": "Snapdragon(R) X 10-core X1P64100 @ 3.40 GHz"}
        elite = machine | {"processor": "Snapdragon(R) X Elite - X1E80100 - Qualcomm(R) Oryon(TM) CPU"}
        self.assertEqual(snapkit.match_profile(plus)["id"], lcd["id"])
        self.assertEqual(snapkit.match_profile(elite)["id"], oled["id"])
        self.assertIn("processor", snapkit.hardware_conflict(oled, plus))
        self.assertIn("processor", snapkit.hardware_conflict(lcd, elite))
        # Linux does not report the processor name: then the names alone decide nothing, and the started menu entry does.
        self.assertIsNone(snapkit.match_profile(machine))
        for device in (lcd, oled):
            self.assertIsNone(snapkit.hardware_conflict(device, machine))
            self.assertEqual(snapkit.match_profile(machine | {"model": device["model"]})["id"], device["id"])
            self.assertIn("Surface Pro, 11th Edition", snapkit.boot_guard(device))

    def test_kit_refuses_another_machine(self):
        self.assertIsNone(self.kit(LENOVO))
        self.assertIsNone(self.kit(LENOVO, PURWA))
        self.assertIn("No profile matches", self.kit({**LENOVO, "board_name": "OTHER"}))
        self.assertIn("board name is OTHER", self.kit({**LENOVO, "board_name": "OTHER"}, PURWA))
        self.assertIn("product name is OTHER", self.kit({**LENOVO, "product_name": "OTHER"}, PURWA))
        # A chosen profile that names no hardware, on a machine that another profile does name.
        self.assertIn("it is a Lenovo", self.kit({**LENOVO, "model": snapkit.profile(HP)["model"]}, HP, "drivers"))
        self.assertIn("Restart and choose", self.kit({**LENOVO, "model": snapkit.profile(HP)["model"]}, PURWA))
        # An x86 PC can only be preparing the kit for another machine.
        self.assertIsNone(self.kit({"product_name": "PC", "board_name": "PC"}, PURWA, machine="x86_64"))

    def test_kit_refuses_drivers_from_another_machine(self):
        drivers = self.tmp / "drivers"
        drivers.mkdir()
        for board, stopped in (("3796", False), ("OTHER", True)):
            (drivers / "device.json").write_text(json.dumps({**LENOVO, "board_name": board}), encoding="utf-8-sig")
            self.assertEqual("from another machine" in (self.kit(LENOVO, PURWA, str(drivers)) or ""), stopped)

    def script(self, name, files, release="", patch=()):
        """Run a target script against a pretend machine. files maps an absolute path to its contents."""
        root, text = self.tmp / "root", (snapkit.ROOT / "target" / name).read_text()
        shutil.rmtree(root, ignore_errors=True)
        for path, content in files.items():
            target = root / path.lstrip("/")
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(content if isinstance(content, bytes) else content.encode())
        for folder in ("/proc/device-tree", "/sys/class/dmi", "/boot/snapkit", "/etc/snapkit"):
            text = text.replace(folder, f"{root}{folder}")
        for old, new in patch:
            self.assertIn(old, text)
            text = text.replace(old, new)
        (root / "bin").mkdir(parents=True, exist_ok=True)
        (root / "bin/uname").write_text(f'#!/bin/sh\ncase $1 in -r) echo {release};; -s) echo Linux;; -m) echo aarch64;; esac\n')
        (root / "bin/uname").chmod(0o755)
        (root / "kit").mkdir(exist_ok=True)
        (root / "kit" / name).write_text(text)
        return subprocess.run(["bash", str(root / "kit" / name), *(["--machine"] if name == "prepare.sh" else [])],
                              capture_output=True, text=True, env={**os.environ, "PATH": f"{root}/bin:{os.environ['PATH']}"})

    def test_prepare_refuses_another_machine_before_the_installer(self):
        def run(profile, info):
            kit = self.tmp / "made"
            shutil.rmtree(kit, ignore_errors=True)
            kit.mkdir()
            with mock.patch.object(snapkit, "fetch", lambda item: DTB), mock.patch.object(snapkit, "check_firmware", lambda *a: []):
                snapkit.make_kit(kit / "k", snapkit.profile(profile), None, [], FIRMWARE)
            return self.script("prepare.sh", {
                "/kit/profile.env": (kit / "k/profile.env").read_text(), "/kit/SHA256SUMS": "",
                "/proc/device-tree/model": info["model"] + "\0", "/sys/class/dmi/id/product_name": info["product_name"] + "\n",
                "/sys/class/dmi/id/board_name": info["board_name"] + "\n"},
                patch=[("$EUID == 0", "0 == 0"), ("sha256sum --quiet -c SHA256SUMS", "true")])
        good = run(PURWA, LENOVO)
        self.assertEqual((good.returncode, good.stderr), (0, ""))
        for profile, info, reason in (
                (PURWA, {**LENOVO, "board_name": "OTHER"}, "The board is not 3796"),
                (PURWA, {**LENOVO, "product_name": "OTHER"}, "This is not a 91B6001CUK"),
                (PURWA, {**LENOVO, "board_name": ""}, "It says: nothing"),
                (HP, {**LENOVO, "model": snapkit.profile(HP)["model"]}, "but this is a 91B6001CUK"),
                (HP, LENOVO, "Boot the menu entry")):
            result = run(profile, info)
            self.assertEqual(result.returncode, 1, reason)
            self.assertIn(reason, result.stderr)
        self.assertEqual(run(HP, {"model": snapkit.profile(HP)["model"], "product_name": "HP", "board_name": "1"}).returncode, 0)

    def test_check_accepts_only_validated_kernel_and_tree_pairs(self):
        standard = snapkit.downloads()["kernel"]["release"]
        usb4_dtb = "purwa-lenovo-ideacentre-mini-01q8x10-usb4.dtb"
        known_sum = snapkit.digest(DTB)

        def run(release, usb4, model=LENOVO["model"], profile_model=LENOVO["model"], stored=None, old=False):
            env = f"KERNEL_RELEASE={standard}\nMODEL='{profile_model}'\nDTB={DTB.name}\n" + ("" if old else f"DTB_SHA256={known_sum}\n")
            files = {"/etc/snapkit/profile.env": env, "/proc/device-tree/model": model + "\0"}
            if usb4:
                files["/proc/device-tree/soc@0/usb4@15600000/compatible"] = "qcom,x1e80100-usb4\0"
            files[f"/boot/snapkit/{standard}/{DTB.name}"] = stored or DTB.read_bytes()
            files[f"/boot/snapkit/{USB4}/{usb4_dtb}"] = stored or b"usb4 tree"
            # The 160 KB USB4 tree is in the kernel archive, not here, so a stand-in and its checksum are used.
            result = self.script("check.sh", files, release, [
                (snapkit.downloads()["usb4_kernel"]["dtb_sha256"], hashlib.sha256(b"usb4 tree").hexdigest())])
            return [line.split()[0] for line in result.stdout.splitlines() if " kernel " in line or "device tree" in line]

        self.assertEqual(run(standard, False), ["ok", "ok"])
        self.assertEqual(run(USB4, True), ["ok", "ok"])
        self.assertEqual(run(USB4, True, old=True), ["ok", "ok"])  # a profile stored by an earlier version
        self.assertEqual(run(standard, True), ["ok", "FAIL"])
        self.assertEqual(run(USB4, False), ["ok", "FAIL"])
        self.assertEqual(run("7.0.0-generic", False), ["FAIL", "FAIL"])
        self.assertEqual(run("7.3.7-omarchy-usb4", True), ["FAIL", "FAIL"])
        self.assertEqual(run(USB4, True, model="Other"), ["ok", "FAIL"])
        self.assertEqual(run(USB4, True, model="Other", profile_model="Other"), ["FAIL", "FAIL"])
        self.assertEqual(run(USB4, True, stored=b"changed"), ["ok", "FAIL"])
        self.assertEqual(run(standard, False, stored=b"changed"), ["ok", "FAIL"])

    def test_usb4_pair_is_the_same_everywhere(self):
        item = snapkit.downloads()["usb4_kernel"]
        check, install = ((snapkit.ROOT / f).read_text() for f in ("target/check.sh", "usb4/install.sh"))
        for text in (check, install):
            for value in (item["release"], item["dtb"], snapkit.profile(PURWA)["model"]):
                self.assertIn(value, text)
        self.assertIn(item["dtb_sha256"], check)
        # The check tells the trees apart by this node, so no standard tree may have it.
        for tree in (snapkit.ROOT / "device-tree").glob("*.dtb"):
            self.assertFalse([k for k in snapkit.dt_properties(tree.read_bytes()) if "/soc@0/usb4@15600000" in k], tree.name)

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
