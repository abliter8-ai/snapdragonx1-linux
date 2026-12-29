# Install Ubuntu, step by step

You need the Snapdragon machine with a screen and keyboard, a second computer (macOS or Linux), a USB stick of 16 GB or more, and a network cable or Wi-Fi.

**This replaces Windows.** Dual boot is untested. Make a full backup first, and save your BitLocker recovery key.

## 1. Identify the machine and save its drivers

On the Snapdragon machine, open PowerShell as administrator:

```powershell
powershell -ExecutionPolicy Bypass -File capture.ps1 -Out D:\snapdragon-capture
```

Copy the folder to the second computer, then:

```sh
python3 snapkit.py probe snapdragon-capture/device.json
```

It prints the matching profile. For the Lenovo IdeaCentre Mini X with the X1-26-100 chip, the firmware is already in this repository. For any other machine read [Add a device](add-a-device.md) before you continue.

**Do this before you erase Windows.** The firmware is signed for the machine and is awkward to find afterwards.

## 2. Build the installer

Install `xorriso` (`brew install xorriso` or `apt install xorriso`). Then:

```sh
python3 snapkit.py build --profile lenovo-ideacentre-mini-x-purwa \
  --hostname my-snapdragon --ssh-key ~/.ssh/id_ed25519.pub
```

This downloads the base image (5.2 GB) and kernel (308 MB), checks both, and adds the kit. The image holds your public key and hostname. It holds no password and nothing that expires.

## 3. Write the USB stick

```sh
sudo python3 snapkit.py write-usb ubuntu-lenovo-ideacentre-mini-x-purwa-my-snapdragon.iso
```

Without `--serial` it lists the USB disks. Run it again with the serial number of yours. It writes the stick, then reads every byte back.

The read-back matters. balenaEtcher told us "Flash Completed!" on a stick whose last gigabyte had never been written, and the machine started Windows instead. On Windows, use Rufus in DD mode.

## 4. Firmware settings

F2, F12 and Delete did nothing at power-on on our Lenovo machines. Open the settings from Windows:

```
shutdown /r /fw /t 0
```

Turn **Secure Boot off** (the kernel is unsigned) and put USB first in the boot order.

## 5. Start from the stick

Choose the menu entry for your machine. The kit selects it by default. Choose **Try Ubuntu** and connect to a network.

Optional, but easier than typing at the machine: open a terminal and start SSH.

```sh
sudo bash /cdrom/snapkit/live-ssh.sh
```

It prints the address. SSH runs from memory with your key only, and stops at the restart.

## 6. Run the Ubuntu installer

- Erase the disk and use a plain **ext4** root. Encryption, LVM and Btrfs are not supported here.
- Create your login account.
- **Do not restart at the end.** Close the installer and stay in the live session. The installed system cannot start yet: it has no device tree.

## 7. Prepare the installed system

```sh
sudo bash /cdrom/snapkit/prepare.sh --check /target
sudo bash /cdrom/snapkit/prepare.sh --apply /target --headless --tailscale
```

`--check` changes nothing. `--apply` adds the kernel, device tree, firmware and a pinned boot entry, then SSH. `--headless` boots to a console and turns sleep off. `--tailscale` installs Tailscale. Leave out either one if you do not want it.

If `/target` is not mounted, mount the root partition there and the EFI partition at `/target/boot/efi`.

## 8. Restart and check

```sh
sudo umount -R /target
sudo systemctl reboot
```

Remove the stick when asked. Then, on the new system:

```sh
sudo snapkit-check
```

Every line should start with `ok`. If you used `--tailscale`, run `sudo tailscale up` to join your network.

Next: [the NPU](npu.md) · [USB4 links and RDMA](usb4.md) · [Troubleshooting](troubleshooting.md)
