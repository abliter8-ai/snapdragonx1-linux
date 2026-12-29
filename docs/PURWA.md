# Lenovo IdeaCentre Mini USB4 on Snapdragon X

The changes in `kernel/path.c` apply to the Lenovo 01Q8X10 with the
`qcom,x1e80100-usb4` controller. They were tested on two Purwa systems
running the same Linux 7.3.6 build with two native rails per cable.

## Clock and receive ring startup

The device tree enabled the USB4 master but left its source at 19.2 MHz.
The Qualcomm GCC table provides 175 and 350 MHz. The driver requests
350 MHz through the clock framework and checks the result before starting
DMA. On both boards the master and aggregate AXI clocks read 349,999,951 Hz.

The controller also latches the empty RX condition when Linux enables the
ring, before the hardware accepts its first descriptor. On the three-hop
controller, the driver acknowledges that ring's pending bit after the
first successful receive post, while the tunnel is closed. It checks the
head, tail and clear-on-read mode under the NHI and ring locks. It logs
each acknowledgement. This operation never runs on normal refills and
does not change interrupt masks.

## Verification

With a matched kernel build, follow the normal kernel module installation
instructions. Check `modinfo -n thunderbolt_ibverbs` for an older copy
under `updates/`. Back up that file and the matching boot image before
replacing them. Refresh the matching initramfs if it includes the driver.
Drain clients on both peers before restarting the provider. Keep the
host controller bound.

Run these checks on both systems after the restart.

```sh
cat /sys/module/thunderbolt_ibverbs/srcversion
modinfo -F srcversion thunderbolt_ibverbs
sudo grep -E 'gcc_(usb4_0_master|aggre_usb4_0_axi)_clk ' /sys/kernel/debug/clk/clk_summary
sudo grep 'data_ready=1' /sys/kernel/debug/thunderbolt_ibverbs/peers
sudo journalctl -k -b --grep 'primed ring|RX overflow for ring'
sudo grep -E '^data_(wr_retransmit|wr_retry_exhausted|rx_repost_failed|tx_credit_stalls|rx_completed):' /sys/kernel/debug/thunderbolt_ibverbs/summary
```

Check the start time of each test. Expect two ready rails, a separate
message for each acknowledged startup condition, and zero new overflows.
Compare driver counter deltas for retries. The kernel rate-limits retry messages.

On the fork build, 18,000 bidirectional 24 KiB exchanges, 18,000 mixed
decode exchanges and 300 one-way 4 MiB transfers with 128-byte replies
passed byte comparison with zero RX overflows or retransmissions. The
one-way stress test exercised software credit backpressure. These tests
used copied RC writes, 32 outstanding descriptors per path and 256 KiB
chunks. Other controller models and DMA-BUF paths were outside this test.
