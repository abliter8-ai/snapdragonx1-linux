# Add a device

Linux on Snapdragon X needs four things that match the machine: a **device tree**, which describes the board to the kernel; **firmware** signed for it; a **kernel** that knows both; and **boot arguments**.

## What is already known

The base image carries a device tree for each of the 17 machines in `python3 snapkit.py devices`. Only the Lenovo IdeaCentre Mini X with the X1-26-100 chip has been installed. The others are marked `untested`: their profiles come from the image's own boot menu, and nothing more is claimed.

The kernel in the image also recognises some machines by itself, through the entry *Try or Install Ubuntu*. Try that entry if yours is not listed. [`device-tree/`](../device-tree/README.md) also has files for a Lenovo ThinkBook 16, an Acer Swift 14 AI and a dev kit variant that have no menu entry, so no profile yet. If every entry gives a black screen or a restart, the machine needs a new device tree. That is kernel work, and [jglathe's tree](https://github.com/jglathe/linux_ms_dev_kit) is the place to start.

## Try an untested profile

Follow [the install guide](install.md), with three differences:

1. **In Windows, `capture.ps1` is essential.** Keep its folder on a second USB stick or in cloud storage. The Ubuntu stick is erased when it is written, and the internal disk is erased later.
2. **In the live session, look around before you install.** It changes nothing on the disk, and shows whether the screen, storage, keyboard and network work. Stop there if they do not.
3. **Prepare the kit with your drivers:**

```sh
python3 snapkit.py kit --out ~/kit --untested --from /media/ubuntu/YOUR-DRIVE/snapdragon-capture
```

The tool reads which firmware files the device tree asks for and copies exactly those. If one is missing, it stops and names it. Some device trees use another name for a file (`adsp_dtb.mbn` is `adsp_dtbs.elf` in Windows), and Windows can keep the NPU firmware of an older package. The tool handles both. If the folder still holds two different versions of a file, it names both: point `--from` at the driver package that Device Manager showed as in use. Either way, Windows is still there.

If the tool does not recognise the machine, add `--profile` with a name from `python3 snapkit.py devices`. This does not override the hardware check: the tool still refuses if the product or board name contradicts the profile. If you are sure that your machine is the same board under another product name, add a profile for it with its own `dmi` names.

**Surface Pro 11:** the LCD and OLED models report the same names. In Windows the tool tells them apart by processor, but Linux does not report it, so start the menu entry for your own model: X1P-64-100 LCD or X1E-80-100 OLED.

## Share the result

Open an issue or pull request with `device.json`, the output of `snapkit-check`, and what does not work. A profile becomes `tested` after a full install and a clean `snapkit-check` on real hardware.

## Profile fields

| Field | Meaning |
| --- | --- |
| `dtb`, `boot_entry` | Device tree and menu entry in the base image |
| `model` | The name inside the device tree |
| `boot_args` | Kernel arguments, as the image uses them |
| `status` | `tested` or `untested` |
| `dmi` | Product and board names. The kit, a prebuilt stick and `prepare.sh` refuse any other machine. A device tree name never outranks them |
| `processor` | Only where two models share the same names: the part of the Windows processor name that tells them apart, such as `X1P64100` |
| `dtb_sha256` | The device tree that was tested |
