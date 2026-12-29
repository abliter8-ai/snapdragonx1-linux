#!/usr/bin/env python3
"""Prepare Ubuntu installers for Snapdragon X machines. Python 3.11+, standard library only.

  devices    list the device profiles
  probe      identify this machine (Linux) and match it to a profile
  fetch      download and check the files a profile needs
  capture    pick the firmware a device tree asks for out of a Windows driver folder
  kit        prepare the setup kit inside the live Ubuntu session (no second computer needed)
  build      make an installer image that already holds the kit
  write-usb  write an image to a USB stick, then read all of it back
  verify     check the repository's own files, or a finished image
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import urllib.request

ROOT = Path(__file__).resolve().parent
CACHE = Path(os.environ.get("SNAPKIT_CACHE", ROOT / "downloads"))
BLOCK = 8 * 1024 * 1024
# Not named in the device tree, but part of the same driver packages: the DSP service maps, and the
# GPU firmware for the X1E/X1P die, which a Purwa machine carries beside its own.
COMPANIONS = ("adspr.jsn", "adsps.jsn", "adspua.jsn", "battmgr.jsn", "cdspr.jsn", "qcdxkmsuc8380.mbn")


def stop(message):
    raise SystemExit(f"STOP: {message}")


def digest(path, algorithm="sha256", limit=None):
    result, left = hashlib.new(algorithm), limit
    with open(path, "rb", buffering=0) as stream:
        while left is None or left > 0:
            block = stream.read(BLOCK if left is None else min(BLOCK, left))
            if not block:
                break
            result.update(block)
            left = None if left is None else left - len(block)
    if left:
        stop(f"{path} is {left} bytes shorter than expected")
    return result.hexdigest()


def load(path):
    return json.loads(Path(path).read_text())


def profile(name):
    path = ROOT / "profiles" / f"{name}.json"
    if not path.is_file():
        stop(f"No profile named {name}. Run: python3 snapkit.py devices")
    return {"id": name, **load(path)}


def profiles():
    return [profile(p.stem) for p in sorted((ROOT / "profiles").glob("*.json"))]


DMI = {"product_name": "product name", "board_name": "board name"}


def known(info, field):
    return (info.get(field) or "").strip()


def is_machine(device, info):
    """True if info has the names recorded for device, and its processor where two models share the names."""
    return (bool(device.get("dmi")) and all(known(info, k) == v for k, v in device["dmi"].items())
            and device.get("processor", "") in known(info, "processor"))


def hardware_conflict(device, info):
    """Say why the hardware identity in info rules out device, or return None. An unreadable name rules out nothing."""
    for field, wanted in device.get("dmi", {}).items():
        found = known(info, field)
        if found and found != wanted:
            return f"its {DMI[field]} is {found}, not {wanted}"
    processor = known(info, "processor")
    if processor and device.get("processor", "") not in processor:
        return f"its processor is {processor}, not {device['processor']}"
    if not device.get("dmi"):
        other = next((d for d in profiles() if is_machine(d, info)), None)
        if other:
            return f"it is a {other['name']}"
    return None


def dt_properties(data):
    """Flattened device tree -> {"/node/property": bytes}."""
    if len(data) < 40 or data[:4] != b"\xd0\x0d\xfe\xed":
        stop("Not a device tree file")
    _, total, start, strings, _, _, _, _, _, size = struct.unpack_from(">10I", data)
    if total > len(data):
        stop("Device tree is truncated")
    offset, stack, properties = start, [], {}
    while offset < start + size:
        token = struct.unpack_from(">I", data, offset)[0]
        offset += 4
        if token == 1:
            end = data.index(0, offset)
            stack.append(data[offset:end].decode())
            offset = (end + 4) & ~3
        elif token == 2:
            stack.pop()
        elif token == 3:
            length, name = struct.unpack_from(">II", data, offset)
            offset += 8
            end = data.index(0, strings + name)
            properties["/".join(stack) + "/" + data[strings + name:end].decode()] = data[offset:offset + length]
            offset = (offset + length + 3) & ~3
        elif token == 9:
            return properties
        elif token != 4:
            stop(f"Invalid device tree token {token}")
    stop("Device tree has no end marker")


def dt_strings(value):
    return value.rstrip(b"\0").decode().split("\0")


def firmware_names(dtb):
    """Firmware paths the kernel will request under /lib/firmware."""
    names = {n for k, v in dt_properties(Path(dtb).read_bytes()).items()
             if k.endswith("/firmware-name") for n in dt_strings(v) if n}
    return sorted(names)


# --- fetch ---------------------------------------------------------------------------------------

def fetch(item):
    """Return a checked local copy of one downloads.json entry."""
    path = CACHE / item["name"]
    if path.is_file() and path.stat().st_size == item["size"] and digest(path) == item["sha256"]:
        return path
    CACHE.mkdir(parents=True, exist_ok=True)
    part = path.with_name(path.name + ".part")
    have = part.stat().st_size if part.exists() else 0
    if have >= item["size"]:
        part.unlink()
        have = 0
    request = urllib.request.Request(item["url"], headers={"User-Agent": "snapkit"})
    if have:
        request.add_header("Range", f"bytes={have}-")
    print(f"Downloading {item['name']} ({item['size'] / 1e6:,.0f} MB)", flush=True)
    with urllib.request.urlopen(request, timeout=60) as source:
        resumed = have and source.status == 206
        with open(part, "ab" if resumed else "wb") as out:
            shutil.copyfileobj(source, out, BLOCK)
    if part.stat().st_size != item["size"] or digest(part) != item["sha256"]:
        stop(f"{item['name']} does not match its recorded checksum. Kept as {part} for inspection")
    part.replace(path)
    return path


def downloads():
    return load(ROOT / "downloads.json")


# --- capture -------------------------------------------------------------------------------------

def in_use(versions):
    """Drop the NPU firmware of the older Qualcomm package when the package that replaced it is there too.

    Windows starts the NPU from qcnspmcdm_ext_cdsp, and can keep an old qcsubsys_ext_cdsp for other devices.
    """
    def package(path):
        return path.parent.name.lower()
    newer = {v: p for v, p in versions.items() if any(package(f).startswith("qcnspmcdm_ext_cdsp") for f in p)}
    older = [v for v, p in versions.items() if all(package(f).startswith("qcsubsys_ext_cdsp") for f in p)]
    return newer if len(newer) == 1 and len(newer) + len(older) == len(versions) else versions


def capture(source, dtb, out):
    """Copy the firmware named by dtb, plus its companions, from a Windows driver folder."""
    source, out = Path(source), Path(out)
    names = firmware_names(dtb)
    if not names:
        stop("The device tree names no firmware")
    folders = [str(Path(n).parent) for n in names if n.endswith(".mbn")]
    board = max(set(folders), key=folders.count)
    if out.exists() and any(out.iterdir()):
        stop(f"{out} is not empty")
    index = {}
    for path in source.rglob("*"):
        if path.is_file():
            index.setdefault(path.name.lower(), []).append(path)
    wanted = dict.fromkeys(names, True)
    wanted.update({f"{board}/{n}": False for n in COMPANIONS if f"{board}/{n}" not in wanted})
    files, missing, conflicts = [], [], []
    for name, required in wanted.items():
        file = Path(name).name.lower()
        # Some device trees say adsp_dtb.mbn for the file that Windows calls adsp_dtbs.elf.
        found = index.get(file) or index.get(file.replace("_dtb.mbn", "_dtbs.elf"), [])
        if not found:
            (missing.append(name) if required else None)
            continue
        versions = {}
        for path in found:
            versions.setdefault(digest(path), []).append(path)
        versions = in_use(versions)
        if len(versions) > 1:
            conflicts.append((name, versions))
            continue
        value, paths = next(iter(versions.items()))
        target = out / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(paths[0], target)
        files.append({"path": name, "size": target.stat().st_size, "sha256": value})
    for name, versions in conflicts:
        print(f"More than one version of {name}:")
        for value, paths in versions.items():
            print(f"  {value[:16]}  {paths[0].relative_to(source)}")
    if missing or conflicts:
        for name in missing:
            print(f"Missing: {name}")
        stop("Capture is incomplete. For several versions, point --from at the driver package in use")
    (out / "firmware.json").write_text(json.dumps({"files": sorted(files, key=lambda f: f["path"])}, indent=2) + "\n")
    print(f"Captured {len(files)} firmware files in {out}")
    return files


def check_firmware(folder, dtb):
    folder = Path(folder)
    if not (folder / "firmware.json").is_file():
        stop(f"No firmware.json in {folder}. Run capture first")
    entries = load(folder / "firmware.json")["files"]
    for entry in entries:
        path = folder / entry["path"]
        if not path.is_file() or path.stat().st_size != entry["size"] or digest(path) != entry["sha256"]:
            stop(f"Firmware file is missing or changed: {entry['path']}")
    absent = set(firmware_names(dtb)) - {e["path"] for e in entries}
    if absent:
        stop("The device tree needs firmware that is not in the folder: " + ", ".join(sorted(absent)))
    return entries


# --- build ---------------------------------------------------------------------------------------

def xorriso(*args, log=None):
    if not shutil.which("xorriso"):
        stop("xorriso is not installed (macOS: brew install xorriso, Ubuntu: apt install xorriso)")
    result = subprocess.run(["xorriso", *map(str, args)], capture_output=True, text=True)
    if log:
        Path(log).write_text(result.stderr + result.stdout)
    if result.returncode:
        stop("xorriso failed:\n" + "\n".join(result.stderr.splitlines()[-8:]))


def extract(iso, pairs):
    args = ["-osirrox", "on", "-indev", iso]
    for inside, outside in pairs:
        args += ["-extract", inside, outside]
    xorriso(*args)


def check_choices(args, device):
    """Return the public keys, after refusing an untested device, a bad hostname or a bad key."""
    if device["status"] != "tested" and not args.untested:
        stop(f"{device['name']} has never been installed with this kit. Add --untested to continue")
    if args.hostname and not re.fullmatch(r"[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?", args.hostname):
        stop("Hostname must use lower-case letters, digits and hyphens")
    if not args.ssh_key:
        return []
    keys = [l.strip() for l in Path(args.ssh_key).read_text().splitlines() if l.strip() and l[0] != "#"]
    if not keys or not all(re.match(r"(ssh-(ed25519|rsa)|ecdsa-sha2-\S+|sk-\S+) [A-Za-z0-9+/=]+", k) for k in keys):
        stop("--ssh-key must be a public key file, such as ~/.ssh/id_ed25519.pub")
    return keys


def make_kit(kit, device, hostname, keys, source):
    """Fill the empty folder kit with everything prepare.sh needs."""
    (kit / "kernel").mkdir(parents=True)
    dtb = kit / device["dtb"]
    shutil.copyfile(ROOT / "device-tree" / device["dtb"], dtb)
    if device.get("dtb_sha256") and digest(dtb) != device["dtb_sha256"]:
        stop("The device tree is not the tested one")
    for entry in check_firmware(source, dtb) + [{"path": "firmware.json"}]:
        target = kit / "firmware" / entry["path"]
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / entry["path"], target)
    kernel = downloads()["kernel"]
    for item in kernel["packages"]:
        shutil.copyfile(fetch(item), kit / "kernel" / item["name"])
    for name in ("live-ssh.sh", "prepare.sh", "check.sh", "firmware-hook"):
        shutil.copy(ROOT / "target" / name, kit / name)
    (kit / "authorized_keys").write_text("".join(k + "\n" for k in keys))
    dmi = device.get("dmi", {})
    # A profile without names of its own can still be ruled out: the machine may be one that another profile names.
    others = [] if dmi else [f"{d['dmi']['product_name']}|{d['dmi']['board_name']}" for d in profiles() if d.get("dmi")]
    settings = {
        "PROFILE": device["id"], "STATUS": device["status"], "DEVICE_NAME": device["name"], "MODEL": device["model"],
        "DMI_PRODUCT": dmi.get("product_name", ""), "DMI_BOARD": dmi.get("board_name", ""),
        "OTHER_MACHINES": "\n".join(others), "DTB_SHA256": digest(dtb),
        "TARGET_HOSTNAME": hostname or "", "DTB": device["dtb"], "BOOT_ARGS": device["boot_args"],
        "KERNEL_RELEASE": kernel["release"], "KERNEL_VERSION": kernel["version"]}
    (kit / "profile.env").write_text("".join(f"{k}={shlex.quote(v)}\n" for k, v in settings.items()))
    sums = "".join(f"{digest(p)}  {p.relative_to(kit)}\n" for p in sorted(kit.rglob("*")) if p.is_file())
    (kit / "SHA256SUMS").write_text(sums)


def check_machine(device, info):
    """Stop if this machine is not the one that device describes. prepare.sh --machine makes the same checks."""
    reason = hardware_conflict(device, info)
    if reason:
        stop(f"This machine is not a {device['name']}: {reason}. Do not install with this profile")
    model = known(info, "model")
    if model and model != device["model"]:
        stop(f"Ubuntu was started with the device tree for {model}. Restart and choose: {device['boot_entry']}")
    if not model or not all(known(info, k) for k in device.get("dmi", {})):
        print("Note: this machine does not report its full identity, so the profile is not confirmed")


def boot_guard(device):
    """GRUB code that shows the image's menu only if the firmware does not name a different machine."""
    def test(variable, value):
        pattern = value.replace(".", r"\.")
        return f"regexp '^{pattern} *$' \"${variable}\""
    for d in profiles():
        for value in d.get("dmi", {}).values():
            if not re.fullmatch(r"[A-Za-z0-9 .,_-]+", value):
                stop(f"{d['id']}: the name {value} cannot be used in the boot menu")
    lines = ["# Added by snapkit: refuse a machine that this stick is not for, before Ubuntu starts.",
             "smbios --type 1 --get-string 5 --set snapkit_product", "smbios --type 2 --get-string 5 --set snapkit_board",
             'set snapkit_wrong=""']
    if device.get("dmi"):
        for variable, field in (("snapkit_product", "product_name"), ("snapkit_board", "board_name")):
            lines += [f'if regexp "[^ ]" "${variable}"; then',
                      f"  if {test(variable, device['dmi'][field])}; then true; else set snapkit_wrong=1; fi", "fi"]
    else:
        for d in profiles():
            if d.get("dmi"):
                lines += [f"if {test('snapkit_product', d['dmi']['product_name'])}; then",
                          f"  if {test('snapkit_board', d['dmi']['board_name'])}; then set snapkit_wrong=1; fi", "fi"]
    name = re.sub(r"[^A-Za-z0-9 ._()-]", "", device["name"])
    return "\n".join(lines + [
        'if [ -n "$snapkit_wrong" ]; then', "  set timeout=-1",
        f'  menuentry "STOP: this stick is only for {name}" {{', "    true", "  }",
        '  menuentry "This machine: $snapkit_product, board $snapkit_board" {', "    true", "  }",
        '  menuentry "Restart" {', "    reboot", "  }",
        '  menuentry "UEFI Firmware Settings" {', "    fwsetup", "  }",
        "else", "  source /boot/grub/snapkit-menu.cfg", "fi"]) + "\n"


def kit_command(args):
    if args.profile:
        device = profile(args.profile)
        # On a Mac or an x86 PC the kit can only be for another machine. prepare.sh checks that one.
        info = this_machine() if sys.platform.startswith("linux") and platform.machine() == "aarch64" else None
    else:
        info = this_machine()
        device = match_profile(info)
        if not device:
            stop("No profile matches this machine. See docs/add-a-device.md, or give --profile")
        print(f"This machine: {device['name']}")
    if info is not None:
        check_machine(device, info)
    if args.source and (Path(args.source) / "device.json").is_file():
        reason = hardware_conflict(device, read_json(Path(args.source) / "device.json"))
        if reason:
            stop(f"The drivers in {args.source} are from another machine than {device['name']}: {reason}")
    keys, out = check_choices(args, device), Path(args.out)
    if out.exists():
        stop(f"{out} already exists")
    source = ROOT / "firmware" / device["id"]
    with tempfile.TemporaryDirectory(prefix="snapkit-") as scratch:
        if args.source:
            source = Path(scratch) / "firmware"
            capture(args.source, ROOT / "device-tree" / device["dtb"], source)
        elif not source.is_dir():
            stop(f"The firmware for {device['name']} is not in this repository. Give the folder from capture.ps1 with --from")
        kit = Path(scratch) / "kit"
        make_kit(kit, device, args.hostname, keys, source)
        shutil.copytree(kit, out)
    print(f"Ready: {out}\nBefore you install Ubuntu: sudo bash {out}/prepare.sh --machine\nAfter the Ubuntu installer finishes: sudo bash {out}/prepare.sh --check /target")


def build(args):
    device, items = profile(args.profile), downloads()
    keys = check_choices(args, device)
    out = Path(args.out or f"ubuntu-{args.profile}-{args.hostname}.iso")
    if out.exists():
        stop(f"{out} already exists")
    base = Path(args.iso) if args.iso else fetch(items["base_iso"])
    if digest(base) != items["base_iso"]["sha256"]:
        stop("The base image does not match the checksum in downloads.json")

    with tempfile.TemporaryDirectory(prefix="snapkit-") as scratch:
        scratch = Path(scratch)
        kit, dtb = scratch / "snapkit", scratch / "image.dtb"
        extract(base, [("/md5sum.txt", scratch / "md5.in"), ("/boot/grub/grub.cfg", scratch / "grub.in"),
                       ("/" + device["dtb"], dtb)])
        if digest(dtb) != digest(ROOT / "device-tree" / device["dtb"]):
            stop("The device tree in the base image is not the one in this repository")
        make_kit(kit, device, args.hostname, keys,
                 Path(args.firmware) if args.firmware else ROOT / "firmware" / args.profile)

        menu = (scratch / "grub.in").read_text()
        entry = device["boot_entry"]
        if f'menuentry "{entry}"' not in menu:
            stop(f"The base image has no boot entry named {entry}")
        grub, original = scratch / "grub.cfg", scratch / "snapkit-menu.cfg"
        grub.write_text(boot_guard(device))
        original.write_text(menu + f'\nset default="{entry}"\nset timeout=15\n')
        lines = [l for l in (scratch / "md5.in").read_text().splitlines()
                 if not re.search(r"\s\.?/?(boot/grub/grub\.cfg|md5sum\.txt)$", l)]
        lines.append(f"{digest(grub, 'md5')}  ./boot/grub/grub.cfg")
        lines.append(f"{digest(original, 'md5')}  ./boot/grub/snapkit-menu.cfg")
        lines += [f"{digest(p, 'md5')}  ./snapkit/{p.relative_to(kit)}" for p in sorted(kit.rglob("*")) if p.is_file()]
        (scratch / "md5sum.txt").write_text("\n".join(lines) + "\n")
        part = out.with_name(out.name + ".part")
        part.unlink(missing_ok=True)
        xorriso("-abort_on", "FAILURE", "-indev", base, "-outdev", part, "-boot_image", "any", "replay",
                "-uid", "0", "-gid", "0", "-map", kit, "/snapkit", "-map", grub, "/boot/grub/grub.cfg",
                "-map", original, "/boot/grub/snapkit-menu.cfg",
                "-map", scratch / "md5sum.txt", "/md5sum.txt", "-commit", "-end")
        part.replace(out)
    verify_image(out)
    value = digest(out)
    Path(str(out) + ".sha256").write_text(f"{value}  {out.name}\n")
    print(f"Built {out} ({out.stat().st_size / 1e9:.1f} GB)\nsha256 {value}")


def verify_image(iso):
    with tempfile.TemporaryDirectory(prefix="snapkit-") as scratch:
        kit = Path(scratch) / "snapkit"
        extract(iso, [("/snapkit", kit)])
        lines = (kit / "SHA256SUMS").read_text().splitlines()
        for line in lines:
            value, name = line.split("  ", 1)
            if digest(kit / name) != value:
                stop(f"Changed inside the image: {name}")
    print(f"Image holds {len(lines)} checked kit files")


# --- write-usb -----------------------------------------------------------------------------------

def usb_disks():
    """Removable USB whole disks: [{device, raw, serial, size, name}]."""
    if sys.platform == "darwin":
        def plist(*command):
            return plistlib.loads(subprocess.check_output(command))

        def walk(node):
            if isinstance(node, dict):
                yield node
                node = node.get("IORegistryEntryChildren", [])
            if isinstance(node, list):
                for child in node:
                    yield from walk(child)
        found = {}
        for parent in walk(plist("/usr/sbin/ioreg", "-a", "-r", "-c", "IOUSBHostDevice", "-l")):
            if not parent.get("USB Serial Number"):
                continue
            for node in walk(parent):
                if node.get("Whole") and node.get("BSD Name"):
                    info = plist("/usr/sbin/diskutil", "info", "-plist", node["BSD Name"])
                    if not info.get("Internal") and info.get("BusProtocol") == "USB":
                        found[node["BSD Name"]] = {
                            "device": "/dev/" + node["BSD Name"], "raw": "/dev/r" + node["BSD Name"],
                            "serial": parent["USB Serial Number"], "size": info["TotalSize"],
                            "name": info.get("MediaName", "")}
        return list(found.values())
    if sys.platform.startswith("linux"):
        table = json.loads(subprocess.check_output(["lsblk", "-J", "-b", "-d", "-o", "PATH,SERIAL,SIZE,MODEL,TRAN,TYPE"]))
        return [{"device": d["path"], "raw": d["path"], "serial": d["serial"], "size": int(d["size"]),
                 "name": d["model"] or ""} for d in table["blockdevices"]
                if d["tran"] == "usb" and d["type"] == "disk" and d["serial"]]
    stop("On Windows use windows\\write-usb.ps1")


def write_and_check(iso, raw):
    """Write iso to raw, flush, read it all back. Returns True only if every byte matches."""
    size, expected = Path(iso).stat().st_size, digest(iso)
    done, last = 0, time.monotonic()
    with open(iso, "rb", buffering=0) as source, open(raw, "r+b", buffering=0) as target:
        while block := source.read(BLOCK):
            view = memoryview(block)
            while view:
                view = view[target.write(view):]
            done += len(block)
            if time.monotonic() - last > 5:
                last = time.monotonic()
                print(f"written {done / size:.0%}", flush=True)
        os.fsync(target.fileno())
    if sys.platform.startswith("linux") and Path(raw).is_block_device():
        # Drop cached pages, so the read comes from the stick.
        subprocess.run(["blockdev", "--flushbufs", raw], check=True)
    print("Reading back", flush=True)
    return digest(raw, limit=size) == expected


def write_usb(args):
    disks = usb_disks()
    if not args.serial:
        for d in disks:
            print(f"{d['device']}  {d['size'] / 1e9:.1f} GB  serial {d['serial']}  {d['name']}")
        stop("Choose the stick with --serial" if disks else "No USB disk found")
    match = [d for d in disks if d["serial"] == args.serial]
    if len(match) != 1:
        stop("That serial number does not identify exactly one USB disk")
    disk, iso = match[0], Path(args.image)
    if disk["size"] < iso.stat().st_size:
        stop("The stick is too small")
    if os.geteuid() != 0:
        stop("Run this command with sudo")
    print(f"This erases {disk['device']}: {disk['name']}, {disk['size'] / 1e9:.1f} GB, serial {disk['serial']}")
    if input("Type the serial number to continue: ").strip() != disk["serial"]:
        stop("Not confirmed. Nothing was written")
    if sys.platform == "darwin":
        subprocess.run(["/usr/sbin/diskutil", "unmountDisk", "force", disk["device"]], check=True)
    else:
        mounts = subprocess.check_output(["lsblk", "-n", "-o", "MOUNTPOINTS", disk["device"]], text=True).split()
        if mounts:
            stop("Unmount the stick first: " + ", ".join(mounts))
    if not write_and_check(iso, disk["raw"]):
        stop("READ-BACK MISMATCH. Do not use this stick")
    print("The stick matches the image")


# --- probe, devices, verify ------------------------------------------------------------------------

def read(path):
    try:
        return Path(path).read_bytes().replace(b"\0", b"\n").decode(errors="replace").strip()
    except OSError:
        return ""


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def match_profile(info):
    """The profile of a machine. The device tree only says which menu entry was started, so it never outranks the hardware."""
    found = next((d for d in profiles() if is_machine(d, info)), None)
    return found or next((d for d in profiles() if d["model"] == known(info, "model") and not hardware_conflict(d, info)), None)


def this_machine():
    if not sys.platform.startswith("linux"):
        stop("Run this on the Snapdragon machine under Linux, or name the profile or device.json")
    dmi = "/sys/class/dmi/id/"
    return {"vendor": read(dmi + "sys_vendor"), "product_name": read(dmi + "product_name"),
            "product_version": read(dmi + "product_version"), "board_name": read(dmi + "board_name"),
            "model": read("/proc/device-tree/model"), "kernel": os.uname().release}


def probe(args):
    info = read_json(args.file) if args.file else this_machine()
    print(json.dumps(info, indent=2))
    found = match_profile(info)
    print(f"Profile: {found['id']} ({found['status']})" if found else
          "No profile matches. See docs/add-a-device.md")
    for device in profiles():
        if not found and device["model"] == known(info, "model"):
            print(f"The device tree is for {device['id']}, but this is another machine: {hardware_conflict(device, info)}")


def verify(args):
    if args.image:
        return verify_image(args.image)
    names = {}
    for device in profiles():
        for field in ("name", "status", "chip", "dtb", "model", "boot_entry", "boot_args"):
            if not device.get(field):
                stop(f"{device['id']}: no {field}")
        if device["dtb"] in names:
            stop(f"{device['id']} and {names[device['dtb']]} use the same device tree")
        names[device["dtb"]] = device["id"]
        folder = ROOT / "firmware" / device["id"]
        if folder.is_dir():
            entries = check_firmware(folder, ROOT / "device-tree" / device["dtb"])
            print(f"{device['id']}: {len(entries)} firmware files match, and cover the device tree")
    print(f"{len(names)} profiles are complete")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("devices")
    p = commands.add_parser("probe")
    p.add_argument("file", nargs="?", help="device.json from windows/capture.ps1")
    p = commands.add_parser("fetch")
    p.add_argument("group", choices=("kernel", "base_iso", "drivers", "usb4_kernel"))
    p = commands.add_parser("capture")
    p.add_argument("--from", dest="source", required=True, help="Windows DriverStore, or a folder from capture.ps1")
    p.add_argument("--dtb", required=True)
    p.add_argument("--out", required=True)
    p = commands.add_parser("kit")
    p.add_argument("--out", required=True)
    p.add_argument("--profile", help="default: the profile of this machine")
    p.add_argument("--from", dest="source", help="folder from capture.ps1 (default: firmware/<profile>)")
    p.add_argument("--hostname", help="default: the name you gave the Ubuntu installer")
    p.add_argument("--ssh-key", help="public key file allowed to log in (default: password login only)")
    p.add_argument("--untested", action="store_true")
    p = commands.add_parser("build")
    p.add_argument("--profile", required=True)
    p.add_argument("--hostname", required=True)
    p.add_argument("--ssh-key", required=True, help="public key file allowed to log in")
    p.add_argument("--iso", help="a base image you already have")
    p.add_argument("--firmware", help="folder made by capture (default: firmware/<profile>)")
    p.add_argument("--out")
    p.add_argument("--untested", action="store_true")
    p = commands.add_parser("write-usb")
    p.add_argument("image")
    p.add_argument("--serial")
    p = commands.add_parser("verify")
    p.add_argument("image", nargs="?")
    args = parser.parse_args()
    if args.command == "devices":
        for d in profiles():
            print(f"{d['status']:9} {d['id']:40} {d['name']}")
    elif args.command == "fetch":
        group = downloads()[args.group]
        for item in group.get("packages", [group]):
            print(fetch(item))
    elif args.command == "capture":
        capture(args.source, args.dtb, args.out)
    else:
        {"probe": probe, "kit": kit_command, "build": build, "write-usb": write_usb, "verify": verify}[args.command](args)


if __name__ == "__main__":
    main()
