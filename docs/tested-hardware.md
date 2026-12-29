# What works on the tested machine

Read from three Lenovo IdeaCentre Mini X computers (01Q8X10, Snapdragon X1-26-100, 32 GB) on 29 December 2026. They ran Ubuntu 26.04 with the `7.3.6-omarchy-usb4` kernel.

| Part | Working | How it was read |
| --- | ---: | --- |
| SSD | 3 of 3 | The system runs from it |
| Graphics | 3 of 3 | The Adreno driver provides `/dev/dri/renderD128` |
| NPU | 3 of 3 | The `cdsp` processor is `running` and `/dev/fastrpc-cdsp` exists |
| Wi-Fi | 3 of 3 | `ath12k` interface is up |
| USB4 link | 3 of 3 | Another machine is visible on the link |
| Wired network | 2 of 3 | `r8169` interface is up at 1 Gb/s. The third machine had no cable signal and was using Wi-Fi |
| Sound | 0 of 3 | No sound card is listed |

This shows that each driver runs. It is not a performance or endurance test. USB4 needs the [separate kernel](usb4.md). All three machines also have a Bluetooth adapter, which we have not tested. We have not tested a camera, sleep or battery, because these are desktop computers without a battery.
