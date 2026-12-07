# Multi-Cycle RV32I RISC-V Processor & FPGA Implementation

[![Language](https://img.shields.io/badge/Language-SystemVerilog-blue.svg)]()
[![ISA](https://img.shields.io/badge/ISA-RISC--V%20RV32I-green.svg)]()
[![Target FPGA](https://img.shields.io/badge/FPGA-AMD%20Spartan--7%20(xc7s50)-orange.svg)]()
[![EDA Tool](https://img.shields.io/badge/Tools-AMD%20Vivado%20%7C%20XSim-red.svg)]()

A 32-bit multi-cycle RISC-V (`RV32I`) processor designed from scratch in **SystemVerilog**, verified against the full 38-instruction base integer ISA, and deployed onto an **AMD Spartan-7 FPGA (RealDigital Urbana Board)** with on-chip Block RAM, live 7-segment display telemetry, and non-volatile SPI Flash boot capability.

---

## 📋 Table of Contents
- [Architectural Overview](#-architectural-overview)
- [Supported RV32I Instruction Set (38 Instructions)](#-supported-rv32i-instruction-set-38-instructions)
- [Memory Subsystem & Alignment Unit](#-memory-subsystem--alignment-unit)
- [Repository Structure](#-repository-structure)
- [Simulation & Verification](#-simulation--verification)
- [FPGA Hardware Deployment (Urbana Board)](#-fpga-hardware-deployment-urbana-board)

---

## 🏗 Architectural Overview

Unlike traditional 4-to-5 state multi-cycle designs, this processor implements an **optimized 2-to-3 state FSM controller** paired with a **dedicated parallel PC adder**, minimizing Clocks Per Instruction (CPI) while avoiding structural hazards.

```text
                       ┌───────────────────────────────────────────────┐
                       │                  CONTROLLER                   │
                       │  (3-State FSM: FETCH -> EXEC_1 -> EXEC_2)     │
                       └───────────────────────┬───────────────────────┘
                                               │ Control Bus
                                               ▼
 ┌────────┐    ┌──────────────┐        ┌───────────────┐        ┌─────────────┐
 │   PC   ├───►│  Instruction │───────►│ Register File │───────►│     ALU     │
 │(+4/imm)│    │   Decoder    │        │ (32x32-bit)   │        │ (RV32I Ops) │
 └────┬───┘    └──────────────┘        └───────▲───────┘        └──────┬──────┘
      │                                        │                       │
      │ Mem Addr Mux                           │ Writeback Mux         │
      ▼                                        │                       ▼
 ┌─────────────────────────────────────────────┴───────────────────────────────┐
 │                     Load/Store Alignment Unit (lsu_align)                   │
 │              (Byte-Enable Masking & Sign/Zero Extension Logic)              │
 └─────────────────────────────────────────────┬───────────────────────────────┘
                                               │ 32-bit Data / 14-bit Word Addr
                                               ▼
                       ┌───────────────────────────────────────────────┐
                       │           64 KiB Block RAM (memsys)           │
                       │        (16,384 x 32-bit Synchronous SRAM)     │
                       └───────────────────────────────────────────────┘
```

### Key Microarchitectural Highlights
* **Optimized State Machine:**
  * **3 Clock Cycles** (`STATE_FETCH` $\rightarrow$ `STATE_EXEC_1`): R-Type, I-Type ALU, Conditional Branches, `JAL`/`JALR`, `LUI`, and `AUIPC`.
  * **5 Clock Cycles** (`STATE_FETCH` $\rightarrow$ `STATE_EXEC_1` $\rightarrow$ `STATE_EXEC_2`): Memory Loads (`LW`, `LH`, `LB`, `LHU`, `LBU`) and Stores (`SW`, `SH`, `SB`).
* **Dedicated Parallel PC Adder:** Frees the main ALU from computing `PC + 4` and branch target offsets (`PC + imm`), eliminating temporary `ALUOut` pipeline registers.
* **Single-Flag Branch Resolution:** Evaluates all 6 conditional branch instructions (`BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`) using solely the ALU Zero Flag (`flags[0]`) by dynamically configuring the ALU between `ALU_SUB`, `ALU_SLT`, and `ALU_SLTU`.
* **Register File (`32 x 32-bit`):** Asynchronous dual-read ports (`rs1`, `rs2`), synchronous write port (`rd`), and hardwired read-only `x0` register immunity.

---

## 🧩 Supported RV32I Instruction Set (38 Instructions)

| Category | Instructions | Execution States | Cycle Count |
| :--- | :--- | :---: | :---: |
| **R-Type ALU** | `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND` | `FETCH` $\rightarrow$ `EXEC_1` | 3 Cycles |
| **I-Type ALU** | `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI` | `FETCH` $\rightarrow$ `EXEC_1` | 3 Cycles |
| **Loads** | `LB`, `LH`, `LW`, `LBU`, `LHU` | `FETCH` $\rightarrow$ `EXEC_1` $\rightarrow$ `EXEC_2` | 5 Cycles |
| **Stores** | `SB`, `SH`, `SW` | `FETCH` $\rightarrow$ `EXEC_1` $\rightarrow$ `EXEC_2` | 5 Cycles |
| **Branches** | `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU` | `FETCH` $\rightarrow$ `EXEC_1` | 3 Cycles |
| **Jumps** | `JAL`, `JALR` | `FETCH` $\rightarrow$ `EXEC_1` | 3 Cycles |
| **Upper Imm** | `LUI`, `AUIPC` | `FETCH` $\rightarrow$ `EXEC_1` | 3 Cycles |
| **System / Sync** | `ECALL`, `EBREAK`, `FENCE` *(executed as safe PC+4 NOPs)* | `FETCH` $\rightarrow$ `EXEC_1` | 3 Cycles |

---

## 💾 Memory Subsystem & Alignment Unit

* **On-Chip Block RAM (`memsys`):** Synthesized using AMD/Xilinx Block Memory Generator (`64 KiB` unified instruction and data memory, organized as `16,384 x 32-bit` words).
* **Word vs. Byte Addressing:** Slices `mem_addr[15:2]` as a 14-bit word address to index the BRAM, while passing the intra-word byte offset `mem_addr[1:0]` to the Load/Store Unit.
* **Sub-Word Alignment (`lsu_align`):**
  * **Stores:** Dynamically generates native 4-bit byte-enable strobes (`write_en[3:0]`) and shifts `rs2` data onto the target byte/halfword lanes.
  * **Loads:** Extracts target bytes/halfwords from incoming 32-bit BRAM words and performs sign-extension (`LB`, `LH`) or zero-extension (`LBU`, `LHU`).

---

## 📁 Repository Structure

```text
├── rtl/
│   ├── riscv_pkg.sv          # Opcodes, funct3/funct7 constants, ALU & mux enums
│   ├── riscv_core.sv         # Top-level CPU core wrapper
│   ├── controller.sv         # 3-state FSM and combinational control decode logic
│   ├── datapath.sv           # Datapath interconnect, multiplexers, and PC logic
│   ├── alu.sv                # 32-bit Arithmetic Logic Unit & flag generation
│   ├── reg_file.sv           # 32x32-bit dual-read, single-write register file
│   ├── decoder.sv            # Instruction field extraction & immediate generation
│   ├── lsu_align.sv          # Sub-word load/store byte-masking & sign extension
│   └── memsys.sv             # Synchronous BRAM handshake wrapper (memready protocol)
├── fpga/
│   ├── urbana_top.sv         # Top-level board wrapper (clock divider, 7-seg, LEDs)
│   ├── clock_divider.sv      # 100 MHz to 100 Hz stepped execution clock divider
│   ├── seven_seg_mux.sv      # Time-multiplexed 8-digit 7-segment display controller
│   └── urbana.xdc            # Physical pin constraints for AMD Spartan-7 Urbana Board
└── tb/
    ├── reg_file_tb.sv        # Exhaustive register file & x0 immunity testbench
    └── riscv_core_tb.sv      # Full 38-instruction ISA & in-flight control verification
```

---

## 🧪 Simulation & Verification

The processor is verified using a self-checking SystemVerilog testbench (`tb/riscv_core_tb.sv`) in **AMD Vivado XSim**:

1. **In-Flight Control Validation:** Samples internal controller signals (`alu_op`, `rf_sel`, `pc_src_sel`, `jalr_sel`) mid-execution during `STATE_EXEC_1` to verify cycle-accurate control bus behavior.
2. **Boundary & Corner-Case Sweeps:**
   * Register `x0` write-immunity verification across all writeback paths.
   * Exhaustive 32-bit shift sweeps (`SLLI`, `SRLI`, `SRAI`) and signed/unsigned arithmetic overflow boundaries (`0x7FFFFFFF`, `0x80000000`).
   * Sub-word memory alignment tests (`SB`/`LB`/`LBU` across lanes 0–3; `SH`/`LH`/`LHU` across upper/lower halfwords).
   * Full 24-case conditional branch truth-table matrix and `JAL`/`JALR` subroutine call/return chains.

### Running the Simulation in Vivado
```tcl
# In Vivado Tcl Console:
launch_simulation
run all
```

---

## 🔌 FPGA Hardware Deployment (Urbana Board)

The complete SoC is synthesized and implemented on the **RealDigital Urbana Board (AMD Spartan-7 `xc7s50csga324-1`)** with non-volatile boot support via the onboard Micron `mt25ql128` Quad-SPI Flash PROM.

### On-Board Telemetry & I/O Mapping
* **Left 7-Segment Display (`DISP0`):** Displays real-time ALU/memory calculation output in hexadecimal.
* **Right 7-Segment Display (`DISP1`):** Displays the live Program Counter (`PC`) address for single-stepped visual tracing.
* **Switches & Buttons:**
  * `SW[0]`: Active-low system reset (`rst_n`).
* **Status LEDs (`LD[4:0]`):**
  * `LD[0]`: Stepped CPU Clock (`cpu_clk` @ 100 Hz)
  * `LD[1]`: Reset status (`rst_n`)
  * `LD[2]`: Memory Read Enable (`read_en`)
  * `LD[3]`: Memory Write Enable (`|write_en`)
  * `LD[4]`: Memory Handshake Ready (`memready`)