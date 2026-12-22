# RV32I 32-bit RISC-V Processor Design and Functional Verification

A portfolio VLSI project implementing and verifying a 32-bit RV32I RISC-V processor in synthesizable Verilog HDL.

## Current Development Stage

- **Progress:** **8 / 8 modules completed — Project 1 Complete**
- **Completed:**
  - Module 01 — 32-bit ALU (`rtl/core/alu.v`)
  - Module 02 — 32 × 32-bit Register File (`rtl/core/register_file.v`)
  - Module 03 — RV32I Immediate Generator (`rtl/core/immediate_generator.v`)
  - Module 04 — 32-bit Program Counter (`rtl/core/program_counter.v`)
  - Module 05 — RV32I Control Unit (`rtl/control/control_unit.v`)
  - Module 06 — RV32I Instruction Memory (`rtl/memory/instruction_memory.v`)
  - Module 07 — RV32I 32-bit Data Memory (`rtl/memory/data_memory.v`)
  - Module 08 — Single-Cycle RV32I Processor Integration (`rtl/core/riscv_top.v`)
- **Verification totals:** **700/700** individual module checks + **167/167** full processor integration checks passed (0 failed)

## Tools Used

- **Simulation:** Icarus Verilog 12.0 (`iverilog`, `vvp`)
- **Waveform Viewing:** GTKWave 3.3 (`gtkwave`)

## Project Structure

```text
RISC_V_Processor/
├── rtl/
│   ├── core/
│   │   ├── alu.v                          # Module 01 (Implemented & Verified)
│   │   ├── register_file.v                # Module 02 (Implemented & Verified)
│   │   ├── immediate_generator.v          # Module 03 (Implemented & Verified)
│   │   ├── program_counter.v              # Module 04 (Implemented & Verified)
│   │   └── riscv_top.v                    # Module 08 (Implemented & Verified)
│   ├── control/
│   │   └── control_unit.v                 # Module 05 (Implemented & Verified)
│   └── memory/
│       ├── instruction_memory.v           # Module 06 (Implemented & Verified)
│       └── data_memory.v                  # Module 07 (Implemented & Verified)
├── testbench/
│   ├── alu_tb.v                           # Self-checking ALU testbench
│   ├── register_file_tb.v                 # Self-checking Register File testbench
│   ├── immediate_generator_tb.v           # Self-checking Immediate Generator testbench
│   ├── program_counter_tb.v               # Self-checking Program Counter testbench
│   ├── control_unit_tb.v                  # Self-checking Control Unit testbench
│   ├── instruction_memory_tb.v            # Self-checking Instruction Memory testbench
│   ├── data_memory_tb.v                   # Self-checking Data Memory testbench
│   └── riscv_tb.v                         # Full processor integration testbench
├── simulation/
│   ├── alu_sim.vvp                        # Compiled ALU simulation
│   ├── alu_waveform.vcd                   # ALU VCD waveform dump
│   ├── register_file_sim.vvp              # Compiled Register File simulation
│   ├── register_file_waveform.vcd         # Register File VCD waveform dump
│   ├── immediate_generator_sim.vvp        # Compiled Immediate Generator simulation
│   ├── immediate_generator_waveform.vcd   # Immediate Generator VCD waveform dump
│   ├── program_counter_sim.vvp            # Compiled Program Counter simulation
│   ├── program_counter_waveform.vcd       # Program Counter VCD waveform dump
│   ├── control_unit_sim.vvp               # Compiled Control Unit simulation
│   ├── control_unit_waveform.vcd          # Control Unit VCD waveform dump
│   ├── instruction_memory.hex             # Module 06 18-word RV32I demo program
│   ├── instruction_memory_sim.vvp         # Compiled Instruction Memory simulation
│   ├── instruction_memory_waveform.vcd    # Instruction Memory VCD waveform dump
│   ├── data_memory_sim.vvp                # Compiled Data Memory simulation
│   ├── data_memory_waveform.vcd           # Data Memory VCD waveform dump
│   ├── processor_program.hex              # Module 08 60-word integration program
│   ├── riscv_sim.vvp                      # Compiled full processor simulation
│   └── riscv_waveform.vcd                 # Full processor VCD waveform dump
├── docs/
│   ├── ALU_Design_and_Verification.md
│   ├── Register_File_Design_and_Verification.md
│   ├── Immediate_Generator_Design_and_Verification.md
│   ├── Program_Counter_Design_and_Verification.md
│   ├── Control_Unit_Design_and_Verification.md
│   ├── Instruction_Memory_Design_and_Verification.md
│   ├── Data_Memory_Design_and_Verification.md
│   └── Processor_Integration_Design_and_Verification.md
└── README.md
```

## Implemented Functionality: Module 01 — 32-bit ALU

The combinational ALU (`rtl/core/alu.v`) accepts two 32-bit operands (`A`, `B`) and a 4-bit selector (`ALU_Sel`), and drives a 32-bit `Result` and 1-bit `Zero` flag:

| `ALU_Sel` | Operation | Description |
| :---: | :---: | :--- |
| `0000` | `ADD` | Addition (`A + B`) |
| `0001` | `SUB` | Subtraction (`A - B`) |
| `0010` | `AND` | Bitwise AND (`A & B`) |
| `0011` | `OR` | Bitwise OR (`A \| B`) |
| `0100` | `XOR` | Bitwise XOR (`A ^ B`) |
| `0101` | `SLL` | Logical left shift (`A << B[4:0]`) |
| `0110` | `SRL` | Logical right shift (`A >> B[4:0]`) |
| `0111` | `SRA` | Arithmetic right shift (`$signed(A) >>> B[4:0]`) |
| `1000` | `SLT` | Signed less-than comparison |
| `1001` | `SLTU` | Unsigned less-than comparison |
| Others | `DEFAULT` | Outputs `32'd0` (`Zero = 1`) |

Detailed design notes and verification results are available in [`docs/ALU_Design_and_Verification.md`](docs/ALU_Design_and_Verification.md).

## How to Compile and Run the ALU Testbench

From the project root directory (`D:\xilix\RISC_V_Processor`):

```powershell
# Compile
iverilog -g2012 -Wall -o simulation/alu_sim.vvp rtl/core/alu.v testbench/alu_tb.v

# Simulate
vvp simulation/alu_sim.vvp

# View waveform in GTKWave
gtkwave simulation/alu_waveform.vcd
```

If `iverilog` / `gtkwave` are not on your shell `PATH`, invoke them directly:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/alu_sim.vvp rtl/core/alu.v testbench/alu_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/alu_sim.vvp
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/alu_waveform.vcd
```

## Implemented Functionality: Module 02 — 32 × 32-bit Register File

The RV32I general-purpose register file (`rtl/core/register_file.v`) implements 32 registers × 32 bits (`x0`–`x31`) with a **2R1W** architecture:

- **Two asynchronous read ports:** `ReadData1` and `ReadData2` reflect `ReadReg1` and `ReadReg2` immediately via continuous assignments (no clock edge required).
- **One synchronous write port:** Writes `WriteData` to `WriteReg` on `posedge clk` only when `RegWrite` is high and `WriteReg != 5'd0`.
- **Hardwired zero (`x0`):** Permanently reads `32'h0000_0000`; writes to `x0` are ignored.
- **Active-high synchronous reset:** Clears `x0`–`x31` to zero at `posedge clk`.

Detailed design notes and verification results are available in [`docs/Register_File_Design_and_Verification.md`](docs/Register_File_Design_and_Verification.md).

## How to Compile and Run the Register File Testbench

From the project root directory (`D:\xilix\RISC_V_Processor`):

```powershell
# Compile
iverilog -g2012 -Wall -o simulation/register_file_sim.vvp rtl/core/register_file.v testbench/register_file_tb.v

# Simulate
vvp simulation/register_file_sim.vvp

# View waveform in GTKWave
gtkwave simulation/register_file_waveform.vcd
```

If `iverilog` / `gtkwave` are not on your shell `PATH`, invoke them directly:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/register_file_sim.vvp rtl/core/register_file.v testbench/register_file_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/register_file_sim.vvp
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/register_file_waveform.vcd
```

- **Waveform location:** `simulation/register_file_waveform.vcd`

## Implemented Functionality: Module 03 — RV32I Immediate Generator

The combinational immediate generator (`rtl/core/immediate_generator.v`) decodes and sign-extends (or zero-pads) immediates from 32-bit RV32I instructions across all five immediate formats:

| `ImmSrc` | Format | Description |
| :---: | :---: | :--- |
| `000` | I-type | 12-bit signed immediate (`inst[31:20]`), sign-extended to 32 bits |
| `001` | S-type | 12-bit signed immediate (`{inst[31:25], inst[11:7]}`), sign-extended |
| `010` | B-type | 13-bit signed 2-byte aligned branch offset (`imm[11] = inst[7]`) |
| `011` | U-type | Upper 20-bit immediate (`{inst[31:12], 12'b0}`) |
| `100` | J-type | 21-bit signed 2-byte aligned jump offset (`imm[11] = inst[20]`) |
| Others | Default | Outputs `32'd0` |

Detailed design notes and verification results are available in [`docs/Immediate_Generator_Design_and_Verification.md`](docs/Immediate_Generator_Design_and_Verification.md).

## How to Compile and Run the Immediate Generator Testbench

From the project root directory (`D:\xilix\RISC_V_Processor`):

```powershell
# Compile
iverilog -g2012 -Wall -o simulation/immediate_generator_sim.vvp rtl/core/immediate_generator.v testbench/immediate_generator_tb.v

# Simulate
vvp simulation/immediate_generator_sim.vvp

# View waveform in GTKWave
gtkwave simulation/immediate_generator_waveform.vcd
```

If `iverilog` / `gtkwave` are not on your shell `PATH`, invoke them directly:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/immediate_generator_sim.vvp rtl/core/immediate_generator.v testbench/immediate_generator_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/immediate_generator_sim.vvp
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/immediate_generator_waveform.vcd
```

- **Waveform location:** `simulation/immediate_generator_waveform.vcd`

## Implemented Functionality: Module 04 — 32-bit Program Counter

The synchronous 32-bit Program Counter (`rtl/core/program_counter.v`) drives RV32I instruction fetch addressing with strict control priority (`reset` > `!enable` > `jump` > `branch` > `pc + 4`), active-high synchronous reset, stall/hold via `enable`, unmodified branch/jump target loading, and modulo 2³² wraparound.

- **RTL file:** `rtl/core/program_counter.v`
- **Testbench:** `testbench/program_counter_tb.v`
- **Verification result:** 78/78 self-checking tests passed (0 warnings, 0 failed)
- **Waveform location:** `simulation/program_counter_waveform.vcd`
- **Documentation:** [`docs/Program_Counter_Design_and_Verification.md`](docs/Program_Counter_Design_and_Verification.md)

## How to Compile and Run the Program Counter Testbench

From the project root directory (`D:\xilix\RISC_V_Processor`):

```powershell
# Compile
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/program_counter_sim.vvp rtl/core/program_counter.v testbench/program_counter_tb.v

# Simulate
D:\xilix\iverilog\bin\vvp.exe simulation/program_counter_sim.vvp

# View waveform in GTKWave
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/program_counter_waveform.vcd
```

### Module 05 — RV32I Control Unit

The combinational RV32I Control Unit (`rtl/control/control_unit.v`) decodes 37 RV32I instructions using exact `ALUControl` (Module 01) and `ImmSrc` (Module 03) encodings, with fail-safe illegal instruction detection (`IllegalInstr = 1` keeps all side-effect signals deasserted):

- **Supported instruction groups:** R-type (10), I-type ALU/shifts (9), Loads (5), Stores (3), Branches (6), `JAL`, `JALR`, `LUI`, and `AUIPC`.
- **RTL file:** `rtl/control/control_unit.v`
- **Testbench file:** `testbench/control_unit_tb.v`
- **Simulation file:** `simulation/control_unit_sim.vvp`
- **Waveform location:** `simulation/control_unit_waveform.vcd`
- **Documentation:** [`docs/Control_Unit_Design_and_Verification.md`](docs/Control_Unit_Design_and_Verification.md)
- **Verification result:** 124/124 checks passed (74 directed + 50 random; 0 warnings, 0 failed)

```powershell
# Compile
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/control_unit_sim.vvp rtl/control/control_unit.v testbench/control_unit_tb.v

# Simulate
D:\xilix\iverilog\bin\vvp.exe simulation/control_unit_sim.vvp

# View waveform in GTKWave
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/control_unit_waveform.vcd
```

### Module 06 — RV32I Instruction Memory

Parameterized, read-only, asynchronously read 32-bit instruction memory (`rtl/memory/instruction_memory.v`) with word alignment and range checking (no high-address aliasing), returning RV32I `NOP` (`32'h0000_0013`) and `address_valid = 0` on invalid fetches:

- **Memory width and depth:** 32-bit words, default `DEPTH = 256` (`ADDR_WIDTH = 8`, valid range `0x0000_0000`–`0x0000_03FC`)
- **Addressing method:** Word-indexed `pc[ADDR_WIDTH+1:2]` with `pc[1:0] == 2'b00` and `{2'b00, pc[31:2]} < DEPTH`
- **Initialization file:** `simulation/instruction_memory.hex` (18 RV32I instructions; remaining locations default to `NOP`)
- **RTL location:** `rtl/memory/instruction_memory.v`
- **Testbench location:** `testbench/instruction_memory_tb.v`
- **Simulation location:** `simulation/instruction_memory_sim.vvp`
- **Waveform location:** `simulation/instruction_memory_waveform.vcd`
- **Documentation location:** [`docs/Instruction_Memory_Design_and_Verification.md`](docs/Instruction_Memory_Design_and_Verification.md)
- **Verification result:** 110/110 checks passed (50 directed + 60 random; 0 failed)

```powershell
# Compile (from project root)
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/instruction_memory_sim.vvp rtl/memory/instruction_memory.v testbench/instruction_memory_tb.v

# Simulate
D:\xilix\iverilog\bin\vvp.exe simulation/instruction_memory_sim.vvp

# View waveform in GTKWave
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/instruction_memory_waveform.vcd
```

### Module 07 — RV32I 32-bit Data Memory

Parameterized, byte-addressable, little-endian 32-bit data memory (`rtl/memory/data_memory.v`) with strict alignment, full-width range checking (no high-address aliasing), unsupported `funct3` rejection, and simultaneous `MemRead`/`MemWrite` protection:

- **Supported instructions:** `LB`, `LH`, `LW`, `LBU`, `LHU`, `SB`, `SH`, `SW`
- **Memory capacity:** Default `DEPTH = 256` words × 32 bits = **1,024 bytes** (`0x0000_0000`–`0x0000_03FF`)
- **RTL file:** `rtl/memory/data_memory.v`
- **Testbench file:** `testbench/data_memory_tb.v` (independent byte-array reference model)
- **Verification coverage:** Initialization, little-endian byte lanes, sign/zero extension, alignment rejection, boundaries & anti-aliasing, invalid `funct3`/conflict/idle handling, lane preservation, and randomized stress testing
- **Verification result:** **194/194 checks passed** (104 directed + 90 random; 0 failed)
- **Simulation outputs:** `simulation/data_memory_sim.vvp`, `simulation/data_memory_waveform.vcd`
- **Documentation:** [`docs/Data_Memory_Design_and_Verification.md`](docs/Data_Memory_Design_and_Verification.md)

```powershell
# Compile (from project root)
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/data_memory_sim.vvp rtl/memory/data_memory.v testbench/data_memory_tb.v

# Simulate
D:\xilix\iverilog\bin\vvp.exe simulation/data_memory_sim.vvp

# View waveform in GTKWave
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/data_memory_waveform.vcd
```

### Module 08 — Single-Cycle RV32I Processor Integration

Integrates all seven verified modules (`program_counter`, `instruction_memory`, `control_unit`, `register_file`, `immediate_generator`, `alu`, `data_memory`) into a working single-cycle 32-bit RV32I processor (`rtl/core/riscv_top.v`):

- **Supported instruction categories:** R-type (10), I-type ALU/shifts (9), Loads (`LB`/`LH`/`LW`/`LBU`/`LHU`), Stores (`SB`/`SH`/`SW`), Branches (`BEQ`/`BNE`/`BLT`/`BGE`/`BLTU`/`BGEU`), `JAL`, `JALR` (bit 0 cleared), `LUI`, and `AUIPC`.
- **Top module location:** `rtl/core/riscv_top.v`
- **Integration testbench:** `testbench/riscv_tb.v`
- **Integration program:** `simulation/processor_program.hex` (60 verified RV32I instructions)
- **Simulation output:** `simulation/riscv_sim.vvp`
- **Waveform output:** `simulation/riscv_waveform.vcd`
- **Documentation:** [`docs/Processor_Integration_Design_and_Verification.md`](docs/Processor_Integration_Design_and_Verification.md)
- **Verification result:** **167/167 integration checks passed** (0 failed; kept separate from the 700 individual-module checks)

```powershell
# Compile (from project root)
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/riscv_sim.vvp rtl/core/alu.v rtl/core/register_file.v rtl/core/immediate_generator.v rtl/core/program_counter.v rtl/control/control_unit.v rtl/memory/instruction_memory.v rtl/memory/data_memory.v rtl/core/riscv_top.v testbench/riscv_tb.v

# Simulate
D:\xilix\iverilog\bin\vvp.exe simulation/riscv_sim.vvp

# View waveform in GTKWave
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/riscv_waveform.vcd
```

## Verification Status

| Module | Testbench | Compiler Warnings | Tests Passed | Tests Failed | Status |
| :--- | :--- | :---: | :---: | :---: | :---: |
| Module 01: 32-bit ALU | `testbench/alu_tb.v` | 0 | 38 | 0 | PASS |
| Module 02: 32 × 32-bit Register File | `testbench/register_file_tb.v` | 0 | 93 | 0 | PASS |
| Module 03: RV32I Immediate Generator | `testbench/immediate_generator_tb.v` | 0 | 63 | 0 | PASS |
| Module 04: 32-bit Program Counter | `testbench/program_counter_tb.v` | 0 | 78 | 0 | PASS |
| Module 05: RV32I Control Unit | `testbench/control_unit_tb.v` | 0 | 124 | 0 | PASS |
| Module 06: RV32I Instruction Memory | `testbench/instruction_memory_tb.v` | 1 (array `@*` note) | 110 | 0 | PASS |
| Module 07: RV32I 32-bit Data Memory | `testbench/data_memory_tb.v` | 1 (array `@*` note) | 194 | 0 | PASS |
| **Individual Modules Subtotal (01–07)** | — | — | **700** | **0** | **PASS** |
| **Module 08: Full Processor Integration** | `testbench/riscv_tb.v` | 4 (2× IMEM/DMEM `@*` notes) | **167** | **0** | **PASS** |
