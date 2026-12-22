# Module 07: RV32I 32-Bit Data Memory Design and Verification

## 1. Project Overview

This document details the RTL design and functional verification of **Module 07 — RV32I 32-bit Data Memory** for the **RV32I 32-bit RISC-V Processor Design and Functional Verification** portfolio project.

The module implements byte-addressable, little-endian RAM supporting all eight standard RV32I load/store instructions (`LB`, `LH`, `LW`, `LBU`, `LHU`, `SB`, `SH`, `SW`) with strict alignment, range, and request validation.

---

## 2. Data Memory Architecture

```text
   address [31:0]    ──┐
   write_data [31:0] ──┤
   funct3 [2:0]      ──┼──► [   RV32I Data Memory   ] ──► read_data [31:0] (comb.)
   MemRead           ──┤    (256 x 32-bit = 1024 B)   ──► address_valid    (comb.)
   MemWrite          ──┤     sync store @ posedge clk
   clk (posedge)     ──┘
```

- **Reads:** Combinational (asynchronous); returns `32'h0000_0000` when `MemRead == 0` or the request is invalid.
- **Writes:** Synchronous at `posedge clk`; modifies only the addressed byte lane(s) and ignores invalid, misaligned, out-of-range, or conflicting (`MemRead && MemWrite`) requests.
- **Validation:** Combinational `address_valid` flag asserts strictly when an active request is legal, aligned, in range, and conflict-free.

---

## 3. RTL Module Interface

```verilog
module data_memory #(
    parameter integer DEPTH = 256,
    parameter integer ADDR_WIDTH = 8
) (
    input  wire        clk,
    input  wire        MemRead,
    input  wire        MemWrite,
    input  wire [2:0]  funct3,
    input  wire [31:0] address,
    input  wire [31:0] write_data,
    output reg  [31:0] read_data,
    output reg         address_valid
);
```

| Port | Direction | Width | Description |
| :--- | :---: | :---: | :--- |
| `clk` | Input | 1-bit | Clock for synchronous stores (`posedge clk`) |
| `MemRead` | Input | 1-bit | Active-high load request enable |
| `MemWrite` | Input | 1-bit | Active-high store request enable |
| `funct3` | Input | 3-bit | RV32I load/store width and signedness selector |
| `address` | Input | 32-bit | Byte address |
| `write_data` | Input | 32-bit | Store data (byte/halfword taken from LSBs) |
| `read_data` | Output | 32-bit | Loaded data (`0` when inactive or invalid) |
| `address_valid` | Output | 1-bit | `1` when active request is valid, aligned, and in range |

---

## 4. Memory Organization and Capacity

- **Parameterized array:** `reg [31:0] mem [0:DEPTH-1];`
- **Default depth:** `DEPTH = 256` words (`ADDR_WIDTH = 8`)
- **Word width:** 32 bits (4 bytes)
- **Total capacity:** `256 × 4 = 1,024 bytes`
- **Valid byte address range (default):** `0x0000_0000`–`0x0000_03FF`
- **Initialization:** An `initial` loop clears all `DEPTH` words to `32'h0000_0000` for deterministic simulation (memory is not cleared on clock cycles).

---

## 5. Little-Endian Byte Ordering

Within each 32-bit word `mem[word_index]` (`word_index = address[ADDR_WIDTH+1:2]`):

| `address[1:0]` | Word Bits | Meaning |
| :---: | :---: | :--- |
| `2'b00` | `[7:0]` | Byte lane 0 (LSB, lowest byte address) |
| `2'b01` | `[15:8]` | Byte lane 1 |
| `2'b10` | `[23:16]` | Byte lane 2 |
| `2'b11` | `[31:24]` | Byte lane 3 (MSB, highest byte address) |

Storing `0x1122_3344` at `0x0000_0000` places `0x44` at `0x000`, `0x33` at `0x001`, `0x22` at `0x002`, and `0x11` at `0x003`.

---

## 6. Load Instruction Implementation

| `funct3` | Instruction | Width | Extension | Alignment Rule |
| :---: | :---: | :---: | :--- | :--- |
| `000` | `LB` | 8-bit | Sign-extended | Any byte address |
| `001` | `LH` | 16-bit | Sign-extended | `address[0] == 1'b0` |
| `010` | `LW` | 32-bit | Full word | `address[1:0] == 2'b00` |
| `100` | `LBU` | 8-bit | Zero-extended | Any byte address |
| `101` | `LHU` | 16-bit | Zero-extended | `address[0] == 1'b0` |
| `011`, `110`, `111` | Invalid | — | Returns `0`, `address_valid = 0` | Rejected |

When `MemRead == 0` or the request is invalid, `read_data = 32'h0000_0000`.

---

## 7. Store Instruction Implementation

| `funct3` | Instruction | Bytes Modified | Alignment Rule |
| :---: | :---: | :--- | :--- |
| `000` | `SB` | 1 byte (`write_data[7:0]`) | Any byte address |
| `001` | `SH` | 2 bytes (`write_data[15:0]`) | `address[0] == 1'b0` |
| `010` | `SW` | 4 bytes (`write_data[31:0]`) | `address[1:0] == 2'b00` |
| `011`–`111` | Invalid | None (ignored) | Rejected |

Stores occur strictly at `posedge clk` only when `valid_write` is asserted. All unaffected byte lanes remain unchanged.

---

## 8. Sign Extension and Zero Extension

- **`LB`:** `{{24{selected_byte[7]}}, selected_byte}` (`0x80` → `0xFFFF_FF80`, `0x7F` → `0x0000_007F`)
- **`LBU`:** `{24'h000000, selected_byte}` (`0x80` → `0x0000_0080`, `0xFF` → `0x0000_00FF`)
- **`LH`:** `{{16{selected_half[15]}}, selected_half}` (`0x8000` → `0xFFFF_8000`, `0x7FFF` → `0x0000_7FFF`)
- **`LHU`:** `{16'h0000, selected_half}` (`0x8000` → `0x0000_8000`, `0xFFFF` → `0x0000_FFFF`)

---

## 9. Address Alignment and Validation

| Condition | Requirement |
| :--- | :--- |
| Valid Load | `MemRead && !MemWrite && in_word_range && word_idx_ok && load_aligned && load_funct3_ok` |
| Valid Store | `MemWrite && !MemRead && in_word_range && word_idx_ok && store_aligned && store_funct3_ok` |
| Simultaneous R+W | `MemRead && MemWrite` → `address_valid = 0`, `read_data = 0`, **no store** |
| Idle | `!MemRead && !MemWrite` → `address_valid = 0`, `read_data = 0` |

Full-width range checking (`{2'b00, address[31:2]} < DEPTH_U32`) prevents upper-bit truncation and high-address aliasing.

---

## 10. Boundary Protection

| Access Example | Valid? | Reason |
| :--- | :---: | :--- |
| Byte at `0x0000_03FF` | Yes | Last valid byte inside word 255 |
| Halfword at `0x0000_03FE` | Yes | Aligned bytes `0x3FE`–`0x3FF` |
| Halfword at `0x0000_03FF` | No | Misaligned & would cross boundary |
| Word at `0x0000_03FC` | Yes | Aligned bytes `0x3FC`–`0x3FF` |
| Word at `0x0000_03FD` | No | Misaligned & would cross boundary |
| Any access at `0x0000_0400` | No | Out of range |
| Store to `0x0000_0800` / `0xFFFF_0000` | No | Out of range (no aliasing into `0x000`) |

---

## 11. Synthesizability Considerations

- Pure synthesizable Verilog-2001 with `` `timescale 1ns/1ps ``.
- Synchronous stores use non-blocking assignments (`<=`) inside `always @(posedge clk)`.
- Combinational reads pre-assign defaults to all outputs (`read_data`, `address_valid`, `selected_*`), avoiding inferred latches.
- Single driver per signal; no invalid array indexing; compatible with Icarus Verilog 12.0.
- The `initial` loop is used for deterministic simulation initialization and FPGA power-up RAM initialization.

---

## 12. Testbench Architecture

`testbench/data_memory_tb.v` uses an **independent byte-array golden reference model** (`reg [7:0] ref_bytes [0:1023]`), completely decoupled from the DUT's 32-bit word array:

- Independent validation functions (`ref_is_valid_load`, `ref_is_valid_store`).
- Unified `exec_and_check` task applying stimulus at `negedge clk`, checking combinational outputs after `#1` using strict case inequality (`!==`), clocking `posedge clk` for synchronous stores, and updating `ref_bytes` only on valid stores.
- Nonzero exit (`$fatal(1, ...)`) if any test fails.
- Deterministic clock (`10 ns` period) and fixed random seed (`32'h2026_1226`).

---

## 13. Directed Verification Tests (104 checks)

- **Initialization (10):** `LW`/`LB`/`LBU`/`LH`/`LHU` across low, mid, and boundary addresses read `0`.
- **Stores & little-endian byte lanes (24):** `SW` at `0x000`, `SB` across all 4 lanes at `0x004`–`0x007`, `SH` at both alignments at `0x008`/`0x00A`, overwrite preservation checks.
- **Load sign/zero extension (16):** `LB`/`LBU` (`0x00`, `0x7F`, `0x80`, `0xFF`), `LH`/`LHU` (`0x7FFF`, `0x8000`), `LW` (`0xDEAD_BEEF`).
- **Misalignment rejection (18):** Misaligned `LH`/`LHU`/`LW` loads, misaligned `SH`/`SW` stores, plus word integrity checks confirming memory stayed intact.
- **Boundary & anti-aliasing (20):** `0x3FC`/`0x3FE`/`0x3FF`, boundary-crossing `SH`/`LH` at `0x3FF`, `0x400`/`0x800`/`0x10000`/`0x80000000`/`0xFFFF_FFFC`/`0xFFFF_FFFF`, plus `0x000` integrity check.
- **Invalid `funct3`, conflict & idle (16):** Unsupported load/store `funct3`, simultaneous `MemRead && MemWrite` (`SB`/`SH`/`SW`), idle requests with/without `write_data`, plus `0x000` integrity check.

---

## 14. Randomized Verification Tests (90 checks)

- **80 deterministic randomized operations** (`seed = 32'h2026_1226`) mixing random valid-range loads/stores, aligned `SW`/`LW`, and intentionally invalid/out-of-range/conflict/high-address stress transactions.
- **10 final word-integrity readbacks** across `0x000`, `0x004`, `0x008`, `0x010`, `0x018`, `0x100`, `0x200`, `0x300`, `0x3F8`, and `0x3FC`.

---

## 15. Compilation and Simulation Commands

Run from `D:\xilix\RISC_V_Processor`:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/data_memory_sim.vvp rtl/memory/data_memory.v testbench/data_memory_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/data_memory_sim.vvp
```

---

## 16. Actual Test Results

- **Directed tests:** `104`
- **Random tests:** `90`
- **Total checks:** `194`
- **Passed:** `194`
- **Failed:** `0`
- **Compilation errors:** `0`
- **Compiler warning (standard Icarus `-Wall` notice for Verilog-2001 `always @(*)` indexing a `reg` array):**
  `rtl/memory/data_memory.v:173: warning: @* is sensitive to all 256 words in array 'mem'.`
- **Simulation exit status:** `0` (`$finish called at 3880000 (1ps)`)
- **Overall Status:** `ALL TESTS PASSED`

---

## 17. Waveform Generation and Inspection

- **Waveform file:** `simulation/data_memory_waveform.vcd` (111,141 bytes, 7,097 lines)
- **Signals verified in VCD header:** `clk`, `MemRead`, `MemWrite`, `funct3[2:0]`, `address[31:0]`, `write_data[31:0]`, `read_data[31:0]`, `address_valid`, `test_count[31:0]`, `exp_data[31:0]`, `fail_count[31:0]`
- **Open in GTKWave:**
  ```powershell
  D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/data_memory_waveform.vcd
  ```
- **Note:** File existence, non-empty size, and header signal declarations were verified directly; visual GUI inspection in GTKWave was not performed.

---

## 18. Limitations and Future Improvements

- Verified strictly through RTL behavioral simulation in Icarus Verilog 12.0. ASIC synthesis, static timing closure, FPGA implementation, and physical silicon validation have not been performed.
- Reads are combinational; synchronous block-RAM read ports would be needed for high-frequency BRAM-inferred FPGA pipelines.
- Memory does not implement cache, wait-states, or MMIO peripherals; these can be layered onto the memory bus in future revisions.
