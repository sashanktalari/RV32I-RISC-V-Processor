// ============================================================================
// Module:      alu
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: 32-bit combinational Arithmetic Logic Unit (ALU) supporting
//              the 10 core RV32I arithmetic, bitwise, shift, and comparison
//              operations, plus a Zero flag output.
//
// Standards:   Synthesizable Verilog-2001 (compatible with Icarus Verilog
//              -g2005 / -g2012, Vivado, Quartus, Yosys).
// ============================================================================

`timescale 1ns/1ps

module alu (
    input  wire [31:0] A,        // Operand A (32-bit)
    input  wire [31:0] B,        // Operand B (32-bit; B[4:0] used for shifts)
    input  wire [3:0]  ALU_Sel,  // 4-bit ALU operation selector
    output reg  [31:0] Result,   // 32-bit ALU result
    output wire        Zero      // Asserted (1'b1) when Result == 32'd0
);

    // ------------------------------------------------------------------------
    // ALU Operation Encodings (ALU_Sel)
    // ------------------------------------------------------------------------
    localparam [3:0] ALU_ADD  = 4'b0000; // Addition: A + B
    localparam [3:0] ALU_SUB  = 4'b0001; // Subtraction: A - B
    localparam [3:0] ALU_AND  = 4'b0010; // Bitwise AND: A & B
    localparam [3:0] ALU_OR   = 4'b0011; // Bitwise OR: A | B
    localparam [3:0] ALU_XOR  = 4'b0100; // Bitwise XOR: A ^ B
    localparam [3:0] ALU_SLL  = 4'b0101; // Shift Left Logical: A << B[4:0]
    localparam [3:0] ALU_SRL  = 4'b0110; // Shift Right Logical: A >> B[4:0]
    localparam [3:0] ALU_SRA  = 4'b0111; // Shift Right Arithmetic: A >>> B[4:0]
    localparam [3:0] ALU_SLT  = 4'b1000; // Set Less Than (signed)
    localparam [3:0] ALU_SLTU = 4'b1001; // Set Less Than (unsigned)

    // ------------------------------------------------------------------------
    // Shift Amount Extraction
    // RV32I specifies that only the lower 5 bits of operand B define the shift
    // distance (0 to 31 bits).
    // ------------------------------------------------------------------------
    wire [4:0] shamt;
    assign shamt = B[4:0];

    // ------------------------------------------------------------------------
    // Combinational ALU Logic
    // Default assignment before case statement and explicit default branch
    // prevent inferred latches in synthesis.
    // ------------------------------------------------------------------------
    always @(*) begin
        Result = 32'd0;

        case (ALU_Sel)
            ALU_ADD:  Result = A + B;
            ALU_SUB:  Result = A - B;
            ALU_AND:  Result = A & B;
            ALU_OR:   Result = A | B;
            ALU_XOR:  Result = A ^ B;
            ALU_SLL:  Result = A << shamt;
            ALU_SRL:  Result = A >> shamt;
            ALU_SRA:  Result = $signed(A) >>> shamt;
            ALU_SLT:  Result = ($signed(A) < $signed(B)) ? 32'd1 : 32'd0;
            ALU_SLTU: Result = (A < B) ? 32'd1 : 32'd0;
            default:  Result = 32'd0;
        endcase
    end

    // ------------------------------------------------------------------------
    // Zero Flag
    // Continuously reflects whether the 32-bit ALU Result equals zero.
    // ------------------------------------------------------------------------
    assign Zero = (Result == 32'd0);

endmodule
