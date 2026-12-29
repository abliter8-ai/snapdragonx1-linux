#!/bin/bash
# Run on the installed system: sudo snapkit-check
set -uo pipefail
# shellcheck source=/dev/null
. /etc/snapkit/profile.env
bad=0
report() { if [[ $2 == ok ]]; then printf 'ok    %s\n' "$1"; else printf 'FAIL  %s: %s\n' "$1" "$2"; bad=1; fi; }
# A kernel is accepted only with the device tree it was validated with. Both trees give the machine the same model
# name, so the USB4 controller tells them apart. profile.env names the standard kernel; usb4/install.sh adds the other.
usb4_release=7.3.6-omarchy-usb4
usb4_model='Lenovo IdeaCentre Mini 01Q8X10 (Purwa)'
usb4_dtb=purwa-lenovo-ideacentre-mini-01q8x10-usb4.dtb
usb4_dtb_sha256=12451978228bdd240bfeaa2c44a7c6af869f3a6d030093aeeacd762f4027f6fd
release=$(uname -r) kernel=ok
model=$(tr -d '\0' </proc/device-tree/model)
[[ -d /proc/device-tree/soc@0/usb4@15600000 ]] && tree=usb4 || tree=standard
if [[ $release == "$KERNEL_RELEASE" ]]; then
    wanted=standard dtb=$DTB sum=${DTB_SHA256:-}
elif [[ $release == "$usb4_release" && $MODEL == "$usb4_model" ]]; then
    wanted=usb4 dtb=$usb4_dtb sum=$usb4_dtb_sha256
else
    kernel="not a kernel validated for this machine" wanted='' dtb='' sum=''
fi
report "kernel $release" "$kernel"
if [[ $model != "$MODEL" ]]; then r="for another machine: $model"
elif [[ -z $wanted ]]; then r='not validated with this kernel'
elif [[ $tree != "$wanted" ]]; then r="the $tree device tree is running, but this kernel needs the $wanted one"
elif [[ ! -f /boot/snapkit/$release/$dtb ]]; then r="no /boot/snapkit/$release/$dtb"
elif [[ -n $sum && $(sha256sum <"/boot/snapkit/$release/$dtb") != "$sum "* ]]; then r="/boot/snapkit/$release/$dtb is not the validated file"
else r=ok; fi
report 'device tree' "$r"
[[ $(uptime -s) && $(awk '/MemTotal/{print int($2/1048576)}' /proc/meminfo) -gt 6 ]] && r=ok || r='low memory'; report 'memory' "$r"
compgen -G '/dev/dri/renderD*' >/dev/null && r=ok || r='no render node'; report 'GPU' "$r"
for dsp in adsp cdsp; do
    r='not found'
    for d in /sys/class/remoteproc/remoteproc*; do
        [[ $(cat "$d/name" 2>/dev/null) == "$dsp" ]] && { r=$(cat "$d/state"); [[ $r == running ]] && r=ok; }
    done
    report "$dsp processor" "$r"
done
compgen -G '/dev/fastrpc-cdsp*' >/dev/null && r=ok || r='no fastrpc device'; report 'NPU device' "$r"
ip -4 route get 1.1.1.1 >/dev/null 2>&1 && r=ok || r='no default route'; report 'network' "$r"
{ systemctl is-active --quiet ssh.service || systemctl is-active --quiet ssh.socket; } && r=ok || r='not running'; report 'SSH' "$r"
missing=$(journalctl -k -b --no-pager 2>/dev/null | grep -oE 'Direct firmware load for [^ ]+ failed' | awk '{print $5}' | sort -u)
# The audio topology file (*-tplg.bin) is not part of the Windows firmware. Without it there is no analogue sound.
other=$(grep -v -- '-tplg.bin$' <<<"$missing" | tr '\n' ' ')
[[ -z ${other// } ]] && r=ok || r="missing $other"; report 'firmware loading' "$r"
if grep -q -- '-tplg.bin$' <<<"$missing"; then printf 'note  analogue audio: no topology file for this device\n'; fi
exit $bad
