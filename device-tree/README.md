# Device trees

A device tree describes one board to the kernel. These 20 come unchanged from the [base image](../downloads.json), and were built by [Jens Glathe](https://github.com/jglathe/linux_ms_dev_kit) with its 7.2 kernel. **Only the Purwa IdeaCentre Mini has been tested by us.**

`python3 snapkit.py capture --dtb device-tree/<file>` reads the firmware list from one of these, and finds those files in a Windows driver folder.

| File | Machine | Profile | Firmware folder | Name in the USB start menu |
| --- | --- | --- | --- | --- |
| `hamoa-lenovo-ideacentre-mini-01q8x10.dtb` | Lenovo IdeaCentre Mini 01Q8X10 (Hamoa) | `lenovo-ideacentre-mini-x-hamoa` | `qcom/x1e80100/LENOVO/91B6` | Try or Install Lenovo IdeaCentre Mini X Hamoa x1p64100 |
| `purwa-lenovo-ideacentre-mini-01q8x10.dtb` | Lenovo IdeaCentre Mini 01Q8X10 (Purwa) | `lenovo-ideacentre-mini-x-purwa` | `qcom/x1p42100/LENOVO/91B6` | Try or Install Lenovo IdeaCentre Mini X Purwa x126100 |
| `x126100-lenovo-ideapad-slim3.dtb` | Lenovo IdeaPad Slim 3 15Q8X10 | `lenovo-ideapad-slim-3` | `qcom/x1p42100/LENOVO/83N3` | Try or Install Lenovo Ideapad Slim 3 x126100 |
| `x1e001de-devkit-jg.dtb` | Qualcomm Technologies, Inc. X1E001DE Snapdragon Devkit for Windows (no WCN7850) | `qualcomm-dev-kit-jg` | `qcom/x1e80100/Thundercomm/DEVKIT` | Try or Snapdragon Dev Kit for Windows JG edition x1e001de |
| `x1e001de-devkit.dtb` | Qualcomm Technologies, Inc. X1E001DE Snapdragon Devkit for Windows | `qualcomm-dev-kit` | `qcom/x1e80100/Thundercomm/DEVKIT` | Try or Snapdragon Dev Kit for Windows x1e001de |
| `x1e001de-devkit_pcie3_hdmi.dtb` | Qualcomm Technologies, Inc. X1E001DE Snapdragon Devkit with PCIE3 and HDMI | None: not in the image menu | `qcom/x1e80100/Thundercomm/DEVKIT` | No entry |
| `x1e80100-medion-sprchrgd-14-s1.dtb` | Medion SPRCHRGD 14 S1 | `medion-sprchrgd-14-s1` | `qcom/x1e80100/Medion/sprchrgd-14-s1` | Try or Install Medion SPRCHRGD 14 S1 x1e80100 |
| `x1e80100-microsoft-denali-oled.dtb` | Microsoft Surface Pro 11th Edition (OLED) | `microsoft-surface-pro-11-oled` | `qcom/x1e80100/microsoft/Denali` | Try or Install Microsoft Surface Pro 11 X1E-80-100 OLED |
| `x1p42100-acer-swift-go14-01.dtb` | Acer Swift Go 14 AI (SFG14-01) | `acer-swift-go-14-ai` | `qcom/x1e80100/ACER/SFG14-01` | Try or Install Acer Swift Go 14 AI (SFG14-01) x1p42100 |
| `x1p42100-asus-vivobook-s15.dtb` | ASUS Vivobook S 15 X1P-42-100 | `asus-vivobook-x1p42100` | `qcom/x1p42100/ASUSTeK/vivobook-s15` | Try or Install ASUS Vivobook S15 x1p42100, Vivobook 14, Vivobook 16 |
| `x1p42100-hp-elitebook-6-g1q.dtb` | HP EliteBook 6 G1q 14 inch Notebook Next Gen AI PC | `hp-elitebook-6-g1q` | `qcom/x1p42100/hp/elitebook-6-g1q` | Try or Install HP Elitebook 6 G1q x1p42100 |
| `x1p42100-hp-omnibook-5.dtb` | HP OmniBook 5 | `hp-omnibook-5` | `qcom/x1p42100/hp/omnibook-5` | Try or Install HP Omnibook 5 x1p42100 |
| `x1p42100-hp-omnibook-x14.dtb` | HP Omnibook X 14-fe1 | `hp-omnibook-x14-fe1` | `qcom/x1p42100/hp/omnibook-x14` | Try or Install HP Omnibook X14-fe1 x1p4200 |
| `x1p42100-lenovo-ideapad-5-2in1.dtb` | Lenovo IdeaPad 5 2in1 14Q8X9 | `lenovo-ideapad-5-2in1` | `qcom/x1p42100/LENOVO/83GH` | Try or Install Lenovo Ideapad 5 2in1 x1p42100 |
| `x1p42100-lenovo-ideapad-slim5x-lcd.dtb` | Lenovo IdeaPad Slim 5x 14Q8X9 (LCD) | `lenovo-ideapad-slim-5x-lcd` | `qcom/x1p42100/LENOVO/83HL` | Try or Install Lenovo Ideapad Slim 5x (LCD) x1p42100 |
| `x1p42100-lenovo-ideapad-slim5x-oled.dtb` | Lenovo IdeaPad Slim 5x 14Q8X9 (OLED) | `lenovo-ideapad-slim-5x-oled` | `qcom/x1p42100/LENOVO/83HL` | Try or Install Lenovo Ideapad Slim 5x (OLED) x1p42100 |
| `x1p42100-lenovo-thinkbook-16.dtb` | Lenovo ThinkBook 16 Gen 7 QOY | None: not in the image menu | `qcom/x1p42100/LENOVO/21NH` | No entry |
| `x1p42100-microsoft-sp12in.dtb` | Surface Pro 12in 1st Edition | `microsoft-surface-pro-12-inch` | `qcom/x1p42100/Microsoft/Surface12` | Try or Install Microsoft Surface Pro 12 inch x1p42100 |
| `x1p64100-acer-swift-sf14-11.dtb` | Acer Swift 14 AI (SF14-11) | None: not in the image menu | `qcom/x1e80100/ACER/SF14-11` | No entry |
| `x1p64100-microsoft-denali.dtb` | Microsoft Surface Pro 11th Edition (LCD) | `microsoft-surface-pro-11-lcd` | `qcom/x1e80100/microsoft/Denali` | Try or Install Microsoft Surface Pro 11 X1P-64-100 LCD |

The image also holds an `-el2` version of each, for running virtual machines with KVM. We have not used those. Check the files with `shasum -a 256 -c SHA256SUMS`.

To boot, use the device tree that belongs to your kernel. `snapkit.py build` takes it from the base image for you.
