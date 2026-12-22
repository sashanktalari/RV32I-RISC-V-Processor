// ============================================================================
// Module:      program_counter
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: 32-bit synchronous Program Counter (PC) supporting sequential
//              PC + 4 execution, conditional branch target loading, jump
//              target loading (with priority over branch), pipeline/fetch
//              stall via active-high enable, active-high synchronous reset,
//              and 32-bit modulo wraparound.
//
// Standards:   Synthesizable Verilog-2001 (compatible with Icarus Verilog
//              -g2005 / -g2012, Vivado, Quartus, Yosys).
// ============================================================================

`timescale 1ns/1ps

module program_counter (
    input  wire        clk,            // System clock (positive-edge triggered)
    input  wire        reset,          // Active-high synchronous reset
    input  wire        enable,         // PC update enable (0 = hold / stall)
    input  wire        branch,         // Load branch_target when high
    input  wire        jump,           // Load jump_target when high (overrides branch)
    input  wire [31:0] branch_target,  // Next PC for taken conditional branch
    input  wire [31:0] jump_target,    // Next PC for unconditional jump
    output reg  [31:0] pc              // Current 32-bit program counter value
);

    // ------------------------------------------------------------------------
    // Sequential PC Update Logic
    // Control priority (highest to lowest):
    //   1. reset   -> 32'h0000_0000
    //   2. !enable -> hold current pc
    //   3. jump    -> jump_target
    //   4. branch  -> branch_target
    //   5. default -> pc + 32'd4 (modulo 2^32 wraparound)
    // Targets are passed through unmodified from the datapath.
    // ------------------------------------------------------------------------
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

endmodule
