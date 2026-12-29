# The Hexagon NPU

The device tree and firmware start the NPU. `snapkit-check` shows `cdsp processor` and `NPU device`. Programs also need Qualcomm's DSP support libraries in `/usr/lib/dsp/cdsp`. Without them, llama.cpp's Hexagon backend stopped with `failed to open session … 0x80000580`.

The libraries are in this repository, under `npu/cdsp`. They come from the Windows driver package `qcnspmcdm_ext_cdsp8380` of the Lenovo IdeaCentre Mini X (X1-26-100).

```sh
sudo bash npu/install.sh
```

It installs the libraries, creates the `fastrpc` group, adds you to it, and gives that group access to the NPU. Log out and in again. Then build llama.cpp with its [Snapdragon guide for Linux](https://github.com/ggml-org/llama.cpp/blob/master/docs/backend/snapdragon/linux.md), or try [snapFIT](https://github.com/abliter8-ai/snapFIT).

- Stop NPU programs with a normal stop signal. A killed program can leave its DSP session allocated until the DSP or the machine restarts.
- The full Windows driver set, for study or for a Windows reinstall, is a separate download: `python3 snapkit.py fetch drivers`. The `.dll` and `.sys` files in it do not run on Linux.
