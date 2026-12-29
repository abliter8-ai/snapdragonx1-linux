# Install Ubuntu, step by step

**You need** the Snapdragon computer with a screen and keyboard, a USB stick of 16 GB or more, and a network connection. You do not need a second computer.

If your machine is not the tested Lenovo mini, you also need a **second USB stick** or cloud storage for its drivers. Read [Add a device](add-a-device.md) first.

**This replaces Windows and erases the disk.** Dual boot is untested.

| Part | Where you are |
| --- | --- |
| 1 to 4 | Windows, on the Snapdragon computer |
| 5 to 8 | Ubuntu, started from the USB stick |
| 9 | The finished Ubuntu system |

## In Windows

### 1. Back up

Copy everything you want to keep to another drive. Save your BitLocker recovery key from your Microsoft account.

### 2. Get this project and save the drivers

Right-click Start and open **Terminal (Admin)**. The prompt must start with `PS`. If it does not, type `powershell` and press Enter first. Then:

```powershell
cd $HOME\Downloads
curl.exe -L -o snapkit.zip https://github.com/abliter8-ai/snapdragonx1-linux/archive/refs/heads/main.zip
Expand-Archive snapkit.zip .
cd snapdragonx1-linux-main
powershell -ExecutionPolicy Bypass -File windows\capture.ps1 -Out D:\snapdragon-capture
```

Change `D:` to a drive that is **neither** the internal disk **nor** the stick for Ubuntu.

The drivers contain firmware that Linux needs and that is hard to find once Windows is gone. For the tested Lenovo mini the firmware is already in this project, so this copy is only a precaution. **For any other machine it is essential.**

### 3. Make the USB stick

```powershell
powershell -ExecutionPolicy Bypass -File windows\write-usb.ps1
```

This lists your USB sticks. Run it again with the number of the right one:

```powershell
powershell -ExecutionPolicy Bypass -File windows\write-usb.ps1 -DiskNumber 2
```

It downloads Ubuntu (5.2 GB), checks it, **erases the stick**, writes it, and reads every byte back. Wait for `The stick matches the image`. If Windows offers to format the stick, choose Cancel.

The read-back matters. balenaEtcher told us "Flash Completed!" on a stick whose last gigabyte had never been written.

### 4. Change the firmware settings

Leave the Ubuntu stick in. From the same window:

```powershell
shutdown /r /fw /t 0
```

The computer restarts into its settings. Turn **Secure Boot off** and put USB first in the boot order. Use this command even if you know the usual keys: F2, F12 and Delete did nothing at power-on on our Lenovo machines.

## In Ubuntu, from the USB stick

### 5. Start it

In the menu, choose **the entry for your exact machine**. For the tested Lenovo it is *Try or Install Lenovo IdeaCentre Mini X Purwa x126100*; the others are in [this list](../device-tree/README.md). A wrong entry usually gives a black screen: turn the machine off and try again.

Choose **Try Ubuntu** and connect to a network.

### 6. Prepare the kit

Open a terminal:

```sh
curl -L https://github.com/abliter8-ai/snapdragonx1-linux/archive/refs/heads/main.tar.gz | tar -xz
cd snapdragonx1-linux-main
python3 snapkit.py kit --out ~/kit
```

It recognises the machine, then downloads the kernel (307 MB). For a machine other than the tested Lenovo, connect the drive with your saved drivers and add:

```sh
python3 snapkit.py kit --out ~/kit --untested --from /media/ubuntu/YOUR-DRIVE/snapdragon-capture
```

Then check that the kit is for this machine:

```sh
sudo bash ~/kit/prepare.sh --machine
```

**Do both before you install Ubuntu, and do not install if either one stops.** You then find out about a missing firmware file or a wrong profile while Windows is still there. The kit refuses a machine whose product or board name belongs to a different one, even if you name a profile yourself.

### 7. Install Ubuntu

- Erase the disk and use a plain **ext4** root. Encryption, LVM and Btrfs are not supported here.
- Create your login account and choose the computer's name.
- **Do not restart at the end.** Close the installer and stay in the live session. The new system cannot start yet: it has no device tree.

### 8. Finish the new system

```sh
sudo bash ~/kit/prepare.sh --check /target
sudo bash ~/kit/prepare.sh --apply /target
```

`--check` changes nothing. `--apply` adds the kernel, device tree, firmware, a pinned boot entry and SSH. Two options:

- `--headless` starts to a text console and turns sleep off, for a machine without a screen.
- `--tailscale` installs Tailscale for remote access.

If `/target` is not mounted, mount the root partition there and the EFI partition at `/target/boot/efi`. Then:

```sh
sudo umount -R /target
sudo systemctl reboot
```

Remove the stick when asked.

## In the finished system

### 9. Check it

```sh
sudo snapkit-check
```

Every line should start with `ok`. The check accepts the standard kernel and the optional [USB4 kernel](usb4.md), each only with its own device tree. If you used `--tailscale`, run `sudo tailscale up` to join your network.

Next: [the NPU](npu.md) · [USB4 links and RDMA](usb4.md) · [Troubleshooting](troubleshooting.md)

## If Windows is already gone

- **Firmware settings:** from any Linux on the machine, run `systemctl reboot --firmware-setup`.
- **Drivers:** the tested Lenovo mini needs nothing. For another machine, look for the maker's Windows driver or recovery download, unpack it, and give that folder to `--from`. We have not tested this with other makers' packages.
- **USB stick:** make it on another computer, as below.

## With a second computer (macOS or Linux)

You can build a stick that already holds the kit, your SSH key and the hostname. This suits several machines, or one with no keyboard after the first steps. It needs `xorriso` (`brew install xorriso` or `apt install xorriso`):

```sh
python3 snapkit.py build --profile lenovo-ideacentre-mini-x-purwa \
  --hostname my-snapdragon --ssh-key ~/.ssh/id_ed25519.pub
sudo python3 snapkit.py write-usb ubuntu-lenovo-ideacentre-mini-x-purwa-my-snapdragon.iso
```

`write-usb` lists the USB disks. Run it again with `--serial` and the serial number of yours. The stick checks the machine when it starts: on one with a different product or board name it shows `STOP: this stick is only for …` instead of the Ubuntu menu. A machine that reports no names still gets the menu, so in the live session run `sudo bash /cdrom/snapkit/prepare.sh --machine` **before you install**. Then skip step 6 and use `/cdrom/snapkit` in place of `~/kit`. Sticks built before 29 December 2026 do not have these checks: build them again. To do the rest over SSH, first run `sudo bash /cdrom/snapkit/live-ssh.sh`, which prints the address.
