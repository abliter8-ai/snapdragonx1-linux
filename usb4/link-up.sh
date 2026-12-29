#!/bin/bash
# Starts the USB4 host router on the USB4 kernel. Run as root, with the cable connected.
set -euo pipefail
[[ $(uname -r) == *-usb4 ]] || { echo 'STOP: start the USB4 kernel first.' >&2; exit 1; }
# This Type-C controller shares its PHY with the USB4 router, so release it first.
if [[ -e /sys/bus/platform/drivers/xhci-hcd/xhci-hcd.1.auto ]]; then
    echo xhci-hcd.1.auto >/sys/bus/platform/drivers/xhci-hcd/unbind
fi
modprobe thunderbolt
[[ ${1:-} == --rdma ]] || modprobe thunderbolt_net
modprobe thunderbolt_qcom start_trace_ms=0 usb3_tunnel=0 native_handoff=0
# The Type-C ports sometimes register only after the driver is loaded again.
if [[ -z $(ls -A /sys/class/typec 2>/dev/null) ]]; then
    modprobe -r ucsi_glink || true
    modprobe ucsi_glink
fi
for _ in {1..20}; do
    if compgen -G '/sys/bus/thunderbolt/devices/0-*' >/dev/null; then echo 'USB4 peer found.'; exit 0; fi
    sleep 1
done
echo 'No USB4 peer after 20 seconds. Check the cable and the other machine.' >&2; exit 1
