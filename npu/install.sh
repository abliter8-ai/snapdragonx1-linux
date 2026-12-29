#!/bin/bash
# Installs the DSP support libraries and gives the fastrpc group access to the NPU.
set -euo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
(cd "$here/cdsp" && sha256sum --quiet -c ../SHA256SUMS)
install -d /usr/lib/dsp/cdsp
install -m 0644 "$here"/cdsp/* /usr/lib/dsp/cdsp/
getent group fastrpc >/dev/null || groupadd --system fastrpc
[[ -z ${SUDO_USER:-} || $SUDO_USER == root ]] || usermod -aG fastrpc,render "$SUDO_USER"
cat >/etc/udev/rules.d/70-snapdragon-npu.rules <<'RULES'
SUBSYSTEM=="misc", KERNEL=="fastrpc-cdsp", GROUP="fastrpc", MODE="0660"
SUBSYSTEM=="dma_heap", KERNEL=="system", GROUP="fastrpc", MODE="0660"
RULES
udevadm control --reload
udevadm trigger --subsystem-match=misc --subsystem-match=dma_heap
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends protection-domain-mapper libqrtr1
echo 'NPU libraries installed. Log out and in again to join the fastrpc group.'
