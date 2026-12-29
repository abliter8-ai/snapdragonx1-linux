#!/bin/bash
# Run in the live session after the Ubuntu installer finishes and BEFORE the first restart.
#   prepare.sh --machine                       before installing: is this the machine the kit is for?
#   prepare.sh --check /target                 inspect only
#   prepare.sh --apply /target [--headless] [--tailscale]
set -euo pipefail
fail() { printf 'STOP: %s\n' "$*" >&2; exit 1; }
[[ ( $# == 1 && $1 == --machine ) || ( $# -ge 2 && ( $1 == --check || $1 == --apply ) ) ]] ||
    fail 'Usage: prepare.sh --machine, or prepare.sh --check|--apply /target [--headless] [--tailscale]'
mode=$1; shift
if [[ $mode != --machine ]]; then target=$(realpath -- "$1"); shift; fi
headless=0 tailscale=0
for option; do case $option in --headless) headless=1;; --tailscale) tailscale=1;; *) fail "Unknown option $option";; esac; done
kit=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

[[ $(uname -s) == Linux && $(uname -m) == aarch64 && $EUID == 0 ]] || fail 'Run as root in the ARM64 live session.'
(cd "$kit" && sha256sum --quiet -c SHA256SUMS) || fail 'The kit is damaged.'
# shellcheck source=/dev/null
. "$kit/profile.env"
[[ $(tr -d '\0' </proc/device-tree/model) == "$MODEL" ]] || fail "Boot the menu entry for $DEVICE_NAME."
product=$(sed 's/ *$//' /sys/class/dmi/id/product_name || true)
board=$(sed 's/ *$//' /sys/class/dmi/id/board_name || true)
[[ -z $DMI_PRODUCT || $product == "$DMI_PRODUCT" ]] || fail "This is not a $DMI_PRODUCT. It says: ${product:-nothing}."
[[ -z $DMI_BOARD || $board == "$DMI_BOARD" ]] || fail "The board is not $DMI_BOARD. It says: ${board:-nothing}."
if grep -qxF -- "$product|$board" <<<"$OTHER_MACHINES"; then fail "This kit is for $DEVICE_NAME, but this is a $product."; fi
if mokutil --sb-state 2>/dev/null | grep -q 'SecureBoot enabled'; then
    fail 'The kernel is unsigned. Turn Secure Boot off.'
fi
if [[ $mode == --machine ]]; then printf 'This kit is for this machine: %s.\n' "$DEVICE_NAME"; exit 0; fi
[[ $target != / ]] && mountpoint -q "$target" || fail 'Mount the installed system first.'
# shellcheck source=/dev/null
(. "$target/etc/os-release"; [[ $ID == ubuntu && $VERSION_ID == 26.04 ]]) || fail 'The target is not Ubuntu 26.04.'
[[ $(chroot "$target" dpkg --print-architecture) == arm64 ]] || fail 'The target is not ARM64.'
root_device=$(findmnt -nro SOURCE --target "$target")
[[ $(findmnt -nro FSTYPE --target "$target") == ext4 && $(lsblk -dnro TYPE "$root_device") == part ]] ||
    fail 'Use a plain ext4 partition. Encryption, LVM and Btrfs are not supported.'
root_uuid=$(blkid -s UUID -o value "$root_device")
[[ $root_uuid =~ ^[0-9a-fA-F-]+$ ]] || fail 'Cannot read the root UUID.'
mountpoint -q "$target/boot/efi" || fail 'Mount the EFI partition at boot/efi in the target.'
[[ -f $target/boot/grub/grub.cfg && -f $target/boot/efi/EFI/ubuntu/grubaa64.efi ]] || fail 'The installer has not finished.'
login=$(awk -F: '$3 == 1000 {print $1}' "$target/etc/passwd")
login_group=$(awk -F: '$3 == 1000 {print $4}' "$target/etc/passwd")
login_home=$(awk -F: '$3 == 1000 {print $6}' "$target/etc/passwd")
[[ -n $login && $login_home == /home/* ]] || fail 'Create your login account in the installer first.'
for command in dpkg update-initramfs lsinitramfs grub-probe grub-mkrelpath update-grub grub-script-check; do
    chroot "$target" /bin/sh -c 'command -v "$1" >/dev/null' sh "$command" || fail "The target has no $command."
done
printf 'Checks passed: %s, %s, login %s.\n' "$DEVICE_NAME" "$root_device" "$login"
[[ $mode == --apply ]] || exit 0

log=$target/var/log/snapkit.log
exec > >(tee -a "$log") 2>&1
bound=() policy=$target/usr/sbin/policy-rc.d policy_made=0
cleanup() {
    if ((policy_made)); then rm -f "$policy"; fi
    local i
    for ((i=${#bound[@]}-1; i>=0; i--)); do umount -R "${bound[i]}" || true; done
}
trap cleanup EXIT
for directory in dev proc sys run; do
    if ! mountpoint -q "$target/$directory"; then
        mount --rbind "/$directory" "$target/$directory"
        bound+=("$target/$directory")
        mount --make-rslave "$target/$directory"
    fi
done
# Stop packages from starting services inside the chroot.
if [[ ! -e $policy ]]; then
    printf '#!/bin/sh\nexit 101\n' >"$policy"; chmod 0755 "$policy"; policy_made=1
fi

# Keep any earlier copy of the files replaced below.
saved=$target/root/snapkit-saved/$(date -u +%Y%m%dT%H%M%SZ)
for file in etc/grub.d/41_snapkit etc/default/grub.d/99-snapkit.cfg etc/initramfs-tools/hooks/snapkit etc/dracut.conf.d/90-snapkit.conf; do
    if [[ -e $target/$file ]]; then mkdir -p "$saved/$(dirname "$file")"; cp -a "$target/$file" "$saved/$file"; fi
done

# Firmware, in the updates folder so that linux-firmware packages do not replace it.
mkdir -p "$target/etc/snapkit" "$target/etc/initramfs-tools/hooks"
: >"$target/etc/snapkit/firmware.list"
while IFS= read -r file; do
    install -D -m 0644 "$kit/firmware/$file" "$target/lib/firmware/updates/$file"
    printf '%s\n' "$file" >>"$target/etc/snapkit/firmware.list"
done < <(cd "$kit/firmware" && find . -type f ! -name firmware.json -printf '%P\n' | sort)
install -m 0755 "$kit/firmware-hook" "$target/etc/initramfs-tools/hooks/snapkit"
# GRUB loads the device tree here. Without this, flash-kernel fails every later apt run once a kernel
# is installed by hand, because no package owns that kernel.
if [[ -d $target/etc/flash-kernel ]]; then echo none >"$target/etc/flash-kernel/machine"; fi
# Ubuntu 26.04 builds the initramfs with dracut, which does not run initramfs-tools hooks.
mkdir -p "$target/etc/dracut.conf.d"
printf 'install_items+=" %s "\n' "$(sed 's#^#/lib/firmware/updates/#' "$target/etc/snapkit/firmware.list" | paste -sd' ')" \
    >"$target/etc/dracut.conf.d/90-snapkit.conf"

# Kernel and its device tree.
install -D -m 0644 "$kit/$DTB" "$target/boot/snapkit/$KERNEL_RELEASE/$DTB"
mkdir -p "$target/var/lib/snapkit"
cp "$kit"/kernel/*.deb "$target/var/lib/snapkit/"
packages=()
for name in modules image; do packages+=("/var/lib/snapkit/linux-$name-${KERNEL_RELEASE}_${KERNEL_VERSION}_arm64.deb"); done
chroot "$target" dpkg --install "${packages[@]}"
chroot "$target" apt-mark manual "linux-image-$KERNEL_RELEASE" "linux-modules-$KERNEL_RELEASE"
chroot "$target" update-initramfs -u -k "$KERNEL_RELEASE"
chroot "$target" lsinitramfs "/boot/initrd.img-$KERNEL_RELEASE" >"$target/var/lib/snapkit/initramfs.txt"
while IFS= read -r file; do
    grep -Fq "firmware/updates/$file" "$target/var/lib/snapkit/initramfs.txt" || fail "The initramfs has no $file."
done <"$target/etc/snapkit/firmware.list"

# A pinned boot entry: an Ubuntu kernel update cannot replace it.
entry=snapkit-$KERNEL_RELEASE
boot_uuid=$(chroot "$target" grub-probe --target=fs_uuid /boot)
path() { chroot "$target" grub-mkrelpath "$1"; }
cat >"$target/etc/grub.d/41_snapkit" <<EOF
#!/bin/sh
exec tail -n +3 "\$0"
menuentry 'Ubuntu - $DEVICE_NAME - $KERNEL_RELEASE' --id '$entry' {
    set gfxpayload=keep
    # Snapdragon X firmware reports memory that must not be used. cutmem is refused in lockdown mode.
    if [ "\$lockdown" != "y" ]; then
        cutmem 0x8800000000 0x8fffffffff
    fi
    search --no-floppy --fs-uuid --set=root $boot_uuid
    linux $(path "/boot/vmlinuz-$KERNEL_RELEASE") root=UUID=$root_uuid ro rootwait $BOOT_ARGS console=tty0
    initrd $(path "/boot/initrd.img-$KERNEL_RELEASE")
    devicetree $(path "/boot/snapkit/$KERNEL_RELEASE/$DTB")
}
EOF
chmod 0755 "$target/etc/grub.d/41_snapkit"
mkdir -p "$target/etc/default/grub.d"
printf "GRUB_DEFAULT='%s'\nGRUB_SAVEDEFAULT=false\n" "$entry" >"$target/etc/default/grub.d/99-snapkit.cfg"
chroot "$target" update-grub
chroot "$target" grub-script-check /boot/grub/grub.cfg
grep -Fq -- "--id '$entry'" "$target/boot/grub/grub.cfg" || fail 'The boot entry is missing from grub.cfg.'

# Remote access.
if [[ -n $TARGET_HOSTNAME ]]; then
    printf '%s\n' "$TARGET_HOSTNAME" >"$target/etc/hostname"
    sed -i '/^127\.0\.1\.1[[:space:]]/d' "$target/etc/hosts"
    printf '127.0.1.1 %s\n' "$TARGET_HOSTNAME" >>"$target/etc/hosts"
fi
chroot "$target" apt-get -q update
chroot "$target" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends openssh-server
if [[ -s $kit/authorized_keys ]]; then
    install -d -m 0700 "$target$login_home/.ssh"
    touch "$target$login_home/.ssh/authorized_keys"
    while IFS= read -r key; do
        grep -qxF "$key" "$target$login_home/.ssh/authorized_keys" || printf '%s\n' "$key" >>"$target$login_home/.ssh/authorized_keys"
    done <"$kit/authorized_keys"
    chmod 0600 "$target$login_home/.ssh/authorized_keys"
    chown -R "1000:$login_group" "$target$login_home/.ssh"
fi
systemctl --root="$target" enable ssh.service
if ((tailscale)); then
    base=https://pkgs.tailscale.com/stable/ubuntu/resolute
    curl -fsSL "$base.noarmor.gpg" -o "$target/usr/share/keyrings/tailscale-archive-keyring.gpg"
    curl -fsSL "$base.tailscale-keyring.list" -o "$target/etc/apt/sources.list.d/tailscale.list"
    chroot "$target" apt-get -q update
    chroot "$target" env DEBIAN_FRONTEND=noninteractive apt-get install -y tailscale
    systemctl --root="$target" enable tailscaled.service
fi
if ((headless)); then
    systemctl --root="$target" set-default multi-user.target
    systemctl --root="$target" mask sleep.target suspend.target hibernate.target hybrid-sleep.target
fi
install -m 0755 "$kit/check.sh" "$target/usr/local/sbin/snapkit-check"
cp "$kit/profile.env" "$target/etc/snapkit/profile.env"
printf '\nDone. Unmount %s, restart, and remove the USB stick when asked.\n' "$target"
printf 'After the first boot run: sudo snapkit-check\n'
if ((tailscale)); then printf 'Then join your tailnet: sudo tailscale up\n'; fi
