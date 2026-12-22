# Module 04: 32-bit RV32I Program Counter Design and Verification

## 1. Project and Module Introduction

This document presents the RTL design and functional verification of **Module 04 — 32-bit Program Counter (PC)** for the **RV32I 32-bit RISC-V Processor Design and Functional Verification** portfolio project.

The Program Counter (`rtl/core/program_counter.v`) is the core sequential state element driving instruction fetch across sequential execution, conditional branches, unconditional jumps, stalls, and resets.

---

## 2. Purpose of a Program Counter

The Program Counter stores the 32-bit byte address of the instruction currently being fetched from instruction memory. On every rising clock edge, it advances to the next instruction address determined by processor control signals.

---

## 3. Block-Level Functional Description

```text
   reset (sync H)       ──┐
   enable (0 = stall)   ──┤
   branch               ──┼──► [ 32-bit Program Counter ] ──► pc [31:0]
   jump (prio > branch) ──┤         (program_counter)
   branch_target [31:0] ──┤
   jump_target [31:0]   ──┤
   clk (posedge)        ──┘
```

The module implements a single 32-bit synchronous register updated strictly on `posedge clk` with non-blocking assignments (`<=`).

---

## 4. Module Interface and Port Descriptions

| Port Name | Direction | Width | Description |
| :--- | :--- | :---: | :--- |
| `clk` | Input | 1-bit | System clock (positive-edge triggered) |
| `reset` | Input | 1-bit | Active-high synchronous reset (clears `pc` to `32'h0000_0000`) |
| `enable` | Input | 1-bit | Active-high update enable (`0` holds current `pc` / stalls fetch) |
| `branch` | Input | 1-bit | Loads `branch_target` when high (if `jump` is low) |
| `jump` | Input | 1-bit | Loads `jump_target` when high (priority over `branch`) |
| `branch_target` | Input | 32-bit | Pre-computed branch target address from datapath |
| `jump_target` | Input | 32-bit | Pre-computed jump target address from datapath |
| `pc` | Output | 32-bit | Registered 32-bit current program counter address |

---

## 5. Reset Behavior

- Active-high **synchronous** reset sampled on `posedge clk`.
- Setting `reset = 1'b1` while `clk` is low does **not** alter `pc` before the rising clock edge.
- On `posedge clk` with `reset == 1'b1`, `pc <= 32'h0000_0000` regardless of `enable`, `branch`, or `jump`.

---

## 6. `PC + 4` Sequential Operation

Because standard RV32I instructions are 32 bits (4 bytes) wide, when `reset == 0`, `enable == 1`, `jump == 0`, and `branch == 0`, the PC increments by `32'd4` on each rising clock edge. Standard 32-bit unsigned addition naturally wraps around modulo 2³²:

- `32'hFFFF_FFFC + 32'd4 = 32'h0000_0000`
- `32'h0000_0000 + 32'd4 = 32'h0000_0004`

---

## 7. Branch and Jump Operation

- **Branch (`branch == 1`, `jump == 0`):** Loads `branch_target` verbatim into `pc`.
- **Jump (`jump == 1`):** Loads `jump_target` verbatim into `pc`, overriding `branch` if both are high.
- Neither target is masked or modified inside `program_counter`; alignment checks or bit-0 clearing (e.g., for `JALR`) belong in the datapath.

---

## 8. Enable / Stall Operation

When `reset == 0` and `enable == 0`, the PC holds its current value (`pc <= pc`), ignoring `branch`, `jump`, and sequential increment. This supports multi-cycle memory stalls, hazard stalling, or debug halting.

---

## 9. Control Priority

From highest to lowest priority on `posedge clk`:

| Priority | Condition | Next `pc` Value |
| :---: | :--- | :--- |
| 1 | `reset == 1'b1` | `32'h0000_0000` |
| 2 | `enable == 1'b0` | `pc` (hold / stall) |
| 3 | `jump == 1'b1` | `jump_target` |
| 4 | `branch == 1'b1` | `branch_target` |
| 5 | Otherwise | `pc + 32'd4` |

---

## 10. RTL Design Explanation

```verilog
always @(posedge clk) begin
    if (reset) begin
        pc <= 32'h0000_0000;
    end else if (!enable) begin
        pc <= pc;
    end else if (jump) begin
        pc <= jump_target;
    end else if (branch) begin
        pc <= branch_target;
    end else begin
        pc <= pc + 32'd4;
    end
end
```

- Pure synthesizable Verilog-2001 (with `` `timescale 1ns/1ps `` for clean Icarus Verilog `-Wall` compilation).
- Single synchronous `always @(posedge clk)` block using non-blocking (`<=`) assignments prevents simulation race conditions and synthesizes cleanly to 32 flip-flops plus next-PC priority multiplexer and incrementer.
- No combinational latches exist.

---

## 11. Verification Strategy

`testbench/program_counter_tb.v` implements a **self-checking reference-model** verification environment:

- Generates a 10 ns clock (`always #5 clk = ~clk;`).
- `step_and_check` drives inputs at `negedge clk` (away from the active edge), updates an independent `expected_pc` reference model, waits for `@(posedge clk); #1;` for non-blocking assignment settling, and checks `pc !== expected_pc` (case inequality catches `X`/`Z` states).
- Also includes a pre-`posedge` synchronous reset check proving `reset = 1` does not clear `pc` asynchronously.
- Includes 35 cycles of deterministic randomized control stimulus (`seed = 32'h2026_1223`).
- Logs `[PASS]`/`[FAIL]` per check, tracks totals, prints a summary banner, and exits with `$finish`.

---

## 12. Test Cases and Actual Test Results

| Group | Checks | Coverage | Result |
| :--- | :---: | :--- | :---: |
| Initial & override reset | 001–002 | Reset to `0`; reset overrides `en=0`, `branch=1`, `jump=1` | 2/2 PASS |
| Sequential `PC + 4` | 003–007 | Increment from `0x00` through `0x14` | 5/5 PASS |
| Branch & jump targets | 008–011 | Low and high addresses for branch (`0x40`, `0xF0001234`) and jump (`0x80`, `0x80004000`) | 4/4 PASS |
| Jump priority | 012 | `branch=1` and `jump=1` simultaneously loads `jump_target` | 1/1 PASS |
| Stall / hold & re-enable | 013–017 | Hold for 4 cycles across idle, branch, jump, and both; resume `PC+4` | 5/5 PASS |
| Back-to-back & seq mix | 018–031 | Back-to-back branches/jumps, branch/jump then `PC+4`, alternating branch/jump | 14/14 PASS |
| Unmodified targets | 032–033 | Non-4-byte-aligned `branch_target` (`0x22`) and `jump_target` (`0x55`) passed verbatim | 2/2 PASS |
| Boundary & wraparound | 034–038 | `0xFFFFFFF4 -> 0xFFFFFFF8 -> 0xFFFFFFFC -> 0x00000000 -> 0x00000004` | 5/5 PASS |
| Sync reset timing & post-reset | 039–043 | Load nonzero, verify pre-`posedge` hold, sync reset clears all, post-reset `PC+4` | 5/5 PASS |
| Deterministic random | 044–078 | 35 randomized cycles (`seed = 32'h2026_1223`) checked against `expected_pc` | 35/35 PASS |

### Actual Simulation Summary

- **Compiler warnings:** `0` (`-g2012 -Wall`)
- **Compiler errors:** `0`
- **Total checks:** `78`
- **Passed:** `78`
- **Failed:** `0`
- **Simulation end time:** `776000` (`1ps` precision = 776 ns)
- **Overall Status:** `ALL TESTS PASSED`

---

## 13. Compilation and Simulation Commands

From `D:\xilix\RISC_V_Processor`:

```powershell
D:\xilix\iverilog\bin\iverilog.exe -g2012 -Wall -o simulation/program_counter_sim.vvp rtl/core/program_counter.v testbench/program_counter_tb.v
D:\xilix\iverilog\bin\vvp.exe simulation/program_counter_sim.vvp
```

---

## 14. Waveform Generation Instructions

- **File:** `simulation/program_counter_waveform.vcd` (34,318 bytes, 1,659 lines)
- **Exposed signals verified in header:** `clk`, `reset`, `enable`, `branch`, `jump`, `branch_target[31:0]`, `jump_target[31:0]`, `pc[31:0]`, `expected_pc[31:0]`
- **Open in GTKWave:**
  ```powershell
  D:\xilix\iverilog\gtkwave\bin\gtkwave.exe simulation/program_counter_waveform.vcd
  ```
- **Verification note:** File existence, non-empty size, and header signal declarations were verified directly; visual GUI inspection in GTKWave was not performed.

---

## 15. Limitations and Future Integration Considerations

- In a single-cycle RV32I core, `branch_target = PC + ImmExt` (B-type) and `jump_target = PC + ImmExt` (for `JAL`) or `(rs1 + ImmExt) & ~32'd1` (for `JALR`) must be computed externally by the datapath; `program_counter` intentionally leaves target values unmodified.
- In a future pipelined core, `enable` will connect to hazard detection stall logic, and misprediction flushes will coordinate with branch/jump target loading.
- Only RTL behavioral simulation has been performed; synthesis, static timing analysis, and power estimation are pending.
