# Licences and credits

| Part | Origin | Terms |
| --- | --- | --- |
| `snapkit.py`, `target/`, `windows/`, `usb4/*.sh`, `npu/install.sh`, docs, profiles | abliter8 | [MIT](LICENSE) |
| `vendor/thunderbolt-ibverbs/` | [hellas-ai/thunderbolt-ibverbs](https://github.com/hellas-ai/thunderbolt-ibverbs), with our Purwa changes, from [our fork](https://github.com/abliter8-ai/thunderbolt-ibverbs) at `24f740d3` | GPL-2.0-only. See its README for the dual-licensed files |
| `firmware/`, `npu/cdsp/` and the `drivers` download | Qualcomm and Lenovo, copied unchanged from the Windows installation of a Lenovo IdeaCentre Mini X | The makers' own terms. The MIT licence does not cover them |
| `device-tree/` (from the base image) and the `kernel` download | [jglathe/linux_ms_dev_kit](https://github.com/jglathe/linux_ms_dev_kit/tree/jg/ubuntu-qcom-x1e-7.2.2-jg-1) | The Linux kernel's licences, GPL-2.0 |
| `base_iso` download | Ubuntu 26.04.1, extended by [Jens Glathe](https://github.com/jglathe/linux_ms_dev_kit/wiki) | Ubuntu's and each package's terms |
| `usb4_kernel` download | Linux 7.3.6 with the [Omarchy](https://github.com/omacom/omarchy-pkgs) kernel series, [fidecastro/surface-laptop-7-usb4](https://github.com/fidecastro/surface-laptop-7-usb4) and our Purwa changes | GPL-2.0. The complete patch and config are in the archive. `usb4.bin` is Qualcomm firmware |

This work stands on Jens Glathe's kernel and images. Without them none of these machines would have started.

Qualcomm, Snapdragon, Lenovo, Microsoft, Ubuntu and the other names belong to their owners. None of them made or endorsed this project.
