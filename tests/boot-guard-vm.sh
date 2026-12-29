#!/bin/bash
# Starts the boot menu of a built stick in an emulated ARM64 computer, with several hardware identities.
# Needs an ARM64 Ubuntu machine or container. Changes nothing outside a temporary folder. About 1 minute.
#   docker run --rm -v "$PWD:/kit:ro" ubuntu:26.04 bash -c 'apt-get -qq update && apt-get -qq install -y \
#     python3 qemu-system-arm qemu-efi-aarch64 grub-efi-arm64-bin grub-common >/dev/null && bash /kit/tests/boot-guard-vm.sh'
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export PYTHONDONTWRITEBYTECODE=1
printf 'echo ORIGINAL-MENU\nsleep 1\nhalt\n' >"$work/menu.cfg"
for profile in lenovo-ideacentre-mini-x-purwa hp-omnibook-5; do
    python3 -c "import snapkit; print(snapkit.boot_guard(snapkit.profile('$profile')))" >"$work/$profile.cfg"
    grub-script-check "$work/$profile.cfg"
    mkdir -p "$work/$profile/EFI/BOOT"
    grub-mkstandalone -O arm64-efi -o "$work/$profile/EFI/BOOT/BOOTAA64.EFI" \
        "boot/grub/grub.cfg=$work/$profile.cfg" "boot/grub/snapkit-menu.cfg=$work/menu.cfg"
done
try() {  # name, profile, product, board, expected text
    timeout 50 qemu-system-aarch64 -M virt -cpu cortex-a72 -m 512 -nographic -net none \
        -bios /usr/share/qemu-efi-aarch64/QEMU_EFI.fd -smbios "type=1,product=$3" -smbios "type=2,product=$4" \
        -drive "file=fat:rw:$work/$2,format=raw,if=virtio" </dev/null >"$work/$1.log" 2>&1 || true
    if grep -aq "$5" "$work/$1.log" && ! grep -aq "$6" "$work/$1.log"; then echo "ok    $1"; else echo "FAIL  $1"; tail -c 1500 "$work/$1.log"; return 1; fi
}
go='ORIGINAL-MENU' no='STOP: this stick'
surface='Surface Pro 12in 1st Ed with Snapdragon'
jobs=()
try right-machine lenovo-ideacentre-mini-x-purwa 91B6001CUK 3796 "$go" "$no" & jobs+=($!)
try wrong-board lenovo-ideacentre-mini-x-purwa 91B6001CUK 9999 "$no" "$go" & jobs+=($!)
try wrong-product lenovo-ideacentre-mini-x-purwa "$surface" 3796 "$no" "$go" & jobs+=($!)
try unnamed-profile-on-its-machine hp-omnibook-5 'HP OmniBook 5' 8E12 "$go" "$no" & jobs+=($!)
try unnamed-profile-on-a-known-machine hp-omnibook-5 "$surface" "$surface" "$no" "$go" & jobs+=($!)
bad=0
for job in "${jobs[@]}"; do wait "$job" || bad=1; done
exit $bad
