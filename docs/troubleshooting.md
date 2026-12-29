# Troubleshooting

| What you see | Cause | What to do |
| --- | --- | --- |
| Windows starts, not the stick | The stick is incomplete, or USB is not first in the boot order | Write it with `write-usb.ps1` (Windows) or `snapkit.py write-usb`, which read it back |
| F2, F12 and Delete do nothing | Seen on the Lenovo mini | `shutdown /r /fw /t 0` in Windows, or `systemctl reboot --firmware-setup` in Linux |
| Black screen or instant restart after the menu | Wrong menu entry, so the wrong device tree | Choose the entry for the exact machine and chip |
| The first restart after installing fails | `prepare.sh` was not run | Start the stick again, mount the system at `/target`, run `prepare.sh --apply /target` |
| `STOP: This machine is not a …`, or `STOP: this stick is only for …` | The product or board name belongs to another machine | Do not install. Run `python3 snapkit.py probe` and [choose or add the right profile](add-a-device.md) |
| `STOP: Ubuntu was started with the device tree for …` | Another machine's menu entry | Restart and choose the entry that the message names |
| `snapkit-check` fails on `kernel` or `device tree` | The kernel is not a validated one, or runs with the other kernel's device tree | Start the pinned entry. If you run the [USB4 kernel](usb4.md) and installed before 29 December 2026, update the check as described there |
| `STOP: The kernel is unsigned` | Secure Boot is on | Turn it off in the firmware settings |
| `STOP: Use a plain ext4 partition` | Encryption, LVM or Btrfs | Install again on plain ext4 |
| No GPU or DSP after the first boot | Firmware missing from the initramfs | `sudo lsinitramfs /boot/initrd.img-$(uname -r) \| grep updates/qcom` |
| `failed to open session … 0x80000580` | The NPU's support libraries are missing | Install them: [NPU](npu.md) |
| Every `apt` run ends with errors for `flash-kernel` and `dracut` | A kernel was installed by hand, so no package owns it | `echo none \| sudo tee /etc/flash-kernel/machine`, then `sudo dpkg --configure -a`. `prepare.sh` sets this for you |
| No sound | No sound card is detected on the tested machine | Known gap |

## Why the boot entry looks the way it does

- **`cutmem 0x8800000000 0x8fffffffff`** works around a Snapdragon X firmware bug by hiding a memory range from Linux. GRUB refuses the command in lockdown mode, another reason to turn Secure Boot off.
- **`clk_ignore_unused pd_ignore_unused regulator_ignore_unused`** stop the kernel from switching off clocks and power that it does not know are in use.
- **`efi=noruntime`** stops Linux from calling the machine's firmware after start-up. Tools that change boot variables, such as `efibootmgr`, therefore do not work.
- **`stubble.dtb_override=false`** keeps the device tree from the boot entry, not one built into the kernel.

These arguments come from the base image. We have not tested which of them each machine can do without.

Keep a kernel and its device tree together. The entry is pinned, so an Ubuntu update can install a new kernel but will not start it.

## A package step fails in `--apply`

The Ubuntu installer may already have updated packages from the network. An earlier version of this kit carried a fixed set of packages and failed on that. `prepare.sh` now installs from the Ubuntu archive, so it needs a network connection. You can run `--apply` again after a failure.
