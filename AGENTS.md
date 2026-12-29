# Working on snapdragonx1-linux

Goal: get Ubuntu running on a Snapdragon X machine, and record what is true for each model.

## Helping someone install

1. Identify the machine: `python3 snapkit.py probe [device.json]`. Do not guess a profile from a marketing name. Chips differ within one model.
2. Confirm that they have a backup, their BitLocker recovery key and the output of `windows/capture.ps1` before anything erases Windows. `snapkit.py kit` and `prepare.sh --machine` must succeed before the Ubuntu installer runs. If they say it is another machine, stop. Do not edit a profile to get past that.
3. Follow [docs/install.md](docs/install.md) in order. Run `prepare.sh --check` before `--apply`, and `--apply` before the first restart.
4. For `untested` profiles, say so plainly, and test the live session first.

`write-usb`, `write-usb.ps1` and the Ubuntu installer erase disks. Let the person choose and confirm the disk. Never pass a serial number, disk number or device path that they did not confirm.

## Changing the kit

- `snapkit.py` uses the Python standard library only. The scripts in `target/` run on a live USB, so keep their dependencies to what Ubuntu carries.
- Run `python3 -m unittest discover tests`, `python3 snapkit.py verify` and `bash -n` on changed scripts.
- `tests/prepare-vm.sh` runs `prepare.sh` on a loop disk in a **disposable** ARM64 container or VM, and checks the result. It does not boot it. Never run it on a machine you care about.
- `tests/boot-guard-vm.sh` starts the boot menu of a built stick in an emulated machine. Run it after a change to `boot_guard`: GRUB's language is not quite shell.
- Keep a kernel and its device tree together. `target/check.sh` names the validated pairs. Add one only after a test on the device. Do not remove `cutmem` or a boot argument without a test on the device.
- Set `status` to `tested` only after a full install and a clean `snapkit-check` on that model.
- Never commit an authentication key, `device.json` with a serial number, or a built image.
- `vendor/thunderbolt-ibverbs` is a git subtree. Change it in [the fork](https://github.com/abliter8-ai/thunderbolt-ibverbs), then `git subtree pull --squash --prefix=vendor/thunderbolt-ibverbs https://github.com/abliter8-ai/thunderbolt-ibverbs.git main`.
