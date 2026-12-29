#!/bin/bash
# Runs prepare.sh on a loop disk holding a real Ubuntu 26.04 ARM64 system. It does not boot the result.
# Use a DISPOSABLE privileged ARM64 container or VM with ubuntu:26.04. About 5 minutes, 10 GB of disk.
# Make the kit on a Mac or an x86 PC: on another ARM64 Linux machine snapkit.py refuses to, because it is not a Lenovo.
#   python3 snapkit.py kit --profile lenovo-ideacentre-mini-x-purwa --out snapkit
#   docker run --rm --privileged -v "$PWD:/kit:ro" ubuntu:26.04 bash /kit/tests/prepare-vm.sh /kit/snapkit
set -euo pipefail
[[ -f /.dockerenv || ${SNAPKIT_DISPOSABLE:-} == yes ]] || { echo 'Run this only in a disposable container or VM.' >&2; exit 1; }
source=${1:?Give the /snapkit folder of a built installer}
export DEBIAN_FRONTEND=noninteractive
work=$(mktemp -d); target=$work/target; kit=$work/snapkit
apt-get -qq update
apt-get -qq install -y --no-install-recommends debootstrap gdisk dosfstools e2fsprogs fdisk curl ca-certificates systemd >/dev/null

truncate -s 9G "$work/disk.img"
sgdisk -n1:0:+512M -t1:ef00 -n2:0:0 "$work/disk.img" >/dev/null
loop=$(losetup -fP --show "$work/disk.img")
for part in 1 2; do
    if [[ ! -b ${loop}p$part ]]; then
        IFS=: read -r major minor <"/sys/block/${loop#/dev/}/${loop#/dev/}p$part/dev"
        mknod "${loop}p$part" b "$major" "$minor"
    fi
done
mkfs.vfat "${loop}p1" >/dev/null; mkfs.ext4 -q "${loop}p2"
mkdir -p "$target"; mount "${loop}p2" "$target"
debootstrap --arch=arm64 --components=main,universe \
    --include=dracut,initramfs-tools-core,grub-efi-arm64,grub-efi-arm64-signed,kmod,linux-base,wireless-regdb,zstd,systemd-sysv,systemd-resolved,ca-certificates \
    resolute "$target" http://ports.ubuntu.com/ubuntu-ports >"$work/debootstrap.log" || { tail "$work/debootstrap.log"; exit 1; }
mkdir -p "$target/boot/efi" "$target/boot/grub"; mount "${loop}p1" "$target/boot/efi"
mkdir -p "$target/boot/efi/EFI/ubuntu"; touch "$target/boot/efi/EFI/ubuntu/grubaa64.efi" "$target/boot/grub/grub.cfg"
chroot "$target" useradd -m -s /bin/bash tester
echo installer-name >"$target/etc/hostname"
# A live session shares its name lookup with the target through /run.
mkdir -p /run/systemd/resolve; cp /etc/resolv.conf /run/systemd/resolve/stub-resolv.conf
ln -sf ../run/systemd/resolve/stub-resolv.conf "$target/etc/resolv.conf"

# Stand in for the hardware identity, which a container does not have.
cp -r "$source" "$kit"; cd "$kit"
mkdir "$work/id"; printf 'Lenovo IdeaCentre Mini 01Q8X10 (Purwa)' >"$work/id/model"
echo 91B6001CUK >"$work/id/product"; echo 0000 >"$work/id/board"
sed -i "s#/proc/device-tree/model#$work/id/model#; s#/sys/class/dmi/id/product_name#$work/id/product#; s#/sys/class/dmi/id/board_name#$work/id/board#" prepare.sh
sed -i '/ prepare\.sh$/d' SHA256SUMS

ok() { printf 'ok    %s\n' "$1"; }
bad() { printf 'FAIL  %s\n' "$1"; exit 1; }
if bash prepare.sh --check "$target" 2>/dev/null; then bad 'wrong board was accepted'; else ok 'wrong board is refused'; fi
if bash prepare.sh --machine 2>/dev/null; then bad 'wrong board was accepted before installing'; else ok 'wrong board is refused before installing'; fi
echo 3796 >"$work/id/board"
bash prepare.sh --machine >/dev/null && ok 'right machine is accepted before installing'
bash prepare.sh --check "$target" >/dev/null && ok 'check'
for pass in first second; do
    bash prepare.sh --apply "$target" --headless --tailscale >"$work/$pass.log" 2>&1 || { tail -20 "$work/$pass.log"; bad "$pass apply"; }
    ok "$pass apply"
done
entry=$target/etc/grub.d/41_snapkit
[[ $(grep -c 'updates/qcom.*91B6/.' "$target/var/lib/snapkit/initramfs.txt") == 11 ]] && ok 'firmware is in the initramfs' || bad 'firmware'
grep -q 'cutmem 0x8800000000 0x8fffffffff' "$entry" && grep -q 'devicetree /boot/snapkit/' "$entry" && ok 'boot entry' || bad 'boot entry'
wanted=$(. "$kit/profile.env"; echo "${TARGET_HOSTNAME:-installer-name}")
[[ $(<"$target/etc/hostname") == "$wanted" ]] && ok "hostname is $wanted" || bad 'hostname'
grep -q 'set default="snapkit-' "$target/boot/grub/grub.cfg" && ok 'entry is the default' || bad 'default entry'
if [[ -s $kit/authorized_keys ]]; then
    cmp -s "$kit/authorized_keys" "$target/home/tester/.ssh/authorized_keys" && ok 'SSH keys are not repeated after two runs' || bad 'SSH key'
else
    [[ ! -e $target/home/tester/.ssh ]] && ok 'no SSH key was asked for or added' || bad 'SSH key'
fi
[[ ! -e $target/usr/sbin/policy-rc.d ]] && ok 'service block removed' || bad 'service block left behind'
[[ $(mount | grep -c " $target") == 2 ]] && ok 'no mounts left behind' || bad 'mounts left behind'
[[ -z $(chroot "$target" dpkg --audit) ]] && ok 'all packages are configured' || bad 'packages'
umount -R "$target"; losetup -d "$loop"
