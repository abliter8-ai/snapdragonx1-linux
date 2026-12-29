# Add a device

Linux on Snapdragon X needs four things that match the machine: a **device tree**, which describes the board to the kernel; **firmware** signed for it; a **kernel** that knows both; and **boot arguments**.

## What is already known

The base image carries a device tree for each of the 17 machines in `python3 snapkit.py devices`. Only the Lenovo IdeaCentre Mini X with the X1-26-100 chip has been installed. The others are marked `untested`: their profiles come from the image's own boot menu, and nothing more is claimed.

The kernel in the image also recognises some machines by itself, through the entry *Try or Install Ubuntu*. Try that entry if yours is not listed. [`device-tree/`](../device-tree/README.md) also has files for a Lenovo ThinkBook 16, an Acer Swift 14 AI and a dev kit variant that have no menu entry, so no profile yet. If every entry gives a black screen or a restart, the machine needs a new device tree. That is kernel work, and [jglathe's tree](https://github.com/jglathe/linux_ms_dev_kit) is the place to start.

## Try an untested profile

Start the live session from the plain base image first. It changes nothing on the disk, and shows whether the screen, storage, keyboard and network work. Stop there if they do not.

Then collect the firmware. Run `windows/capture.ps1` on the machine, copy the folder over, and pick the machine's file from [`device-tree/`](../device-tree/README.md):

```sh
python3 snapkit.py capture --from snapdragon-capture \
  --dtb device-tree/x1p42100-hp-omnibook-x14.dtb --out my-firmware
```

`capture` reads which files the device tree asks for and copies exactly those. If the folder holds two different versions of a file, it stops and names both. Point `--from` at the driver package that Device Manager shows as in use.

```sh
python3 snapkit.py build --profile hp-omnibook-x14-fe1 --untested \
  --firmware my-firmware --hostname my-laptop --ssh-key ~/.ssh/id_ed25519.pub
```

## Share the result

Open an issue or pull request with `device.json`, the output of `snapkit-check`, and what does not work. A profile becomes `tested` after a full install and a clean `snapkit-check` on real hardware.

## Profile fields

| Field | Meaning |
| --- | --- |
| `dtb`, `boot_entry` | Device tree and menu entry in the base image |
| `model` | The name inside the device tree |
| `boot_args` | Kernel arguments, as the image uses them |
| `status` | `tested` or `untested` |
| `dmi` | Product and board names. `prepare.sh` refuses any other machine |
| `dtb_sha256` | The device tree that was tested |
