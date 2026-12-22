# Module 01: 32-bit RV32I ALU Design and Verification

## 1. Project Objective

This document covers the RTL design and functional verification of **Module 01 — 32-bit Arithmetic Logic Unit (ALU)** for the **RV32I 32-bit RISC-V Processor Design and Functional Verification** portfolio project.

The ALU is the core combinational execution block of the processor. It performs arithmetic, bitwise logical, shift, and comparison operations on two 32-bit operands and produces a 32-bit result along with a 1-bit `Zero` status flag used for branch decisions in later integration stages.

---

## 2. ALU Architecture

The `alu` module (`rtl/core/alu.v`) is implemented using pure synthesizable combinational Verilog-2001 (with `` `timescale 1ns/1ps `` for clean simulation timing):

- A 5-bit shift amount wire `shamt` extracts `B[4:0]` in accordance with the RV32I specification (shifts on 32-bit words only use the lower 5 bits, representing shift amounts 0 to 31).
- An `always @(*)` block with a `case (ALU_Sel)` statement computes the 32-bit `Result`.
- `Result` is pre-assigned to `32'd0` before the `case` statement, and an explicit `default` branch also assigns `32'd0`, ensuring **no inferred latches** during synthesis.
- A continuous assignment (`assign Zero = (Result == 32'd0);`) generates the `Zero` flag directly from `Result`.

```text
          A [31:0]  ────┐
                        │
          B [31:0]  ────┼──► [ 32-bit ALU (alu) ] ──► Result [31:0]
                        │             │
   ALU_Sel [3:0]    ────┘             └──► (Result == 0) ──► Zero
```

---

## 3. Module Ports

| Port Name | Direction | Width | Description |
| :--- | :--- | :--- | :--- |
| `A` | Input | 32-bit | First operand (typically `rs1` or `PC`) |
| `B` | Input | 32-bit | Second operand (typically `rs2` or immediate; `B[4:0]` sets shift amount) |
| `ALU_Sel` | Input | 4-bit | Selects which of the 10 ALU operations to perform |
| `Result` | Output | 32-bit | Computed 32-bit output (`32'd0` for invalid `ALU_Sel`) |
| `Zero` | Output | 1-bit | Asserted (`1'b1`) whenever `Result == 32'h0000_0000` |

---

## 4. ALU Operation Encoding Table

| `ALU_Sel` | Mnemonic | Operation | Verilog Expression |
| :---: | :---: | :--- | :--- |
| `4'b0000` | `ADD` | Addition (two's-complement wraparound) | `A + B` |
| `4'b0001` | `SUB` | Subtraction (two's-complement wraparound) | `A - B` |
| `4'b0010` | `AND` | Bitwise AND | `A & B` |
| `4'b0011` | `OR` | Bitwise OR | `A \| B` |
| `4'b0100` | `XOR` | Bitwise XOR | `A ^ B` |
| `4'b0101` | `SLL` | Shift Left Logical | `A << shamt` |
| `4'b0110` | `SRL` | Shift Right Logical | `A >> shamt` |
| `4'b0111` | `SRA` | Shift Right Arithmetic | `$signed(A) >>> shamt` |
| `4'b1000` | `SLT` | Set Less Than (signed) | `($signed(A) < $signed(B)) ? 32'd1 : 32'd0` |
| `4'b1001` | `SLTU` | Set Less Than (unsigned) | `(A < B) ? 32'd1 : 32'd0` |
| `4'b1010`–`4'b1111` | `DEFAULT` | Invalid / reserved selector | `32'd0` |

---

## 5. Key Design Concepts

### Signed vs. Unsigned Comparison (`SLT` vs. `SLTU`)

In Verilog, `input wire [31:0] A, B` are **unsigned** by default.

- **`SLTU` (unsigned):** Treats bit patterns as values from `0` to `4,294,967,295` (`0xFFFF_FFFF`). For example, `0xFFFF_FFFF < 0x0000_0001` is **false (`0`)**.
- **`SLT` (signed):** Wrapping both operands in `$signed(...)` interprets bit 31 as the two's-complement sign bit, covering `-2,147,483,648` (`0x8000_0000`) to `+2,147,483,647` (`0x7FFF_FFFF`). For example, `0xFFFF_FFFF` (`-1`) `< 0x0000_0001` (`+1`) is **true (`1`)**.

### Logical vs. Arithmetic Shifts (`SLL`, `SRL`, `SRA`)

- **`SLL` (logical left shift `<<`):** Shifts bits left and fills vacated LSBs with `0`.
- **`SRL` (logical right shift `>>`):** Shifts bits right and **always fills vacated MSBs with `0`**, regardless of the sign bit (`0x8000_0000 >> 31 = 0x0000_0001`).
- **`SRA` (arithmetic right shift `>>>`):** Shifts bits right while **replicating the sign bit (MSB)** into vacated upper bits (`0x8000_0000 >>> 31 = 0xFFFF_FFFF`). In Verilog, `>>>` only performs sign extension if the **left operand is signed** (`$signed(A)`). Without `$signed`, `>>>` behaves identically to `>>`.

### Five-Bit Shift Amount Masking

Per the RV32I ISA, 32-bit shift instructions use only `B[4:0]` (`shamt = B[4:0]`). Any upper bits in `B[31:5]` are ignored (e.g., `B = 33` behaves as a shift of `1`, and `B = 36` behaves as a shift of `4`).

### Overflow and Wraparound

RV32I integer `ADD` and `SUB` operate modulo 2³². For example:
- `0xFFFF_FFFF + 1 = 0x0000_0000` (wraps to zero, so `Zero = 1`).
- `0x7FFF_FFFF + 1 = 0x8000_0000` (`INT_MAX + 1` wraps to `INT_MIN`).
- `0x0000_0000 - 1 = 0xFFFF_FFFF`.

---

## 6. Verification Methodology

The dedicated testbench (`testbench/alu_tb.v`) uses a **self-checking** architecture:

- Instantiates `alu` as `dut` using named port connections.
- Provides a reusable `check_alu` task that drives `A`, `B`, and `ALU_Sel`, waits `#10` (10 ns) for combinational settling and clear waveform visibility, and compares **both** `Result` and `Zero` against expected values.
- Uses **case equality (`===`)** so any unexpected `X` (unknown) or `Z` (high-impedance) value causes an immediate `FAIL`.
- Tracks `total_tests`, `pass_count`, and `fail_count`, prints `[PASS]` or `[FAIL]` for every vector, prints a final verification summary, and terminates cleanly with `$finish`.
- Generates a VCD waveform dump at `simulation/alu_waveform.vcd` using `$dumpfile` and `$dumpvars(0, alu_tb)`.

---

## 7. Test Cases and Actual Simulation Results

All **38** directed test vectors were executed in Icarus Verilog 12.0 (`-g2012 -Wall`).

| # | Test Case | `ALU_Sel` | `A` | `B` | Expected `Result` | Expected `Zero` | Actual Status |
| :---: | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| 01 | ADD: 10 + 5 | `0000` | `0x0000000a` | `0x00000005` | `0x0000000f` | `0` | PASS |
| 02 | ADD: 0 + 0 (Zero) | `0000` | `0x00000000` | `0x00000000` | `0x00000000` | `1` | PASS |
| 03 | ADD: 0xFFFFFFFF + 1 wrap | `0000` | `0xffffffff` | `0x00000001` | `0x00000000` | `1` | PASS |
| 04 | ADD: INT_MAX + 1 overflow | `0000` | `0x7fffffff` | `0x00000001` | `0x80000000` | `0` | PASS |
| 05 | ADD: -10 + -5 | `0000` | `0xfffffff6` | `0xfffffffb` | `0xfffffff1` | `0` | PASS |
| 06 | SUB: 10 - 5 | `0001` | `0x0000000a` | `0x00000005` | `0x00000005` | `0` | PASS |
| 07 | SUB: 10 - 10 (Zero) | `0001` | `0x0000000a` | `0x0000000a` | `0x00000000` | `1` | PASS |
| 08 | SUB: 5 - 10 (negative) | `0001` | `0x00000005` | `0x0000000a` | `0xfffffffb` | `0` | PASS |
| 09 | SUB: 0 - 1 underflow | `0001` | `0x00000000` | `0x00000001` | `0xffffffff` | `0` | PASS |
| 10 | AND: 10 & 5 (Zero) | `0010` | `0x0000000a` | `0x00000005` | `0x00000000` | `1` | PASS |
| 11 | AND: mask pattern | `0010` | `0xaaaa5555` | `0x0f0f0f0f` | `0x0a0a0505` | `0` | PASS |
| 12 | OR: 10 \| 5 | `0011` | `0x0000000a` | `0x00000005` | `0x0000000f` | `0` | PASS |
| 13 | OR: 0 \| 0 (Zero) | `0011` | `0x00000000` | `0x00000000` | `0x00000000` | `1` | PASS |
| 14 | XOR: 10 ^ 5 | `0100` | `0x0000000a` | `0x00000005` | `0x0000000f` | `0` | PASS |
| 15 | XOR: self cancel (Zero) | `0100` | `0xdeadbeef` | `0xdeadbeef` | `0x00000000` | `1` | PASS |
| 16 | SLL: 10 << 5 | `0101` | `0x0000000a` | `0x00000005` | `0x00000140` | `0` | PASS |
| 17 | SLL: 1 << 31 (boundary) | `0101` | `0x00000001` | `0x0000001f` | `0x80000000` | `0` | PASS |
| 18 | SLL: shift by 0 | `0101` | `0x12345678` | `0x00000000` | `0x12345678` | `0` | PASS |
| 19 | SLL: B=33 masked to 1 | `0101` | `0x00000001` | `0x00000021` | `0x00000002` | `0` | PASS |
| 20 | SLL: MSB shifted out (Zero) | `0101` | `0x80000000` | `0x00000001` | `0x00000000` | `1` | PASS |
| 21 | SRL: 0x80000000 >> 4 | `0110` | `0x80000000` | `0x00000004` | `0x08000000` | `0` | PASS |
| 22 | SRL: 0x80000000 >> 31 | `0110` | `0x80000000` | `0x0000001f` | `0x00000001` | `0` | PASS |
| 23 | SRL: B=36 masked to 4 | `0110` | `0x80000000` | `0x00000024` | `0x08000000` | `0` | PASS |
| 24 | SRL: LSB shifted out (Zero) | `0110` | `0x00000001` | `0x00000001` | `0x00000000` | `1` | PASS |
| 25 | SRA: -16 >>> 2 (neg) | `0111` | `0xfffffff0` | `0x00000002` | `0xfffffffc` | `0` | PASS |
| 26 | SRA: 0x80000000 >>> 31 | `0111` | `0x80000000` | `0x0000001f` | `0xffffffff` | `0` | PASS |
| 27 | SRA: positive >>> 4 | `0111` | `0x70000000` | `0x00000004` | `0x07000000` | `0` | PASS |
| 28 | SRA: B=34 masked to 2 | `0111` | `0xfffffff0` | `0x00000022` | `0xfffffffc` | `0` | PASS |
| 29 | SRA: -1 >>> 31 | `0111` | `0xffffffff` | `0x0000001f` | `0xffffffff` | `0` | PASS |
| 30 | SLT: -1 < +1 (signed true) | `1000` | `0xffffffff` | `0x00000001` | `0x00000001` | `0` | PASS |
| 31 | SLT: +1 < -1 (signed false) | `1000` | `0x00000001` | `0xffffffff` | `0x00000000` | `1` | PASS |
| 32 | SLT: -5 < -5 (equal) | `1000` | `0xfffffffb` | `0xfffffffb` | `0x00000000` | `1` | PASS |
| 33 | SLT: INT_MIN < INT_MAX | `1000` | `0x80000000` | `0x7fffffff` | `0x00000001` | `0` | PASS |
| 34 | SLTU: 0xFFFFFFFF < 1 (false) | `1001` | `0xffffffff` | `0x00000001` | `0x00000000` | `1` | PASS |
| 35 | SLTU: 1 < 0xFFFFFFFF (true) | `1001` | `0x00000001` | `0xffffffff` | `0x00000001` | `0` | PASS |
| 36 | SLTU: 5 < 5 (equal) | `1001` | `0x00000005` | `0x00000005` | `0x00000000` | `1` | PASS |
| 37 | DEFAULT: invalid sel 1010 | `1010` | `0x12345678` | `0x87654321` | `0x00000000` | `1` | PASS |
| 38 | DEFAULT: invalid sel 1111 | `1111` | `0xffffffff` | `0xffffffff` | `0x00000000` | `1` | PASS |

### Summary

- **Compiler warnings:** 0 (with `iverilog -g2012 -Wall`)
- **Total Tests:** 38
- **Passed:** 38
- **Failed:** 0
- **Simulation end time:** `380000` (`1ps` precision = 380 ns)
- **Overall Status:** `ALL TESTS PASSED`

---

## 8. Compilation, Simulation, and Waveform Commands

Run from the project root (`D:\xilix\RISC_V_Processor`):

```powershell
# Compile (if iverilog is on PATH)
iverilog -g2012 -Wall -o simulation/alu_sim.vvp rtl/core/alu.v testbench/alu_tb.v

# Simulate
vvp simulation/alu_sim.vvp

# Open waveform in GTKWave
gtkwave simulation/alu_waveform.vcd
```

On this machine, the full executable paths are:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/alu_sim.vvp rtl/core/alu.v testbench/alu_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/alu_sim.vvp
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/alu_waveform.vcd
```

### Waveform File

- **Location:** `simulation/alu_waveform.vcd`
- **Exposed signals:** `A[31:0]`, `B[31:0]`, `ALU_Sel[3:0]`, `Result[31:0]`, `Zero` (and internal `dut.shamt[4:0]`)
- **Verification note:** The VCD file was generated, confirmed non-empty, and its header was checked to verify all required signals are recorded. Visual inspection in the GTKWave GUI was not performed.

---

## 9. Limitations and Next Development Step

### Limitations

- Verification uses 38 directed corner-case vectors; constrained-random verification against a golden behavioral model has not yet been added.
- Only combinational functional simulation has been run; gate-level synthesis, timing analysis, and power estimation have not yet been performed.
- No separate carry-out or signed overflow output flags are generated, as the base RV32I ISA does not expose hardware condition-code flags.

### Next Development Step

**Module 02 — 32 × 32-bit Register File (`rtl/core/register_file.v`)** with two asynchronous read ports, one synchronous write port, and register `x0` hardwired to zero.
