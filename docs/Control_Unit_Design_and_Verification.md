# Module 05: RV32I Control Unit Design and Verification

## 1. Project Introduction

This document details the RTL design and functional verification of **Module 05 — RV32I Control Unit** for the **RV32I 32-bit RISC-V Processor Design and Functional Verification** portfolio project.

The Control Unit decodes 32-bit RV32I instruction words into all datapath, memory, ALU, immediate-generation, and program-counter control signals using encodings directly aligned with Modules 01–04.

---

## 2. Control Unit Purpose

The Control Unit translates `opcode` (`instruction[6:0]`), `funct3` (`instruction[14:12]`), and `funct7` (`instruction[31:25]`) into the control signals that orchestrate instruction execution across the processor. It also flags invalid or unsupported encodings with `IllegalInstr = 1'b1` while guaranteeing no accidental register or memory side effects.

---

## 3. Architecture and Functionality

```text
   instruction [31:0] ──► [ RV32I Control Unit ] ──► RegWrite, MemRead, MemWrite
                          (control_unit, comb.)      ALUSrc, Branch, Jump, JumpReg
                                                     ResultSrc[1:0], ImmSrc[2:0]
                                                     ALUControl[3:0], BranchType[2:0]
                                                     IllegalInstr
```

- Purely combinational synthesizable Verilog-2001 (`always @(*)`) with `` `timescale 1ns/1ps ``.
- Fail-safe default assignments initialize every output before decoding, preventing inferred latches and ensuring `IllegalInstr = 1'b1` unless a legal instruction encoding explicitly matches.
- Supports **37 RV32I instructions** across 9 opcode groups.

---

## 4. Module Interface

```verilog
module control_unit (
    input  wire [31:0] instruction,
    output reg         RegWrite,
    output reg         MemRead,
    output reg         MemWrite,
    output reg         ALUSrc,
    output reg         Branch,
    output reg         Jump,
    output reg         JumpReg,
    output reg  [1:0]  ResultSrc,
    output reg  [2:0]  ImmSrc,
    output reg  [3:0]  ALUControl,
    output reg  [2:0]  BranchType,
    output reg         IllegalInstr
);
```

---

## 5. Description of Every Input and Output

| Signal | Direction | Width | Description |
| :--- | :---: | :---: | :--- |
| `instruction` | Input | 32-bit | 32-bit RV32I instruction word |
| `RegWrite` | Output | 1-bit | Enables register-file writeback (`Module 02`) |
| `MemRead` | Output | 1-bit | Enables data-memory read |
| `MemWrite` | Output | 1-bit | Enables data-memory write |
| `ALUSrc` | Output | 1-bit | `0` selects `rs2`; `1` selects `ImmExt` |
| `Branch` | Output | 1-bit | Asserted for conditional branch instructions |
| `Jump` | Output | 1-bit | Asserted for `JAL` |
| `JumpReg` | Output | 1-bit | Asserted for `JALR` |
| `ResultSrc` | Output | 2-bit | Selects writeback source (`ALU`, `Mem`, `PC+4`, `Imm`) |
| `ImmSrc` | Output | 3-bit | Selects immediate format (`Module 03`) |
| `ALUControl` | Output | 4-bit | Selects ALU operation (`Module 01`) |
| `BranchType` | Output | 3-bit | Carries `instruction[14:12]` for branch condition evaluation |
| `IllegalInstr` | Output | 1-bit | Asserted for unsupported/invalid encodings |

---

## 6. `ALUControl` Encoding Table (Verified Against Module 01 `alu.v`)

| `ALUControl` | Operation |
| :---: | :---: |
| `4'b0000` | `ADD` |
| `4'b0001` | `SUB` |
| `4'b0010` | `AND` |
| `4'b0011` | `OR` |
| `4'b0100` | `XOR` |
| `4'b0101` | `SLL` |
| `4'b0110` | `SRL` |
| `4'b0111` | `SRA` |
| `4'b1000` | `SLT` |
| `4'b1001` | `SLTU` |

---

## 7. `ImmSrc` Encoding Table (Verified Against Module 03 `immediate_generator.v`)

| `ImmSrc` | Format |
| :---: | :---: |
| `3'b000` | I-type |
| `3'b001` | S-type |
| `3'b010` | B-type |
| `3'b011` | U-type |
| `3'b100` | J-type |

---

## 8. `ResultSrc` Encoding Table

| `ResultSrc` | Writeback Source |
| :---: | :--- |
| `2'b00` | ALU result |
| `2'b01` | Data memory read data |
| `2'b10` | `PC + 4` (`JAL` / `JALR`) |
| `2'b11` | Immediate value (`LUI`) |

---

## 9. Supported R-Type Instructions (`opcode = 7'b0110011`)

Common outputs: `RegWrite=1`, `ALUSrc=0`, `ResultSrc=00`, `MemRead=0`, `MemWrite=0`, `IllegalInstr=0`.

| Instruction | `funct3` | `funct7` | `ALUControl` |
| :---: | :---: | :---: | :---: |
| `ADD` | `000` | `0000000` | `0000` |
| `SUB` | `000` | `0100000` | `0001` |
| `SLL` | `001` | `0000000` | `0101` |
| `SLT` | `010` | `0000000` | `1000` |
| `SLTU` | `011` | `0000000` | `1001` |
| `XOR` | `100` | `0000000` | `0100` |
| `SRL` | `101` | `0000000` | `0110` |
| `SRA` | `101` | `0100000` | `0111` |
| `OR` | `110` | `0000000` | `0011` |
| `AND` | `111` | `0000000` | `0010` |

All other `(funct3, funct7)` combinations are flagged as illegal.

---

## 10. Supported I-Type ALU Instructions (`opcode = 7'b0010011`)

Common outputs: `RegWrite=1`, `ALUSrc=1`, `ImmSrc=000`, `ResultSrc=00`, `IllegalInstr=0`.

| Instruction | `funct3` | `funct7` Validation | `ALUControl` |
| :---: | :---: | :---: | :---: |
| `ADDI` | `000` | Any (immediate) | `0000` |
| `SLTI` | `010` | Any (immediate) | `1000` |
| `SLTIU` | `011` | Any (immediate) | `1001` |
| `XORI` | `100` | Any (immediate) | `0100` |
| `ORI` | `110` | Any (immediate) | `0011` |
| `ANDI` | `111` | Any (immediate) | `0010` |
| `SLLI` | `001` | Must be `0000000` | `0101` |
| `SRLI` | `101` | Must be `0000000` | `0110` |
| `SRAI` | `101` | Must be `0100000` | `0111` |

---

## 11. Load and Store Decoding

- **Loads (`7'b0000011`):** Valid `funct3` = `000` (`LB`), `001` (`LH`), `010` (`LW`), `100` (`LBU`), `101` (`LHU`). Outputs: `RegWrite=1`, `MemRead=1`, `MemWrite=0`, `ALUSrc=1`, `ImmSrc=000`, `ALUControl=0000 (ADD)`, `ResultSrc=01`.
- **Stores (`7'b0100011`):** Valid `funct3` = `000` (`SB`), `001` (`SH`), `010` (`SW`). Outputs: `RegWrite=0`, `MemRead=0`, `MemWrite=1`, `ALUSrc=1`, `ImmSrc=001`, `ALUControl=0000 (ADD)`.

---

## 12. Branch Decoding (`opcode = 7'b1100011`)

Valid `funct3` = `000` (`BEQ`), `001` (`BNE`), `100` (`BLT`), `101` (`BGE`), `110` (`BLTU`), `111` (`BGEU`).

Outputs: `RegWrite=0`, `MemRead=0`, `MemWrite=0`, `Branch=1`, `ImmSrc=010`, `ALUSrc=0`, `ALUControl=0001 (SUB)`, `BranchType=instruction[14:12]`.

The branch condition evaluation (`==`, `!=`, `<`, `>=`) is performed by the processor datapath using `BranchType` and ALU/comparator results.

---

## 13. Jump Decoding (`JAL` and `JALR`)

- **`JAL` (`7'b1101111`):** `RegWrite=1`, `Jump=1`, `ImmSrc=100`, `ResultSrc=10` (`PC + 4`).
- **`JALR` (`7'b1100111`, `funct3 == 3'b000` only):** `RegWrite=1`, `JumpReg=1`, `ImmSrc=000`, `ALUSrc=1`, `ALUControl=0000 (ADD)`, `ResultSrc=10` (`PC + 4`). Non-zero `funct3` is flagged illegal.

---

## 14. `LUI` and `AUIPC` Decoding

- **`LUI` (`7'b0110111`):** `RegWrite=1`, `ImmSrc=011`, `ResultSrc=11` (writes `ImmExt` directly to `rd`).
- **`AUIPC` (`7'b0010111`):** `RegWrite=1`, `ImmSrc=011`, `ALUSrc=1`, `ALUControl=0000 (ADD)`, `ResultSrc=00`. The datapath must supply `PC` as ALU operand A.

---

## 15. Illegal Instruction Handling

Unsupported opcodes, invalid `funct3`, invalid `funct7`, invalid shift-immediate upper bits, and non-zero `JALR` `funct3` all produce:
- `IllegalInstr = 1'b1`
- `RegWrite = 0`, `MemRead = 0`, `MemWrite = 0`, `Branch = 0`, `Jump = 0`, `JumpReg = 0`
- Safe default values (`ALUSrc=0`, `ResultSrc=00`, `ImmSrc=000`, `ALUControl=0000`, `BranchType=000`).

---

## 16. RTL Implementation Explanation

Every output is initialized to its fail-safe illegal default at the top of `always @(*)`. `RegWrite`, `MemRead`, `MemWrite`, `Branch`, `Jump`, and `JumpReg` are asserted **only** inside fully matched legal branches (including `funct7` checks for R-type and shift-immediates). This fail-safe-by-default style ensures invalid encodings can never cause unintended register or memory writes.

---

## 17. Verification Methodology

`testbench/control_unit_tb.v` verifies all 12 outputs simultaneously on every test using strict case inequality (`!==`) to detect `X`/`Z` values:

- Reusable encoding functions (`enc_r`, `enc_i`, `enc_s`, `enc_b`, `enc_u`, `enc_j`).
- Explicit expected-control checks for all 37 supported instructions and 37 targeted illegal encodings.
- Independent reference model (`ref_decode`) checking 50 deterministic randomized instructions (`seed = 32'h2026_1224`: 30 arbitrary 32-bit words + 20 valid-opcode mixes).

---

## 18. Test Cases and Actual Results

| Category | Count | Result |
| :--- | :---: | :---: |
| R-type (`ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND`) | 10 | 10/10 PASS |
| I-type ALU (`ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI`) | 9 | 9/9 PASS |
| Loads (`LB`, `LH`, `LW`, `LBU`, `LHU`) | 5 | 5/5 PASS |
| Stores (`SB`, `SH`, `SW`) | 3 | 3/3 PASS |
| Branches (`BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`) | 6 | 6/6 PASS |
| Jumps & Upper (`JAL`, `JALR`, `LUI`, `AUIPC`) | 4 | 4/4 PASS |
| Invalid R-type `funct7` | 9 | 9/9 PASS |
| Invalid shift-immediate `funct7` | 4 | 4/4 PASS |
| Invalid Load `funct3` | 3 | 3/3 PASS |
| Invalid Store `funct3` | 5 | 5/5 PASS |
| Invalid Branch `funct3` | 2 | 2/2 PASS |
| Invalid `JALR` `funct3` (`001`–`111`) | 7 | 7/7 PASS |
| Unsupported opcodes (`0000000`, `1111111`, `ECALL`, `FENCE`, `AMO`, etc.) | 7 | 7/7 PASS |
| Deterministic randomized (30 arbitrary + 20 valid-opcode mix) | 50 | 50/50 PASS |

### Actual Simulation Summary

- **Compiler warnings:** `0` (`-g2012 -Wall`)
- **Compiler errors:** `0`
- **Directed tests:** `74`
- **Random tests:** `50`
- **Total checks:** `124`
- **Passed:** `124`
- **Failed:** `0`
- **Simulation exit code:** `0` (`$finish called at 1240000 (1ps)`)
- **Overall Status:** `ALL TESTS PASSED`

---

## 19. Compilation and Simulation Commands

From `D:\xilix\RISC_V_Processor`:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/control_unit_sim.vvp rtl/control/control_unit.v testbench/control_unit_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/control_unit_sim.vvp
```

---

## 20. Waveform Generation and GTKWave Instructions

- **File:** `simulation/control_unit_waveform.vcd` (56,695 bytes, 2,771 lines)
- **Exposed signals verified in header:** `instruction[31:0]`, `RegWrite`, `MemRead`, `MemWrite`, `ALUSrc`, `Branch`, `Jump`, `JumpReg`, `ResultSrc[1:0]`, `ImmSrc[2:0]`, `ALUControl[3:0]`, `BranchType[2:0]`, `IllegalInstr`
- **Open in GTKWave:**
  ```powershell
  D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/control_unit_waveform.vcd
  ```
- **Note:** File existence, non-empty size, and header signal declarations were verified directly; visual GUI inspection in GTKWave was not performed.

---

## 21. Limitations and Future Processor Integration

- `SYSTEM` (`ECALL`/`EBREAK`/CSR), `FENCE`, and non-base extensions (`M`/`A`/`C`/`F`) are intentionally flagged as `IllegalInstr = 1'b1`.
- Load/store transfer width and sign-extension (`LB`/`LH`/`LW`/`LBU`/`LHU`, `SB`/`SH`/`SW`) will be decoded using `instruction[14:12]` at the data-memory interface during integration.
- `AUIPC` requires a mux in the top-level datapath selecting `PC` as ALU operand A.
- Only RTL behavioral simulation has been performed; synthesis and timing analysis remain pending.
