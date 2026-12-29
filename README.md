**Agents** · Read [AGENTS.md](./AGENTS.md) before setup. [Project data](./docs/abliter8/repo.json)

![Linux on Snapdragon X. Save the firmware from Windows first, then Ubuntu runs the computer.](./docs/abliter8/hero.png)

# Linux on Snapdragon X

Replace Windows with Ubuntu 26.04 on a Snapdragon X computer, and get the graphics, the neural processor (NPU) and remote access working.

These machines are unusually hard to install Linux on. A standard installer finishes, says it worked, and leaves a computer that does not start. The missing pieces are a device tree for the exact board, firmware that exists only inside the maker's Windows drivers, and a kernel that knows both. This repository has the tool, the files and the notes from doing it on three machines.

**The main limit:** one model has been installed for real. For 16 others we have a starting profile that nobody has tested with this kit.

## Will it work on mine?

| Machine | Status |
| --- | --- |
| Lenovo IdeaCentre Mini X 01Q8X10, Snapdragon X1-26-100 | **Tested.** Three machines in daily use since September 2026. Firmware included |
| Lenovo IdeaCentre Mini X (X1P-64-100), IdeaPad 5 2-in-1, Slim 3, Slim 5x | Untested profile |
| Microsoft Surface Pro 12-inch | Untested profile. Its drivers were captured and hold all the firmware Linux asks for |
| Microsoft Surface Pro 11 | Untested profile |
| HP EliteBook 6 G1q, OmniBook 5, OmniBook X14 | Untested profile |
| Acer Swift Go 14 AI, ASUS Vivobook S15/14/16, Medion SPRCHRGD 14 S1 | Untested profile |
| Snapdragon Dev Kit for Windows | Untested profile |
| Anything else | [Add a device](docs/add-a-device.md) |

The kernel is unsigned, so Secure Boot must be off.

## What works after the install?

We read this from the drivers on our three Lenovo minis on 29 December 2026. Each bar is one machine.

![The SSD, graphics, NPU, Wi-Fi and USB4 worked on all three machines. The wired network was up on two. Sound worked on none.](./docs/abliter8/works.png)

| Part | Working | Note |
| --- | ---: | --- |
| SSD, graphics, NPU, Wi-Fi | 3 of 3 | |
| USB4 link | 3 of 3 | Needs the [separate kernel](docs/usb4.md) |
| Wired network | 2 of 3 | The third had no cable signal and was using Wi-Fi |
| Sound | 0 of 3 | No sound card is detected |

That is enough for a small server or a local AI machine, not for a media PC. [How each part was read](docs/tested-hardware.md)

## What you do in Windows, before you erase it

**Windows must still be there when you begin.** You can do everything on the Snapdragon computer itself. No second computer is needed, only a USB stick of 16 GB or more.

1. **Back up** your files, and save your BitLocker recovery key.
2. **Save the drivers** with [`capture.ps1`](windows/capture.ps1). They contain firmware that Linux needs.
3. **Make the Ubuntu stick** with [`write-usb.ps1`](windows/write-usb.ps1). It downloads Ubuntu, writes it, and reads every byte back.
4. **Open the firmware settings from Windows** with `shutdown /r /fw /t 0`. Turn Secure Boot off and put USB first. The usual keys did nothing at power-on on our machines.

| Your machine | Is step 2 essential? |
| --- | --- |
| The tested Lenovo mini | No, a precaution. Its firmware is in this repository |
| Any other | **Yes.** Its firmware is hard to find once Windows is gone. Keep it on a second stick or in cloud storage |

Windows already gone? [There are ways round it](docs/install.md#if-windows-is-already-gone).

## The whole process

| Step | Command | Where |
| --- | --- | --- |
| Save the drivers | `capture.ps1` | Windows |
| Make the stick | `write-usb.ps1` | Windows |
| Firmware settings | `shutdown /r /fw /t 0` | Windows |
| Prepare the kit, and check that it is for this machine | `snapkit.py kit`, `prepare.sh --machine` | Ubuntu, from the stick |
| Install Ubuntu, and do not restart | Ubuntu installer | Ubuntu, from the stick |
| Add the kernel, device tree and firmware | `prepare.sh` | Ubuntu, from the stick |
| Restart and check | `snapkit-check` | The finished system |

With a second Mac or Linux computer you can also [build one stick that holds everything](docs/install.md#with-a-second-computer-macos-or-linux).

**[Full instructions](docs/install.md)** · [Troubleshooting](docs/troubleshooting.md) · [NPU](docs/npu.md) · [USB4 and RDMA](docs/usb4.md)

```mermaid
flowchart LR
    A["In Windows:<br/>save drivers,<br/>make the stick"] --> B["Start the stick,<br/>prepare the kit"]
    B --> C["Install Ubuntu"]
    C --> D{"prepare.sh<br/>was run?"}
    D -->|Yes| E["Restart into Ubuntu"]
    D -->|No| F["Restart fails:<br/>no device tree"]
    F -->|"Start the stick again"| D
```

## Run local AI models on it

Once Linux is running, there are two engines to try. We built this toolkit because that work is much easier on Linux.

- **[MISFIT](https://github.com/abliter8-ai/misfit)** is our Rust engine for running large language models on your own hardware.
- **[snapFIT](https://github.com/abliter8-ai/snapFIT)** is our llama.cpp-based engine for Snapdragon X. All the models below were tested with it.

We also publish [FITQ2 models](https://huggingface.co/abliter8-ai), which are compressed enough to fit these machines:

| Model | FITQ2 checkpoint | Packed file we tested | snapFIT | MISFIT |
| --- | ---: | ---: | --- | --- |
| [Gemma 4 12B · 2.5 bpw](https://huggingface.co/abliter8-ai/Gemma-4-12B-it-FITQ2-2.5bpw) | 5.3 GB | 5.5 GB | Tested | In progress |
| [Gemma 4 12B · 3.5 bpw](https://huggingface.co/abliter8-ai/Gemma-4-12B-it-FITQ2-3.5bpw) | 6.6 GB | 7.1 GB | Tested | In progress |
| [Qwen 3.8 27B Heretic · 2.5 bpw](https://huggingface.co/abliter8-ai/Qwen3.8-27B-Heretic-FITQ2-2.5bpw) | 10.8 GB | 10.9 GB | Tested | In progress |
| [Inkling 2 Mini, abliterated · 3.5 bpw](https://huggingface.co/abliter8-ai/Inkling-2-Mini-abliterated-FITQ2-3.5bpw) | 11.5 GB | 11.4 GB | Tested | Tested |
| [Gemma 4 31B Heretic · 3.0 bpw](https://huggingface.co/abliter8-ai/Gemma-4-31B-it-Heretic-FITQ2-3.0bpw) | 14.0 GB | 14.5 GB | Tested | In progress |
| [Qwen 3.8 27B Heretic · 3.5 bpw](https://huggingface.co/abliter8-ai/Qwen3.8-27B-Heretic-FITQ2-3.5bpw) | 15.2 GB | 14.8 GB | Tested, but slows in long sessions | In progress |
| [NemoChonk Nano 95B · 1.9 bpw](https://huggingface.co/abliter8-ai/Mistral5-Nemochonk-Nano-FITQ2-1.9bpw) | 26.9 GB | 26.7 GB | Tested | Tested |

**Neither engine reads the checkpoints directly.** They need a packed GGUF file:

- **NemoChonk:** [download the packed file](https://huggingface.co/abliter8-ai/Mistral5-Nemochonk-Nano-FITQ2-1.9bpw-SNAP-GGUF).
- **The others:** make it with snapFIT's [`pack_snap_fitq2_generic.py`](https://github.com/abliter8-ai/snapFIT/blob/main/tools/pack_snap_fitq2_generic.py). The `SNAP-GGUF` downloads for Gemma 12B, Qwen and Inkling are larger 8-bit copies (13.7 to 29 GB), not these packed files.

**Start with Gemma 4 12B at 3.5 bpw.** It was the fastest in our [snapFIT tests](https://github.com/abliter8-ai/snapFIT#how-fast-will-it-write). All tests used Snapdragon X machines with **32 GB of memory**. A model needs more memory than its file size, for the conversation and working space. [Set up the NPU](docs/npu.md) first if you want to use it.

## What we learned

- **"Installation successful" is not true yet.** The installed system has no device tree. Run `prepare.sh` before the first restart.
- **Do not trust the USB writer.** balenaEtcher reported success on a stick that was missing its last gigabyte. Our tool reads back every byte.
- **The device tree tells you which firmware it needs.** So `snapkit.py capture` reads it, and picks those files out of a Windows driver folder. On our saved drivers it finds the same 11 files we first collected by hand.
- **Computer makers rename Qualcomm's drivers.** On a Surface, the audio processor's firmware is in `surfacepro_ext_adsp8380`, so a search for `qc*` misses it. Old versions also stay on the disk. `capture.ps1` asks Windows which packages each device uses.
- **Fixed package sets go stale.** Our first kit carried 215 packages and failed when the installer had already fetched newer ones. This one uses the Ubuntu archive, so it needs a network.
- **A kernel installed by hand breaks `apt` later.** Ubuntu's `flash-kernel` fails when no package owns the kernel, and every update then ends with an error. One setting fixes it, and `prepare.sh` makes it.
- **Ubuntu 26.04 builds its boot image with `dracut`.** Instructions written for `initramfs-tools` hooks are silently ignored.

## What has been tested

The three machines were installed with an earlier version of these scripts. This public version is a rewrite. **It has not yet installed a physical machine from start to finish.**

| Part | Tested on | Not tested yet |
| --- | --- | --- |
| `capture.ps1` | A Microsoft Surface Pro 12-inch, and Windows test machines | Other makers' machines |
| `write-usb.ps1` | The same machines, with a virtual disk: it writes, reads back, finds one wrong bit, and refuses the system disk | A real USB stick, and its 5.2 GB download |
| `snapkit.py kit` | macOS, and Ubuntu 26.04 ARM64 in a container, from the published download | The live session, where it must recognise the machine |
| Refusing the wrong machine | Emulated ARM64 computers with five hardware identities | A real machine |
| `prepare.sh` | An Ubuntu 26.04 ARM64 disk in a virtual machine | A real machine |

If you are first, please [tell us](https://github.com/abliter8-ai/snapdragonx1-linux/issues) how it went.

## Large files

`snapkit.py` downloads these when needed and checks each against the hash in [`downloads.json`](downloads.json).

| File | Size | What it is |
| --- | ---: | --- |
| `base_iso` | 5.2 GB | Ubuntu 26.04.1 with extra device trees |
| `kernel` | 307 MB | Linux 7.2.2 for Snapdragon X |
| `usb4_kernel` | 165 MB | Linux 7.3.6 with USB4, and its source patch |
| `drivers` | 271 MB | Windows driver packages from the tested machine |

The small files are in the repository: [20 device trees](device-tree/README.md), the firmware for the tested machine and its NPU libraries. Firmware for the other machines must come from their own Windows installation.

## Help, credits and licence

Ask in [Issues](https://github.com/abliter8-ai/snapdragonx1-linux/issues). Include the output of `snapkit.py probe` and `snapkit-check`.

The kernel and base image are the work of [Jens Glathe](https://github.com/jglathe/linux_ms_dev_kit). The RDMA driver comes from [Hellas](https://github.com/hellas-ai/thunderbolt-ibverbs). Our own code is MIT. The firmware, kernels and vendored driver keep their own terms: see [NOTICE](NOTICE.md).
