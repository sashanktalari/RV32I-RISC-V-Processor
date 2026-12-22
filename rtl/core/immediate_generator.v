// ============================================================================
// Module:      immediate_generator
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Combinational RV32I immediate generator. Extracts and
//              sign-extends immediates from 32-bit RISC-V instructions for
//              all five immediate formats: I, S, B, U, and J.
//
// Standards:   Synthesizable Verilog-2001 (compatible with Icarus Verilog
//              -g2005 / -g2012, Vivado, Quartus, Yosys).
// ============================================================================

`timescale 1ns/1ps

module immediate_generator (
    input  wire [31:0] instruction,  // 32-bit RV32I instruction word
    input  wire [2:0]  ImmSrc,       // Immediate format selector
    output reg  [31:0] ImmExt        // 32-bit extracted/sign-extended immediate
);

    // ------------------------------------------------------------------------
    // Immediate Format Encodings (ImmSrc)
    // ------------------------------------------------------------------------
    localparam [2:0] IMM_I = 3'b000; // I-type: ADDI, LW, JALR, etc.
    localparam [2:0] IMM_S = 3'b001; // S-type: SW, SH, SB
    localparam [2:0] IMM_B = 3'b010; // B-type: BEQ, BNE, BLT, BGE, etc.
    localparam [2:0] IMM_U = 3'b011; // U-type: LUI, AUIPC
    localparam [2:0] IMM_J = 3'b100; // J-type: JAL

    // ------------------------------------------------------------------------
    // Combinational Immediate Extraction and Sign Extension
    // Pre-assignment and explicit default case prevent inferred latches.
    // ------------------------------------------------------------------------
    always @(*) begin
        ImmExt = 32'd0;

        case (ImmSrc)
            // I-type (12-bit signed immediate -> sign-extended to 32 bits)
            // imm[11:0] = inst[31:20]
            IMM_I: begin
                ImmExt = {{20{instruction[31]}}, instruction[31:20]};
            end

            // S-type (12-bit signed immediate -> sign-extended to 32 bits)
            // imm[11:5] = inst[31:25], imm[4:0] = inst[11:7]
            IMM_S: begin
                ImmExt = {{20{instruction[31]}}, instruction[31:25], instruction[11:7]};
            end

            // B-type (13-bit signed branch offset, 2-byte aligned)
            // imm[12] = inst[31], imm[11] = inst[7],
            // imm[10:5] = inst[30:25], imm[4:1] = inst[11:8], imm[0] = 0
            IMM_B: begin
                ImmExt = {{19{instruction[31]}},
                          instruction[31],
                          instruction[7],
                          instruction[30:25],
                          instruction[11:8],
                          1'b0};
            end

            // U-type (20-bit upper immediate placed in bits [31:12])
            // imm[31:12] = inst[31:12], imm[11:0] = 0
            IMM_U: begin
                ImmExt = {instruction[31:12], 12'b0};
            end

            // J-type (21-bit signed jump offset, 2-byte aligned)
            // imm[20] = inst[31], imm[19:12] = inst[19:12],
            // imm[11] = inst[20], imm[10:1] = inst[30:21], imm[0] = 0
            IMM_J: begin
                ImmExt = {{11{instruction[31]}},
                          instruction[31],
                          instruction[19:12],
                          instruction[20],
                          instruction[30:21],
                          1'b0};
            end

            // Undefined/reserved ImmSrc values output zero
            default: begin
                ImmExt = 32'd0;
            end
        endcase
    end

endmodule
