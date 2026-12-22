# Module 08: Complete RV32I 32-Bit Single-Cycle Processor Integration and Verification

## 1. Project Overview

This document completes **Project 1: RV32I 32-bit RISC-V Processor Design and Functional Verification** by integrating all seven previously verified modules (Modules 01–07) into a single-cycle 32-bit RV32I processor (`rtl/core/riscv_top.v`), executing real RV32I machine code, and verifying end-to-end architectural state.

---

## 2. Single-Cycle Processor Architecture

In a single-cycle RV32I processor, every instruction completes Fetch, Decode, Execute, Memory, and Writeback within a single clock cycle:

- **Combinational path:** `PC` → `Instruction Memory` → `Control Unit` / `Register File` / `Immediate Generator` → `ALU` / `Branch Compare` → `Data Memory` → `Writeback Mux`.
- **Sequential state updates (`posedge clk`):** `Program Counter`, `Register File`, and `Data Memory` stores.
- **Stall safety:** When `enable == 0`, `PC` holds and gated write enables (`rf_regwrite`, `dm_memwrite`) block duplicate register or memory writes.

---

## 3. Block Diagram

```mermaid
flowchart LR
    PC["Program Counter\n(Module 04)"] --> IMEM["Instruction Memory\n(Module 06)"]
    PC --> PC4["PC + 4 Adder"]
    PC --> AUIPCMUX["ALU Src A Mux\n(rs1 / PC for AUIPC)"]
    PC --> BRADD["Branch / JAL\nTarget Adder"]

    IMEM -->|instruction| CTRL["Control Unit\n(Module 05)"]
    IMEM -->|rs1, rs2, rd| RF["Register File\n(Module 02)"]
    IMEM -->|instruction| IMM["Immediate Generator\n(Module 03)"]

    RF -->|rs1_data| AUIPCMUX
    RF -->|rs2_data| ALUBMUX["ALU Src B Mux\n(rs2 / ImmExt)"]
    RF -->|rs1_data, rs2_data| BRCMP["Branch Comparator\n(BEQ/BNE/BLT/BGE/BLTU/BGEU)"]
    RF -->|rs2_data| DMEM["Data Memory\n(Module 07)"]

    IMM -->|imm_ext| ALUBMUX
    IMM -->|imm_ext| BRADD
    IMM -->|imm_ext| WBMUX["Writeback Mux\n(ALU / Mem / PC+4 / Imm)"]

    AUIPCMUX --> ALU["32-bit ALU\n(Module 01)"]
    ALUBMUX --> ALU
    CTRL -->|ALUControl| ALU
    CTRL -->|ImmSrc| IMM
    CTRL -->|ResultSrc| WBMUX
    CTRL -->|BranchType| BRCMP

    ALU -->|alu_result| DMEM
    ALU -->|alu_result| WBMUX
    ALU -->|alu_result & ~1| JALRMUX["Jump Target Mux\n(JAL / JALR)"]
    ALU -->|alu_zero| BRCMP

    BRADD --> JALRMUX
    BRADD -->|branch_target| PC
    JALRMUX -->|jump_target| PC
    BRCMP -->|branch_taken| PC

    DMEM -->|read_data| WBMUX
    PC4 --> WBMUX
    WBMUX -->|writeback_data| RF
```

---

## 4. Module Integration Table

| Module | File | Instance Name | Role |
| :---: | :--- | :---: | :--- |
| Module 01 | `rtl/core/alu.v` | `u_alu` | 32-bit arithmetic, logic, shift, comparison, and `Zero` flag |
| Module 02 | `rtl/core/register_file.v` | `u_regfile` | 32 × 32-bit 2R1W register file (`x0` hardwired to zero) |
| Module 03 | `rtl/core/immediate_generator.v` | `u_immgen` | I/S/B/U/J immediate extraction and sign extension |
| Module 04 | `rtl/core/program_counter.v` | `u_pc` | 32-bit PC with `reset > !enable > jump > branch > PC+4` |
| Module 05 | `rtl/control/control_unit.v` | `u_ctrl` | RV32I instruction decoder and illegal-instruction detector |
| Module 06 | `rtl/memory/instruction_memory.v` | `u_imem` | Parameterized 256 × 32-bit ROM initialized via `IMEM_INIT_FILE` |
| Module 07 | `rtl/memory/data_memory.v` | `u_dmem` | Parameterized 256 × 32-bit (1,024 B) little-endian RAM |

Modules 01–07 were **not modified** during integration.

---

## 5. Datapath Operation

Each cycle, `pc` indexes `u_imem`, which supplies the 32-bit `instruction`. `u_ctrl` decodes all control signals in parallel with `u_regfile` reads and `u_immgen` extraction. `u_alu` executes the operation or computes the effective memory/`JALR` address, `u_dmem` serves combinational loads and queues synchronous stores, and `writeback_data` is committed to `u_regfile` on the next `posedge clk` simultaneously with the `u_pc` update.

---

## 6. Instruction Fetch

- `pc` from `u_pc` drives `u_imem.pc`.
- `pc_plus4 = pc + 32'd4` computes the sequential return/next address.
- `u_imem` performs word alignment and full-width bounds checking (`address_valid`), returning RV32I `NOP` (`32'h0000_0013`) on invalid fetches.

---

## 7. Instruction Decode

Fixed RV32I bit-field slices extracted from `instruction`:
- `opcode = instruction[6:0]`
- `rd     = instruction[11:7]`
- `funct3 = instruction[14:12]`
- `rs1    = instruction[19:15]`
- `rs2    = instruction[24:20]`
- `funct7 = instruction[31:25]`

---

## 8. Register-File Operation

- Read addresses `rs1` and `rs2` feed `u_regfile`'s two asynchronous read ports.
- Write address `rd` and `writeback_data` commit on `posedge clk` when `rf_regwrite = ctrl_regwrite && !ctrl_illegal && enable`.
- Register `x0` always reads `0` and ignores writes.

---

## 9. Immediate Generation

`u_immgen` uses `ctrl_immsrc` (verified identical between Modules 03 and 05):
- `000`: I-type
- `001`: S-type
- `010`: B-type (2-byte aligned)
- `011`: U-type (`[31:12]`, lower 12 bits zero)
- `100`: J-type (2-byte aligned)

---

## 10. ALU Execution

- **Operand A mux:** `(opcode == 7'b0010111) ? pc : rs1_data` (selects `pc` for `AUIPC`, `rs1_data` for all other instructions).
- **Operand B mux:** `ctrl_alusrc ? imm_ext : rs2_data`.
- Handles R-type, I-type ALU/shifts, load/store address calculation, `AUIPC` (`PC + imm`), `JALR` (`rs1 + imm`), and branch equality (`SUB` → `alu_zero`).

---

## 11. Branch and Jump Implementation

- **Branch conditions** (using `ctrl_branchtype` = `instruction[14:12]`):
  - `BEQ` (`000`): `alu_zero`
  - `BNE` (`001`): `~alu_zero`
  - `BLT` (`100`): `$signed(rs1_data) < $signed(rs2_data)`
  - `BGE` (`101`): `$signed(rs1_data) >= $signed(rs2_data)`
  - `BLTU` (`110`): `rs1_data < rs2_data`
  - `BGEU` (`111`): `rs1_data >= rs2_data`
  Direct signed/unsigned comparisons for `BLT`/`BGE`/`BLTU`/`BGEU` prevent signed subtraction overflow errors.
- **Targets:**
  - `branch_target = pc + imm_ext` (B-type)
  - `jump_target = ctrl_jumpreg ? {alu_result[31:1], 1'b0} : (pc + imm_ext)` (`JALR` explicitly clears bit 0 per RV32I spec)
- **Control gating:** `branch_taken = ctrl_branch && branch_cond && !ctrl_illegal`; `jump_active = (ctrl_jump || ctrl_jumpreg) && !ctrl_illegal`. `u_pc` enforces `reset > !enable > jump > branch > PC+4`.

---

## 12. Data Memory Integration

- Effective byte address: `alu_result` (`rs1_data + imm_ext`).
- Store data: `rs2_data`.
- Transfer width/signedness: `funct3` (`instruction[14:12]`).
- Gated enables: `dm_memread = ctrl_memread && !ctrl_illegal`, `dm_memwrite = ctrl_memwrite && !ctrl_illegal && enable`.
- Combinational reads (`LB`, `LH`, `LW`, `LBU`, `LHU`) complete within the cycle for writeback; stores (`SB`, `SH`, `SW`) commit synchronously at `posedge clk`.

---

## 13. Result Writeback

Uses exact `ResultSrc` encoding from `control_unit.v`:
- `2'b00` (`RES_ALU`): `alu_result` (R-type, I-type ALU, `AUIPC`)
- `2'b01` (`RES_MEM`): `dmem_read_data` (`LB`, `LH`, `LW`, `LBU`, `LHU`)
- `2'b10` (`RES_PC4`): `pc_plus4` (`JAL`, `JALR`)
- `2'b11` (`RES_IMM`): `imm_ext` (`LUI`)

---

## 14. Illegal Instruction Handling

When `ctrl_illegal == 1'b1`:
- `rf_regwrite`, `dm_memwrite`, `dm_memread`, `branch_taken`, and `jump_active` are all forced to `0`.
- Registers and data memory remain unmodified.
- PC advances sequentially (`PC + 4`) with no unintended branch or jump.
- No privileged trap/CSR exception architecture is implemented (this project targets the core RV32I user-level instruction subset).

---

## 15. Program Memory Initialization

`instruction_memory.v` already supports `parameter INIT_FILE`. `riscv_top` passes `IMEM_INIT_FILE` (default `"simulation/processor_program.hex"`) directly into `u_imem`, leaving Module 06's original `simulation/instruction_memory.hex` untouched.

- `simulation/processor_program.hex` contains **60 verified RV32I instruction words** covering all 29 requested instructions, 6 taken + 6 not-taken branches, poison instructions in skipped slots (`addi x30, x30, 1`), `JAL`, `JALR` with odd target `0xED` (aligned to `0xEC`), `x0` write protection (`addi x0, x0, 123`), and a deterministic `jal x0, 0` halt loop at `0xEC`.
- A second instance (`dut_ill`) with `IMEM_INIT_FILE = ""` loads synthetic illegal instructions via testbench hierarchical write (`dut_ill.u_imem.mem[...]`), keeping `processor_program.hex` 100% pure valid RV32I.

---

## 16. Integration Testbench Design

`testbench/riscv_tb.v` verifies:
- **Reset & fetch:** Initial PC `0x00`, first fetch `addi x1, x0, 10`, sequential `PC+4`.
- **Stall/hold:** Mid-program `enable = 0` for 2 cycles holds PC and blocks register writeback (`SUB` into `x5`).
- **Cycle-level control/memory traces:** `SW`/`SB`/`SH` effective addresses and enables, `LW`/`LB`/`LBU`/`LH`/`LHU` writeback sign/zero extension, all 12 branch taken/not-taken decisions, `JAL` link address (`0xDC`), `JALR` odd ALU target (`0xED`) and link address (`0xE8`), and landing at aligned `0xEC`.
- **Final architectural state:** Strict `!==` verification of **all 32 registers (`x0`–`x31`)** and **4 data memory words (`0x00`, `0x04`, `0x08`, `0x0C`)**.
- **Illegal instruction safety (`dut_ill`):** Tests `ECALL`, `0xFFFF_FFFF`, invalid R-type `funct7`, and invalid `JALR funct3`, confirming no register/memory/control corruption.

*Hierarchical references documented:* `dut.u_regfile.registers`, `dut.u_dmem.mem`, `dut_ill.u_imem.mem`, `dut_ill.u_regfile.registers`, `dut_ill.u_dmem.mem`, and `wf_*` waveform aliases.

---

## 17. Supported Instruction List (37 decoded; 29 executed in integration hex)

- **R-type:** `ADD`, `SUB`, `AND`, `OR`, `XOR`, `SLL`, `SRL`, `SRA`, `SLT`, `SLTU`
- **I-type ALU/shifts:** `ADDI` *(plus `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI` decoded by Module 05)*
- **Upper:** `LUI`, `AUIPC`
- **Loads:** `LB`, `LH`, `LW`, `LBU`, `LHU`
- **Stores:** `SB`, `SH`, `SW`
- **Branches:** `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`
- **Jumps:** `JAL`, `JALR`

---

## 18. Actual Verification Results

- **Total integration checks:** `167`
- **Passed:** `167`
- **Failed:** `0`
- **Compilation errors:** `0`
- **Compiler warnings (standard Icarus `-Wall` array `@*` sensitivity notices, emitted once per `riscv_top` instance):**
  - `rtl/memory/instruction_memory.v:74: warning: @* is sensitive to all 256 words in array 'mem'.` (×2: `dut`, `dut_ill`)
  - `rtl/memory/data_memory.v:173: warning: @* is sensitive to all 256 words in array 'mem'.` (×2: `dut`, `dut_ill`)
- **Runtime `$readmemh` notice (expected partial load of 60 words into 256-word ROM):**
  - `WARNING: rtl/memory/instruction_memory.v:50: $readmemh(simulation/processor_program.hex): Not enough words in the file for the requested range [0:255].`
- **Simulation exit status:** `0` (`$finish called at 626000 (1ps)`)
- **Overall Status:** `ALL INTEGRATION TESTS PASSED`

*(Individual module checks from Modules 01–07 remain separate: 700/700 passing across Modules 01–07.)*

---

## 19. Compilation and Simulation Commands

Run from `D:\xilix\RISC_V_Processor`:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/riscv_sim.vvp rtl/core/alu.v rtl/core/register_file.v rtl/core/immediate_generator.v rtl/core/program_counter.v rtl/control/control_unit.v rtl/memory/instruction_memory.v rtl/memory/data_memory.v rtl/core/riscv_top.v testbench/riscv_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/riscv_sim.vvp
```

---

## 20. Waveform Analysis

- **Waveform file:** `simulation/riscv_waveform.vcd` (80,086 bytes, 5,316 lines)
- **Signals verified in VCD header:** `clk`, `reset`, `enable`, `debug_pc[31:0]`, `debug_instruction[31:0]`, `wf_opcode[6:0]`, `wf_rs1[4:0]`, `wf_rs2[4:0]`, `wf_rd[4:0]`, `wf_imm[31:0]`, `wf_alu_a[31:0]`, `wf_alu_b[31:0]`, `wf_alu_res[31:0]`, `debug_regwrite`, `debug_memread`, `debug_memwrite`, `wf_branch`, `wf_jump`, `debug_branch_taken`, `wf_mem_addr[31:0]`, `wf_mem_wd[31:0]`, `wf_mem_rd[31:0]`, `debug_writeback_data[31:0]`, `debug_illegal_instr`, `debug_alu_result[31:0]`
- **Open in GTKWave:**
  ```powershell
  D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/riscv_waveform.vcd
  ```
- **Note:** File existence, non-empty size, and header signal declarations were verified directly; visual GUI inspection in GTKWave was not performed.

---

## 21. Known Limitations

- Verified exclusively via RTL behavioral simulation in Icarus Verilog 12.0; **no** ASIC synthesis, static timing closure, FPGA implementation, or physical silicon validation has been performed.
- Single-cycle microarchitecture limits maximum clock frequency to the worst-case instruction critical path.
- Does not implement `FENCE`, `ECALL`/`EBREAK`, CSRs, interrupts/traps, privileged modes, or RISC-V extensions (`M`/`A`/`F`/`D`/`C`).
- Instruction and data memories are fixed at 256 words (1 KiB) by default without caches or MMIO peripherals.

---

## 22. Future Improvements

- Convert to a 5-stage pipeline (IF, ID, EX, MEM, WB) with hazard detection, data forwarding, and branch flush logic.
- Add RV32M (multiply/divide) and basic CSR/trap exception handling (`mtvec`, `mepc`, `mcause`).
- Add formal verification assertions and run RISC-V architectural compliance tests (`riscv-arch-test`).
- Synthesize onto an FPGA target (e.g., Xilinx Artix-7 via Vivado) for resource utilization and timing analysis.
