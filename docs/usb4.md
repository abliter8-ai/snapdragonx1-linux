# USB4 links and RDMA

Two Snapdragon machines can be joined by one USB4 cable. This needs a different kernel, because the standard one has no USB4 host support for this chip. **It is experimental, and tested only on the Lenovo IdeaCentre Mini X (X1-26-100).**

## What to expect

| Link | Measured |
| --- | ---: |
| Negotiated USB4 rate | 40 Gb/s |
| Ordinary network over the cable (`iperf3`, 2 streams, to an AMD machine) | 2.38 Gb/s |
| RDMA, one rail, 256 KiB, both directions added (`ib_write_bw -b`) | 6.6 to 6.8 Gb/s |
| RDMA, two rails together, same test | 7.9 Gb/s |

The usable speed is far below the negotiated rate. We measured these in December 2026 on our own machines.

## Install the kernel

```sh
python3 snapkit.py fetch usb4_kernel
sudo bash usb4/install.sh downloads/usb4-kernel-7.3.6-omarchy-usb4.tar.zst
sudo grub-reboot snapkit-7.3.6-omarchy-usb4 && sudo reboot
```

It becomes a second boot entry, started once. If it fails, a normal restart brings back the standard kernel. We run this kernel on three machines, but installed it by hand. This script has been tested on an Ubuntu disk in a virtual machine, not yet on a real one. Keep a screen connected the first time.

`sudo snapkit-check` accepts this kernel, but only with its own device tree. The installer updates the check for you. If you added the kernel earlier, update it from this folder:

```sh
sudo install -m 0755 target/check.sh /usr/local/sbin/snapkit-check
```

The archive also holds the complete patch against Linux 7.3.6 and the build config.

## Start the link

```sh
sudo bash usb4/link-up.sh
```

Then give the new network interface on each machine an address in the same private range. Do not add a default route.

The script contains two findings that cost us time. The USB controller on that port must be released before the USB4 router starts, because they share hardware. The Type-C ports sometimes appear only after their driver is loaded a second time.

## RDMA

RDMA lets one machine write into the other's memory without a network stack. The driver is in [`vendor/thunderbolt-ibverbs`](../vendor/thunderbolt-ibverbs/README.md), with our changes for this chip explained in [PURWA.md](../vendor/thunderbolt-ibverbs/docs/PURWA.md): the USB4 clock was left at 19.2 MHz instead of 350 MHz, and the receive ring reported a false overflow when it started.

It is a kernel module, so it needs the kernel's build tree. Build the kernel from the patch in the archive, apply the patches in `vendor/thunderbolt-ibverbs/kernel-workflow/patches` to its Thunderbolt driver, then build the module against that tree. Its authors call it a research driver: buggy, insecure and not for production. Use it only on a cable between machines you trust.

Use `link-up.sh --rdma` for this. The network driver and the RDMA driver both want the link, and only one can have it.

## Memory governor

This kernel includes Qualcomm's memory-speed governor. On an earlier kernel it raised our language-model reply speed by 6 to 12 %. Turn it on with:

```sh
sudo modprobe -a qcom_generic_ext scmi_qcom_memlat_devfreq
```
