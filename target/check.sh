#!/bin/bash
# Run on the installed system: sudo snapkit-check
set -uo pipefail
# shellcheck source=/dev/null
. /etc/snapkit/profile.env
bad=0
report() { if [[ $2 == ok ]]; then printf 'ok    %s\n' "$1"; else printf 'FAIL  %s: %s\n' "$1" "$2"; bad=1; fi; }
[[ $(uname -r) == "$KERNEL_RELEASE" ]] && r=ok || r="running $(uname -r)"; report "kernel $KERNEL_RELEASE" "$r"
[[ $(tr -d '\0' </proc/device-tree/model) == "$MODEL" ]] && r=ok || r='wrong device tree'; report "device tree" "$r"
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
