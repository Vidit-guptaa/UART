# UART
A parameterized Verilog UART subsystem with buffered transmit and receive paths. The design implements 8-E-1 framing (eight data bits, even parity, one stop bit), LSB first. The default configuration uses a 50 MHz system clock and 9600 baud.

## Architecture

```text
Application -> TX FIFO -> TX controller -> UART_tx -> tx
                                                      
Application <- RX FIFO <- write control <- UART_rx <- rx
```

`UART_SYSTEM` exposes independent serial TX and RX ports. The system testbench connects them for loopback. The receiver synchronizes the external input with two flip-flops and schedules samples using 16x timing by default.

| Module | Role |
| --- | --- |
| `Sync_FIFO` | Single clock FIFO with registered read data and valid pulse |
| `UART_tx` | Serializes a byte into an 8-E-1 frame |
| `UART_rx` | Reconstructs a frame and reports parity and framing errors |
| `UART_TX_FIFO` | Queues bytes and coordinates the transmitter |
| `UART_RX_FIFO` | Stores good frames and reports overflow |
| `UART_SYSTEM` | Integrates the transmit and receive paths |

## Interfaces

Write a byte on `tx_wr_data` with `tx_wr_en` asserted at a rising clock edge when `tx_fifo_full` is low. The controller sends queued bytes automatically. `tx_busy` describes the UART core, and `tx_fifo_empty` describes the FIFO. A controller handoff can occur between them.

Read when `rx_fifo_empty` is low by asserting `rx_rd_en` for a rising edge. The registered output is identified by `rx_rd_valid`. Frames with parity or framing errors are discarded by the RX wrapper. A good frame arriving while full is dropped and produces an `rx_overflow` pulse. Error outputs are one clock cycle pulses.

Reset is active high and asynchronous. It clears the queues and interrupts transmission.

## Repository layout

- `RTL/` contains synthesizable Verilog modules.
- `Testbench/` contains unit, integration, mismatch and waveform testbenches.
- `Waveform/` contains generated VCD traces for selected cases.

## Simulate

Install Icarus Verilog and GTKWave. From the repository root in Linux or WSL, run the system test

```bash
mkdir -p build
iverilog -g2005 -Wall -s UART_SYSTEM_tb -o build/system.vvp rtl/*.v tb/UART_SYSTEM_tb.v
vvp build/system.vvp
```

The testbench prints checks for normal loopback, RX overflow, TX full, reset and recovery. Look for any `FAIL:` messages and the final recovery PASS. These testbenches use `$finish`, so process exit status alone does not establish success.

Other benches can be compiled by selecting their top and file. For example

```bash
iverilog -g2005 -Wall -s UART_rx_tb -o build/rx.vvp rtl/*.v tb/UART_rx_tb.v
vvp build/rx.vvp
```

The baud mismatch bench currently runs TX at 9600 and RX at 10100 with byte 01. Change the testbench parameters, byte calls and expected error flags to explore other cases. A passing check at a large mismatch can depend on the data pattern.

## Configuration and limitations

`CLK_FREQ`, `BAUD_RATE`, `OVERSAMPLE`, `TX_FIFO_DEPTH` and `RX_FIFO_DEPTH` are top-level parameters. Clock dividers use integer division. Choose values that leave at least one clock per RX sampling tick and use an even oversampling factor such as 16. The receiver samples each bit once and does not use majority voting.

The FIFO rejects writes when full, including a simultaneous read and write while full. It rejects reads when empty. The RX error pulses may need sticky registers in a future software interface.

Simulation results cover the exercised cases. FPGA synthesis, timing closure, board constraints and physical serial communication still require validation on a target device.
