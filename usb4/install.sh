#!/bin/bash
# Adds the USB4 kernel as a second boot entry. The present kernel stays the default.
#   python3 snapkit.py fetch usb4_kernel
#   sudo bash usb4/install.sh downloads/usb4-kernel-7.3.6-omarchy-usb4.tar.zst
set -euo pipefail
fail() { printf 'STOP: %s\n' "$*" >&2; exit 1; }
[[ $EUID == 0 && $# == 1 && -f $1 ]] || fail 'Usage: sudo bash usb4/install.sh <usb4-kernel archive>'
model='Lenovo IdeaCentre Mini 01Q8X10 (Purwa)'
[[ $(tr -d '\0' </proc/device-tree/model) == "$model" ]] || fail "This package is only for the $model."
release=7.3.6-omarchy-usb4
base=/etc/grub.d/41_snapkit
[[ -f $base ]] || fail 'Install the machine with snapkit first.'
[[ $(uname -r) != "$release" ]] || fail 'This kernel is running now.'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
tar --zstd -xf "$1" -C "$work" --strip-components=1
(cd "$work" && sha256sum --quiet -c SHA256SUMS) || fail 'The archive is damaged.'
cp -a "$work/lib/modules/$release" /usr/lib/modules/
install -D -m 0644 "$work/lib/firmware/qcom/x1e80100/usb4.bin" /usr/lib/firmware/updates/qcom/x1e80100/usb4.bin
install -m 0600 "$work/boot/vmlinuz-$release" "/boot/vmlinuz-$release"
install -m 0644 "$work/boot/config-$release" "/boot/config-$release"
dtb=purwa-lenovo-ideacentre-mini-01q8x10-usb4.dtb
# An older snapkit-check knows only the standard kernel.
install -m 0755 "$(dirname -- "${BASH_SOURCE[0]}")/../target/check.sh" /usr/local/sbin/snapkit-check
install -D -m 0644 "$work/boot/$dtb" "/boot/snapkit/$release/$dtb"
depmod "$release"
update-initramfs -c -k "$release"
old=$(sed -n "s/.*--id 'snapkit-\([^']*\)'.*/\1/p" "$base")
# thunderbolt_qcom is loaded after start-up. iommu.passthrough=0 is needed for its 32-bit ring addresses.
sed -E -e "s/${old//./\\.}/$release/g" -e "s#/[^/ ]+\.dtb#/$dtb#" \
    -e '/^ *linux /s/modprobe\.blacklist=gpi/modprobe.blacklist=gpi,scmi_qcom_memlat_devfreq,qcom_generic_ext,thunderbolt_qcom/' \
    -e '/^ *linux /s/ console=tty0/ iommu.passthrough=0 console=tty0/' "$base" >/etc/grub.d/42_snapkit_usb4
chmod 0755 /etc/grub.d/42_snapkit_usb4
update-grub
grub-script-check /boot/grub/grub.cfg
grep -E "menuentry|^ *(linux|initrd|devicetree) " /etc/grub.d/42_snapkit_usb4
printf '\nTry it once:   sudo grub-reboot snapkit-%s && sudo reboot\n' "$release"
printf 'A normal restart returns to %s. To keep it, set GRUB_DEFAULT in\n' "$old"
printf '/etc/default/grub.d/99-snapkit.cfg to snapkit-%s and run sudo update-grub.\n' "$release"
