# Multi-Channel DMA Controller

## 1. Project Overview
A synthesizable **4-Channel Programmable DMA Controller** (`dma_controller.v`) with priority arbitration, memory-to-memory transfers, wait-state backpressure (`mem_ready`), alignment/zero-length error detection, and write-1-to-clear (`W1C`) interrupts.

## 2. Problem Statement
SoC peripherals require autonomous memory-to-memory transfers across multiple channels without CPU intervention, while arbitrating by priority, honoring memory wait-states, and reporting configuration errors cleanly.

## 3. Architecture
- **Register Bank (`cfg_we`, `cfg_addr`):** Per-channel `SRC_ADDR`, `DST_ADDR`, `LEN`, `CTRL` (priority + enable), plus global `IRQ_STATUS` (`0x40`) and `ERR_STATUS` (`0x44`) W1C registers.
- **Priority Arbiter:** Selects highest-priority active channel (`ch_prio`, tie-broken by lowest channel index).
- **Transfer Engine:** `ST_IDLE` → `ST_READ` → `ST_WRITE` FSM honoring `mem_ready` stalls on every beat.

## 4. Block Diagram

```mermaid
flowchart LR
    CPU["CPU Config Bus (cfg_*)"] --> REGS["4-Channel Regs & W1C IRQ/ERR"]
    REGS --> ARB["Priority Arbiter"]
    ARB --> FSM["DMA Read/Write Engine"]
    FSM <-->|"mem_req / mem_ready"| MEM["System Memory"]
```

## 5. RTL Module Descriptions
- `rtl/dma_controller.v` — 4-channel DMA controller (`NUM_CH=4`, `ADDR_WIDTH=16`, `DATA_WIDTH=32`).

## 6. Design Methodology
- Synchronous register programming, combinational priority arbitration, and Verilator `-Wall` clean RTL.

## 7. Verification Methodology
- Self-checking testbench (`tb/dma_tb.sv`) with a 512-word memory model injecting 25% `mem_ready` wait-state backpressure, checking data integrity, error IRQ generation, and W1C clearing.

## 8. Test Scenarios
- Unaligned address error injection (`0x0002`) verifying `err_status` and `irq` assertion + W1C clear.
- Concurrent CH0 (priority 1, 8 words) and CH2 (priority 3, 6 words) transfers under 25% memory wait-states.

## 9. Simulation Instructions

```bash
verilator --lint-only -Wall rtl/dma_controller.v
iverilog -g2012 -Wall -o sim_dma.vvp rtl/dma_controller.v tb/dma_tb.sv && vvp sim_dma.vvp
```

## 10. Actual Results
- **Verilator Lint:** 0 warnings/errors.
- **Simulation:** `ALL MULTI-CHANNEL DMA TESTS PASSED`.

## Simulation Waveforms

![Multi-Channel DMA Controller Transfer and Arbitration Waveform](docs/waveforms/dma_transfer_arbitration.png)

*Captured from genuine Icarus Verilog simulation (`dma_tb.vcd`, `205.0–425.0 ns` window):*
- **Channel Configuration:** `cfg_we` programs source/destination/length/priority registers (`cfg_addr = 0x8..0x2C`, `0x40`) for concurrent channels.
- **DMA Read/Write FSM & Backpressure:** `state[1:0]` alternates between `0x1` (`ST_READ`) and `0x2` (`ST_WRITE`) as `mem_req` / `mem_we` transfer words from `0x0000..` (`mem_rdata = 0xA0000000..`) to `0x0200..` (`mem_wdata`), honoring `mem_ready` wait-state stalls.

## 11. Known Limitations
- Single-beat read-then-write internal buffering (`ST_READ`→`ST_WRITE`) rather than pipelined burst AXI4 master transfers; word-aligned 32-bit transfers only.

## 12. Future Improvements
- Upgrade memory master port to AXI4 burst master with internal FIFO buffering.

## 13. Tools and Versions
- **Verilator:** `5.032`
- **Icarus Verilog:** `-g2012 -Wall` (Ubuntu CI)

## 14. License
MIT — see [LICENSE](LICENSE).
