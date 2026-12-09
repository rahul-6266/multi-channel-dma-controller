# Multi-Channel DMA Controller

**Project 05 of the Advanced VLSI Engineering Portfolio 2027**

Synthesizable **4-Channel Programmable DMA Controller** (`dma_controller.v`) with priority arbitration, memory-to-memory burst transfers, wait-state backpressure (`mem_ready`), alignment/zero-length error detection, and write-1-to-clear (`W1C`) interrupts.

## Running Simulation & Lint

```bash
verilator --lint-only -Wall rtl/dma_controller.v
iverilog -g2012 -Wall -o sim_dma.vvp rtl/dma_controller.v tb/dma_tb.sv && vvp sim_dma.vvp
```

## License
MIT — see [LICENSE](LICENSE).
