# Module 03: RV32I Immediate Generator Design and Verification

## 1. Project Objective

This document covers the RTL design and functional verification of **Module 03 — RV32I Immediate Generator** for the **RV32I 32-bit RISC-V Processor Design and Functional Verification** portfolio project.

RV32I instructions embed constant operands (immediates) in different bit positions depending on the instruction format. The immediate generator extracts, rearranges, aligns, and sign-extends those fields into a uniform 32-bit value (`ImmExt`) consumed by the ALU and branch/jump target address adders.

---

## 2. Immediate Generator Architecture

The `immediate_generator` module (`rtl/core/immediate_generator.v`) is a purely combinational Verilog-2001 block (with `` `timescale 1ns/1ps ``):

```text
   instruction [31:0]  ──┐
                         ├──► [ immediate_generator ] ──► ImmExt [31:0]
        ImmSrc [2:0]   ──┘
```

- Uses `always @(*)` with a complete `case (ImmSrc)` statement.
- Pre-assigns `ImmExt = 32'd0;` before the `case` and includes an explicit `default` branch so **no latches are inferred**.
- Requires no clock or reset signals.

---

## 3. RV32I Immediate Formats and `ImmSrc` Encoding

| `ImmSrc` | Format | Example Instructions | Effective Width | Alignment |
| :---: | :---: | :--- | :---: | :--- |
| `3'b000` | I-type | `ADDI`, `LW`, `JALR`, `SLTI` | 12-bit signed | 1-byte |
| `3'b001` | S-type | `SB`, `SH`, `SW` | 12-bit signed | 1-byte |
| `3'b010` | B-type | `BEQ`, `BNE`, `BLT`, `BGE` | 13-bit signed | 2-byte (`bit 0 = 0`) |
| `3'b011` | U-type | `LUI`, `AUIPC` | 20-bit upper | 4 KiB (`bits 11:0 = 0`) |
| `3'b100` | J-type | `JAL` | 21-bit signed | 2-byte (`bit 0 = 0`) |
| `3'b101`–`3'b111` | Default | Reserved / invalid | — | Outputs `32'd0` |

---

## 4. Module Ports

| Port Name | Direction | Width | Description |
| :--- | :--- | :---: | :--- |
| `instruction` | Input | 32-bit | 32-bit RV32I instruction word |
| `ImmSrc` | Input | 3-bit | Selects which immediate format to decode |
| `ImmExt` | Output | 32-bit | Extracted and sign-extended (or zero-padded) 32-bit immediate |

---

## 5. I-Type Bit Mapping (`ImmSrc = 3'b000`)

```verilog
ImmExt = {{20{instruction[31]}}, instruction[31:20]};
```

| `ImmExt` Bits | Source | Width |
| :---: | :--- | :---: |
| `[31:12]` | `{20{instruction[31]}}` (sign extension) | 20 |
| `[11:0]` | `instruction[31:20]` | 12 |

Range: `-2048` (`0xFFFF_F800`) to `+2047` (`0x0000_07FF`).

---

## 6. S-Type Bit Mapping (`ImmSrc = 3'b001`)

```verilog
ImmExt = {{20{instruction[31]}}, instruction[31:25], instruction[11:7]};
```

| `ImmExt` Bits | Source | Width |
| :---: | :--- | :---: |
| `[31:12]` | `{20{instruction[31]}}` (sign extension) | 20 |
| `[11:5]` | `instruction[31:25]` | 7 |
| `[4:0]` | `instruction[11:7]` | 5 |

Splits the 12-bit offset around `rs2` (`[24:20]`), `rs1` (`[19:15]`), and `funct3` (`[14:12]`) so register specifier positions remain fixed across formats.

---

## 7. B-Type Bit Mapping (`ImmSrc = 3'b010`)

```verilog
ImmExt = {{19{instruction[31]}},
          instruction[31],
          instruction[7],
          instruction[30:25],
          instruction[11:8],
          1'b0};
```

| `ImmExt` Bits | Source | Width |
| :---: | :--- | :---: |
| `[31:13]` | `{19{instruction[31]}}` (sign extension) | 19 |
| `[12]` | `instruction[31]` (sign bit) | 1 |
| `[11]` | `instruction[7]` | 1 |
| `[10:5]` | `instruction[30:25]` | 6 |
| `[4:1]` | `instruction[11:8]` | 4 |
| `[0]` | `1'b0` (2-byte aligned) | 1 |

Range: `-4096` (`0xFFFF_F000`) to `+4094` (`0x0000_0FFE`), step `2`.

---

## 8. U-Type Bit Mapping (`ImmSrc = 3'b011`)

```verilog
ImmExt = {instruction[31:12], 12'b0};
```

| `ImmExt` Bits | Source | Width |
| :---: | :--- | :---: |
| `[31:12]` | `instruction[31:12]` | 20 |
| `[11:0]` | `12'b0` | 12 |

No sign extension is performed because `instruction[31:12]` directly populates the upper 20 bits of the 32-bit word.

---

## 9. J-Type Bit Mapping (`ImmSrc = 3'b100`)

```verilog
ImmExt = {{11{instruction[31]}},
          instruction[31],
          instruction[19:12],
          instruction[20],
          instruction[30:21],
          1'b0};
```

| `ImmExt` Bits | Source | Width |
| :---: | :--- | :---: |
| `[31:21]` | `{11{instruction[31]}}` (sign extension) | 11 |
| `[20]` | `instruction[31]` (sign bit) | 1 |
| `[19:12]` | `instruction[19:12]` | 8 |
| `[11]` | `instruction[20]` | 1 |
| `[10:1]` | `instruction[30:21]` | 10 |
| `[0]` | `1'b0` (2-byte aligned) | 1 |

Range: `-1,048,576` (`0xFFF0_0000`) to `+1,048,574` (`0x000F_FFFE`), step `2`.

Notice the critical distinction from B-type: **`imm[11]` comes from `instruction[7]` in B-type, but from `instruction[20]` in J-type.**

---

## 10. Sign Extension Explanation

RISC-V places the sign bit of **every** signed immediate at `instruction[31]`. Replicating `instruction[31]` into the upper bits (`{N{instruction[31]}}`) preserves two's-complement numeric value across width expansion:

- If `instruction[31] == 0`, upper bits fill with `0` (positive or zero).
- If `instruction[31] == 1`, upper bits fill with `1` (negative).

This simplifies hardware routing because the sign-extension fanout always originates from the same single bit position.

---

## 11. Branch and Jump Alignment Explanation

RV32I instructions are 4 bytes wide, and the compressed `C` extension allows 2-byte instructions. Consequently, all branch (B-type) and jump (J-type) targets are multiples of **2 bytes**, meaning their LSB (`imm[0]`) is always `0`. RV32I omits `imm[0]` from the instruction encoding and implicitly appends `1'b0`, effectively doubling the reachable branch/jump range without spending an instruction bit.

---

## 12. Testbench Architecture

`testbench/immediate_generator_tb.v` verifies the module using two independent strategies:

1. **Directed hand-calculated vectors (38 tests):** Real RV32I instruction encodings and boundary values for I, S, B, U, J, and invalid `ImmSrc` values (`101`, `110`, `111`).
2. **Randomized round-trip encode → decode tests (25 tests, 5 per format):** Uses independent encoder functions (`enc_i`, `enc_s`, `enc_b`, `enc_u`, `enc_j`) — the mathematical inverse of the DUT — to pack random immediates and random non-immediate fields into instruction words, then verifies the DUT recovers the exact expected immediate.
3. Uses strict **case inequality (`!==`)** in `check_imm` to flag any `X` or `Z` state as a failure.
4. Tracks `total_tests`, `pass_count`, `fail_count`, prints a summary, terminates with `$finish`, and writes `simulation/immediate_generator_waveform.vcd`.

---

## 13. Test Cases and Expected Results

| Range | Format | Cases Verified | Result |
| :---: | :---: | :--- | :---: |
| 01–07 | I-type (`000`) | `+5` (`ADDI`), `+123`, `-1`, `-256` (`LW`), `0` (`NOP`), `+2047` max, `-2048` min | 7/7 PASS |
| 08–14 | S-type (`001`) | `+16` (`SW`), `+1023`, `-1`, `-128`, `0`, `+2047` max, `-2048` min | 7/7 PASS |
| 15–22 | B-type (`010`) | `+8` (`BEQ`), `+256`, `-8`, `-2048`, `0`, `imm[11]` from `inst[7]` (`+2048`), `+4094` max (`bit0=0`), `-4096` min (`bit0=0`) | 8/8 PASS |
| 23–27 | U-type (`011`) | `LUI 0x12345000`, `0xFFFFF000`, `0x80000000`, `0x00000000` (junk low bits), `0xABCDE000` | 5/5 PASS |
| 28–35 | J-type (`100`) | `+16` (`JAL`), `+4096`, `-4`, `0`, `imm[11]` from `inst[20]` (`+2048`), `imm[19:12]` isolation (`0x000FF000`), `+1048574` max (`bit0=0`), `-1048576` min (`bit0=0`) | 8/8 PASS |
| 36–38 | Default | Invalid `ImmSrc` values `101`, `110`, `111` return `32'h0000_0000` | 3/3 PASS |
| 39–63 | Randomized | 5 round-trip encode → decode vectors per format (`I`, `S`, `B`, `U`, `J`) with random non-immediate bits | 25/25 PASS |

---

## 14. Actual Simulation Results

During initial simulation, the self-checking testbench caught two hand-encoding typos in the directed testbench vectors (Test 09 had `inst[11:7]=5'b11110` instead of `5'b11111` for `+1023`, and Test 18 had `inst[7]=0` instead of `1` for `-2048`). After correcting those two testbench vectors and recompiling/re-running:

- **Compiler warnings:** `0` (with `iverilog -g2012 -Wall`)
- **Compiler errors:** `0`
- **Total Tests:** `63`
- **Passed:** `63`
- **Failed:** `0`
- **Simulation end time:** `630000` (`1ps` precision = 630 ns)
- **Overall Status:** `ALL TESTS PASSED`

---

## 15. Compilation and Execution Commands

Run from `D:\xilix\RISC_V_Processor`:

```powershell
# Compile
iverilog -g2012 -Wall -o simulation/immediate_generator_sim.vvp rtl/core/immediate_generator.v testbench/immediate_generator_tb.v

# Simulate
vvp simulation/immediate_generator_sim.vvp

# View waveform in GTKWave
gtkwave simulation/immediate_generator_waveform.vcd
```

Using full executable paths on this system:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/immediate_generator_sim.vvp rtl/core/immediate_generator.v testbench/immediate_generator_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/immediate_generator_sim.vvp
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/immediate_generator_waveform.vcd
```

---

## 16. Waveform Location

- **File:** `simulation/immediate_generator_waveform.vcd` (29,014 bytes, 1,024 lines)
- **Exposed signals verified in header:** `instruction[31:0]`, `ImmSrc[2:0]`, `ImmExt[31:0]`
- **Note:** File existence, non-empty size, and header signal declarations were verified directly; visual GUI inspection in GTKWave was not performed.

---

## 17. Limitations and Next Module

### Limitations

- Verification uses 38 directed vectors and 25 deterministic-seed randomized round-trip vectors; exhaustive testing across all `2^20`+ encodings is not performed in simulation.
- Shift-immediate (`SLLI`, `SRLI`, `SRAI`) masking to `shamt = B[4:0]` is handled by the ALU (Module 01) rather than inside the immediate generator.
- Only RTL behavioral simulation has been run; synthesis and static timing analysis are pending.

### Next Module

**Module 04 — RV32I Program Counter (`rtl/core/program_counter.v`)**: 32-bit PC with synchronous reset, sequential execution (`PC + 4`), and branch/jump target selection.
