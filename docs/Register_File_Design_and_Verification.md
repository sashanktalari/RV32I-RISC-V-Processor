# Module 02: 32 × 32-bit RV32I Register File Design and Verification

## 1. Project Objective

This document presents the RTL design and functional verification of **Module 02 — 32 × 32-bit Register File** for the **RV32I 32-bit RISC-V Processor Design and Functional Verification** portfolio project.

The register file provides the 32 general-purpose 32-bit registers (`x0`–`x31`) mandated by the RV32I ISA, supplying two source operands simultaneously to the datapath and accepting one write-back result per clock cycle.

---

## 2. Register File Architecture

The `register_file` module (`rtl/core/register_file.v`) implements a standard **2R1W** (two asynchronous read ports, one synchronous write port) register file:

```text
   ReadReg1 [4:0]  ──► ┌─────────────────────────────┐ ──► ReadData1 [31:0] (async)
   ReadReg2 [4:0]  ──► │                             │ ──► ReadData2 [31:0] (async)
   WriteReg [4:0]  ──► │   32 x 32-bit Register File │
   WriteData [31:0]──► │       (register_file)       │
   RegWrite        ──► │      x0 hardwired to 0      │
   reset (sync H)  ──► │                             │
   clk (posedge)   ──► └─────────────────────────────┘
```

- **Storage:** 32 registers × 32 bits = 1,024 flip-flops (`reg [31:0] registers [0:31]`).
- **Read path:** Combinational continuous assignments (`assign`), zero read latency.
- **Write path:** Positive-edge triggered synchronous writes gated by `RegWrite` and `WriteReg != 5'd0`.
- **Reset:** Active-high synchronous reset clearing `registers[0]`–`registers[31]`.
- **Standards:** Synthesizable Verilog-2001 (compatible with Icarus Verilog `-g2005`/`-g2012`, Vivado, Quartus, Yosys), with `` `timescale 1ns/1ps ``.

---

## 3. Block-Level Functional Description

1. When `reset` is high at `posedge clk`, every entry in the register array is cleared to `32'h0000_0000`.
2. During normal operation (`reset == 0`), if `RegWrite` is high and `WriteReg != 5'd0`, `WriteData` is latched into `registers[WriteReg]` at `posedge clk`.
3. If `RegWrite` is low or `WriteReg == 5'd0`, the write is ignored and all registers retain their previous values.
4. Independently of `clk`, `ReadData1` outputs `32'd0` when `ReadReg1 == 5'd0` and `registers[ReadReg1]` otherwise. `ReadData2` behaves identically for `ReadReg2`.

---

## 4. Module Ports

| Port Name | Direction | Width | Description |
| :--- | :--- | :---: | :--- |
| `clk` | Input | 1-bit | System clock (positive-edge triggered) |
| `reset` | Input | 1-bit | Active-high synchronous reset |
| `RegWrite` | Input | 1-bit | Write enable (active high) |
| `ReadReg1` | Input | 5-bit | Read port 1 address (`rs1`: `x0`–`x31`) |
| `ReadReg2` | Input | 5-bit | Read port 2 address (`rs2`: `x0`–`x31`) |
| `WriteReg` | Input | 5-bit | Write port address (`rd`: `x0`–`x31`) |
| `WriteData` | Input | 32-bit | Data written to `WriteReg` on `posedge clk` |
| `ReadData1` | Output | 32-bit | Asynchronous read data from `ReadReg1` |
| `ReadData2` | Output | 32-bit | Asynchronous read data from `ReadReg2` |

---

## 5. Register Array Organization

```verilog
reg [31:0] registers [0:31];
integer i;
```

- Array indices `0` through `31` map directly to architectural registers `x0` through `x31`.
- Each entry is 32 bits wide (`[31:0]`).
- Using an unpacked 2D array (`reg [31:0] registers [0:31]`) is standard, readable, and synthesizable into flip-flops or distributed RAM depending on target FPGA/ASIC constraints.

---

## 6. Read Port Operation

```verilog
assign ReadData1 = (ReadReg1 == 5'd0) ? 32'd0 : registers[ReadReg1];
assign ReadData2 = (ReadReg2 == 5'd0) ? 32'd0 : registers[ReadReg2];
```

- **Asynchronous:** Changes to `ReadReg1` or `ReadReg2` propagate immediately to `ReadData1` / `ReadData2` without waiting for a clock edge.
- **Independent dual-port:** Both ports can read two different registers simultaneously or the same register simultaneously.
- **No latches:** Continuous `assign` statements represent pure combinational multiplexers.

---

## 7. Write Port Operation

```verilog
always @(posedge clk) begin
    if (reset) begin
        for (i = 0; i < 32; i = i + 1) begin
            registers[i] <= 32'd0;
        end
    end else if (RegWrite && (WriteReg != 5'd0)) begin
        registers[WriteReg] <= WriteData;
    end
end
```

- Writes use **non-blocking assignment (`<=`)** inside `always @(posedge clk)`, avoiding race conditions in simulation and matching real flip-flop behavior.
- Writes only happen when `RegWrite == 1'b1` and `WriteReg != 5'd0`.
- Before the rising edge of `clk`, reading the target register returns its **old** value; after the rising edge, it returns the **new** value.

---

## 8. Hardwired-Zero `x0` Behavior

RV32I requires register `x0` to always equal zero. This implementation enforces `x0 = 0` at three points:

1. **Reset:** The reset loop clears `registers[0]` to `32'd0` so internal storage never shows `X` in waveforms.
2. **Write guard:** `WriteReg != 5'd0` ignores all write attempts targeting `x0`, even when `RegWrite` is high.
3. **Read guard:** `(ReadReg1 == 5'd0) ? 32'd0 : ...` (and same for `ReadReg2`) guarantees `x0` always outputs `32'h0000_0000`.

---

## 9. Synchronous Reset Behavior

- `reset` is sampled **only** at `posedge clk`.
- Asserting `reset` while `clk` is low does **not** alter `x1`–`x31` until the next rising clock edge.
- At `posedge clk` with `reset == 1'b1`, `for (i = 0; i < 32; i = i + 1)` clears `registers[0]` through `registers[31]` to `32'd0`.
- Reset takes priority over `RegWrite` (`if (reset) ... else if (RegWrite && ...)`).

---

## 10. Testbench Architecture

`testbench/register_file_tb.v` is a self-checking Verilog testbench featuring:

- A 10 ns clock generator (`always #5 clk = ~clk;`).
- Reusable tasks:
  - `apply_sync_reset`: drives synchronous reset aligned cleanly to `negedge clk`.
  - `write_reg(addr, data, wr_en)`: drives write inputs at `negedge clk` and advances through `posedge clk`.
  - `check_read1(addr, exp_data, test_name)`: checks asynchronous read port 1.
  - `check_read2(addr, exp_data, test_name)`: checks asynchronous read port 2.
  - `check_both_ports(addr1, exp1, addr2, exp2, test_name)`: checks simultaneous dual-port reads.
- Strict **case inequality (`!==`)** comparisons so any `X` or `Z` state immediately triggers `[FAIL]`.
- Scoreboard counters (`total_tests`, `pass_count`, `fail_count`), final summary banner, and clean `$finish`.
- VCD dump configured for `simulation/register_file_waveform.vcd` using `$dumpfile` and `$dumpvars(0, register_file_tb)`.

---

## 11. Verification Test Cases

| Group | Checks | Description |
| :--- | :---: | :--- |
| 1. Initial reset sweep | 001–033 | Verifies synchronous reset clears every register `x0`–`x31` (P1 sweep + dual-port check) |
| 2. Basic write/read | 034–036 | Writes and reads `x1` (`0x11112222`), `x2` (`0x33334444`), and `x31` (`0xdeadbeef`) |
| 3. Simultaneous dual-port reads | 037–040 | Reads different registers (`x1`/`x2`, `x31`/`x1`) and same register (`x31`/`x31`, `x0`/`x0`) |
| 4. `RegWrite = 0` gating | 041–042 | Confirms writes are blocked for both populated (`x1`) and empty (`x5`) registers |
| 5. Hardwired `x0` protection | 043–044 | Attempts writing `0xFFFFFFFF` and `0x12345678` to `x0` with `RegWrite = 1`; confirms `0` |
| 6. Async read without clock edge | 045 | Changes `ReadReg1`/`ReadReg2` while `clk` stays constant (`0 -> 0`) and confirms immediate update |
| 7. Retention, sequential writes & overwrites | 046–052 | Writes `x10`–`x12`, `x15`, `x16`, `x30`; verifies prior registers stay intact and overwrites `x10` twice |
| 8. 32-bit data patterns | 053–055 | Stores and verifies `0x00000000`, `0xFFFFFFFF`, `0xAAAAAAAA`, `0x55555555`, `0x80000000`, `0x7FFFFFFF` |
| 9. Same-register read/write timing | 056–057 | Verifies old value visible before `posedge clk` and new value visible after `posedge clk` |
| 10. Sync reset timing & full clear | 058–091 | Confirms `reset=1` before `posedge clk` preserves `x1`/`x31`, then clears all `x0`–`x31` on `posedge clk` |
| 11. Post-reset write functionality | 092–093 | Writes and reads back `x1`, `x16`, `x31`, and checks `x0 == 0` after second reset |

---

## 12. Actual Simulation Results

Executed with Icarus Verilog 12.0 (`iverilog -g2012 -Wall` and `vvp`):

- **Compiler warnings:** `0`
- **Compiler errors:** `0`
- **Total Tests:** `93`
- **Passed:** `93`
- **Failed:** `0`
- **Simulation end time:** `612000` (`1ps` precision = 612 ns)
- **Overall Status:** `ALL TESTS PASSED`

---

## 13. Compilation and Simulation Commands

Run from `D:\xilix\RISC_V_Processor`:

```powershell
# Compile
iverilog -g2012 -Wall -o simulation/register_file_sim.vvp rtl/core/register_file.v testbench/register_file_tb.v

# Simulate
vvp simulation/register_file_sim.vvp

# View waveform in GTKWave
gtkwave simulation/register_file_waveform.vcd
```

Using full executable paths on this system:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/register_file_sim.vvp rtl/core/register_file.v testbench/register_file_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/register_file_sim.vvp
D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/register_file_waveform.vcd
```

---

## 14. Waveform Location

- **File:** `simulation/register_file_waveform.vcd` (22,999 bytes, 1,335 lines)
- **Exposed signals verified in header:** `clk`, `reset`, `RegWrite`, `ReadReg1[4:0]`, `ReadReg2[4:0]`, `WriteReg[4:0]`, `WriteData[31:0]`, `ReadData1[31:0]`, `ReadData2[31:0]`
- **Note:** File existence, non-empty size, and header signal declarations were verified directly; visual GUI inspection in GTKWave was not performed.

---

## 15. Limitations and Next Development Step

### Limitations

- Verification uses 93 directed self-checking tests; constrained-random verification against a software golden model has not yet been added.
- Only RTL behavioral simulation has been executed; synthesis, timing closure, and power analysis are pending.
- No internal write-forwarding/bypass exists (reads see the new value after `posedge clk`), which is standard for a single-cycle RV32I processor; a future pipelined version would add forwarding logic externally or inside the register file.

### Next Development Step

**Module 03 — RV32I Immediate Generator (`rtl/core/immediate_generator.v`)**: 32-bit instruction decoding and sign-extended immediate extraction for I-, S-, B-, U-, and J-type formats.
