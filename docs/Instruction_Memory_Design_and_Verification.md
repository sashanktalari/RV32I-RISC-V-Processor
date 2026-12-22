# Module 06: RV32I Instruction Memory Design and Verification

## 1. Project Introduction

This document presents the RTL design and functional verification of **Module 06 — RV32I Instruction Memory** for the **RV32I 32-bit RISC-V Processor Design and Functional Verification** portfolio project.

---

## 2. Purpose of Instruction Memory

The Instruction Memory acts as the processor's read-only program store (ROM). It accepts the 32-bit byte-addressed `pc` from Module 04 (`program_counter`) and supplies the corresponding 32-bit RV32I instruction word to Module 05 (`control_unit`) and Module 03 (`immediate_generator`).

---

## 3. Instruction Fetch Architecture

```text
   pc [31:0] (Module 04) ──► [ instruction_memory ] ──► instruction [31:0] (to Module 03 / 05)
                              (256 x 32-bit ROM)    ──► address_valid
```

The module is **read-only during normal processor operation** — it has no clock input and no runtime write port.

---

## 4. Memory Organization

- **Word width:** 32 bits (4 bytes per instruction)
- **Default depth:** 256 words (1,024 bytes = 1 KiB)
- **Valid byte address range (default):** `32'h0000_0000` through `32'h0000_03FC` (word-aligned, step `4`)
- **Storage array:** `reg [31:0] mem [0:DEPTH-1];`

---

## 5. Module Interface

```verilog
module instruction_memory #(
    parameter integer DEPTH = 256,
    parameter integer ADDR_WIDTH = 8,
    parameter INIT_FILE = "simulation/instruction_memory.hex"
) (
    input  wire [31:0] pc,
    output reg  [31:0] instruction,
    output reg         address_valid
);
```

---

## 6. Input and Output Descriptions

| Port | Direction | Width | Description |
| :--- | :---: | :---: | :--- |
| `pc` | Input | 32-bit | Byte-addressed program counter from Module 04 |
| `instruction` | Output | 32-bit | Fetched RV32I instruction, or NOP (`32'h0000_0013`) if invalid |
| `address_valid` | Output | 1-bit | `1'b1` when `pc` is word-aligned and within memory range; `1'b0` otherwise |

---

## 7. Parameter Descriptions

| Parameter | Default | Description |
| :--- | :---: | :--- |
| `DEPTH` | `256` | Number of 32-bit instruction words in memory |
| `ADDR_WIDTH` | `8` | Bit width of word index (`2^8 = 256`) |
| `INIT_FILE` | `"simulation/instruction_memory.hex"` | Hex file path loaded via `$readmemh` (empty string skips loading) |

---

## 8. PC Byte-Address to Word-Index Conversion

RV32I instructions are 4 bytes long, so consecutive instructions reside at byte addresses `0x00`, `0x04`, `0x08`, `0x0C`, …. The lower two bits (`pc[1:0]`) select the byte within a word and must be `2'b00`. The word index is extracted as:

```verilog
word_index = pc[ADDR_WIDTH+1:2]; // pc[9:2] for default ADDR_WIDTH = 8
```

---

## 9. Address Validation

An address is valid **only** if all three conditions hold simultaneously:

1. `aligned`: `pc[1:0] == 2'b00` (4-byte word aligned)
2. `in_range`: `{2'b00, pc[31:2]} < DEPTH_U32` (prevents upper-bit **aliasing** where e.g. `0x400`, `0x800`, or `0xFFFF_0000` would otherwise wrap onto word `0`)
3. `word_index < DEPTH_U32` (bounds safety for non-power-of-two `DEPTH`)

For the default 256-word memory, `0x0000_0000`–`0x0000_03FC` (aligned) are valid; `0x0000_0400` and above are invalid.

---

## 10. Asynchronous Read Behavior

Reads are implemented combinationally inside `always @(*)`. Whenever `pc` changes, `instruction` and `address_valid` update immediately without waiting for a clock edge, matching single-cycle RV32I fetch timing.

---

## 11. Invalid Address Behavior

For misaligned (`pc[1:0] != 2'b00`) or out-of-range accesses:
- `address_valid = 1'b0`
- `instruction   = 32'h0000_0013` (RV32I `NOP` = `ADDI x0, x0, 0`)
- `mem[]` is never indexed out of bounds.

---

## 12. NOP Initialization

Before loading the hex file, all `DEPTH` entries of `mem` are explicitly initialized to `32'h0000_0013` (`NOP`). This guarantees unspecified memory locations never return `X` values during simulation.

---

## 13. `$readmemh` Initialization

```verilog
if (INIT_FILE != "") begin
    $readmemh(INIT_FILE, mem);
end
```

`$readmemh` is strictly a **simulation and FPGA ROM initialization mechanism**, not a runtime write port. During normal processor execution, instruction memory contents are immutable.

---

## 14. Demonstration Program Description (`simulation/instruction_memory.hex`)

18 verified 32-bit RV32I instruction words (8 hex digits each, one per line):

| Word | PC | Hex | Assembly | Category |
| :---: | :---: | :---: | :--- | :--- |
| 0 | `0x00` | `00A00093` | `addi x1, x0, 10` | I-type ALU |
| 1 | `0x04` | `00500113` | `addi x2, x0, 5` | I-type ALU |
| 2 | `0x08` | `002081B3` | `add x3, x1, x2` | R-type |
| 3 | `0x0C` | `40208233` | `sub x4, x1, x2` | R-type |
| 4 | `0x10` | `0020F2B3` | `and x5, x1, x2` | R-type |
| 5 | `0x14` | `0020E333` | `or x6, x1, x2` | R-type |
| 6 | `0x18` | `0020C3B3` | `xor x7, x1, x2` | R-type |
| 7 | `0x1C` | `00302023` | `sw x3, 0(x0)` | Store |
| 8 | `0x20` | `00002403` | `lw x8, 0(x0)` | Load |
| 9 | `0x24` | `00818463` | `beq x3, x8, +8` | Branch |
| 10 | `0x28` | `00209463` | `bne x1, x2, +8` | Branch |
| 11 | `0x2C` | `123454B7` | `lui x9, 0x12345` | U-type |
| 12 | `0x30` | `00010517` | `auipc x10, 0x00010` | U-type |
| 13 | `0x34` | `008000EF` | `jal x1, +8` | Jump |
| 14 | `0x38` | `00000013` | `nop` | NOP |
| 15 | `0x3C` | `00008067` | `jalr x0, 0(x1)` | JumpReg |
| 16 | `0x40` | `00000013` | `nop` | NOP |
| 17 | `0x44` | `02A00593` | `addi x11, x0, 42` | I-type ALU |

---

## 15. RTL Design Explanation

- Synthesizable Verilog-2001 with `` `timescale 1ns/1ps ``.
- Unsigned 32-bit `localparam [31:0] DEPTH_U32 = DEPTH;` ensures clean width-matched range comparisons.
- Complete `if`/`else` inside `always @(*)` assigns both `address_valid` and `instruction` in every branch, preventing inferred latches.

---

## 16. Verification Strategy

`testbench/instruction_memory_tb.v` instantiates the default 256-word memory and uses an independent reference array (`ref_mem[0:255]`) to check both `instruction` and `address_valid` with strict case inequality (`!==`) to detect `X`/`Z` values.

---

## 17. Directed Tests (50 checks)

- **Checks 001–018:** Every initialized program word (`PC = 0x00` to `0x44`).
- **Checks 019–024:** Unspecified memory entries (`0x48`, `0x4C`, `0x100`, `0x200`, `0x3F8`, and last valid address `0x3FC`) return `NOP` with `address_valid = 1`.
- **Checks 025–034:** Out-of-range and anti-aliasing checks (`0x400`, `0x404`, `0x800`, `0x1004`, `0x10000`, `0x80000000`, `0xDEAD_BEE0`, `0xFFFF_0000`, `0xFFFF_FFFC`, `0xFFFF_FFFF`).
- **Checks 035–043:** Misaligned addresses ending in `01`, `10`, `11` (`0x01`–`0x03`, `0x05`–`0x07`, `0x3FD`–`0x3FF`).
- **Checks 044–050:** Invalid→valid recovery, valid→invalid transition, repeated read stability, return to `0x00`, last init word `0x44`, and async jump to `LUI` (`0x2C`).

---

## 18. Randomized Tests (60 checks)

Deterministic fixed seed `32'h2026_1225`:
- **Checks 051–080 (30):** Random aligned in-range addresses (`0x000`–`0x3FC`).
- **Checks 081–110 (30):** Arbitrary 32-bit PCs (testing out-of-range, high-bit aliasing, and misalignment).

---

## 19. Actual Test Results

- **Total checks:** `110` (50 directed + 60 random)
- **Passed:** `110`
- **Failed:** `0`
- **Simulation exit code:** `0` (`$finish called at 1091000 (1ps)`)
- **Compiler warning (standard Icarus `-Wall`):**
  `rtl/memory/instruction_memory.v:74: warning: @* is sensitive to all 256 words in array 'mem'.`
  *(Harmless Verilog-2001 sensitivity notice when indexing a `reg` array inside `always @(*)`.)*
- **Runtime `$readmemh` notice (expected partial ROM load):**
  `WARNING: rtl/memory/instruction_memory.v:50: $readmemh(simulation/instruction_memory.hex): Not enough words in the file for the requested range [0:255].`
  *(Expected because the demo hex supplies 18 words and entries `18`–`255` are pre-initialized to `NOP`.)*
- **Compilation errors:** `0`
- **Overall Status:** `ALL TESTS PASSED`

---

## 20–21. Compilation and Simulation Commands

Run from `D:\xilix\RISC_V_Processor` (required so the relative `INIT_FILE` path resolves properly):

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/instruction_memory_sim.vvp rtl/memory/instruction_memory.v testbench/instruction_memory_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/instruction_memory_sim.vvp
```

---

## 22. GTKWave Instructions

- **Waveform file:** `simulation/instruction_memory_waveform.vcd` (28,694 bytes, 1,435 lines)
- **Signals verified in VCD header:** `pc[31:0]`, `instruction[31:0]`, `address_valid`, `exp_instruction[31:0]`, `exp_valid`, `tb_word_index[7:0]` (plus `dut.word_index[7:0]`, `dut.aligned`, `dut.in_range`)
- **Open in GTKWave:**
  ```powershell
  D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/instruction_memory_waveform.vcd
  ```
- **Note:** File existence, non-empty size, and header signal declarations were verified directly; visual GUI inspection in GTKWave was not performed.

---

## 23. Limitations and Future Processor Integration

- Only a single 18-word demonstration program is loaded; future processor integration tests will swap `INIT_FILE` with full verification programs.
- Instruction memory is purely combinational (ROM); synchronous block-RAM fetch (1-cycle latency) would be required for pipelined FPGA designs targeting BRAM inference.
- `address_valid` is exposed so future trap/exception logic in the top-level processor can detect instruction-address misalignment or fetch faults.
