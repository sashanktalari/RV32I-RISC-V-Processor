// ============================================================================
// Module:      instruction_memory
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Parameterized, read-only, asynchronously read 32-bit RV32I
//              Instruction Memory (ROM). Converts byte-addressed 32-bit PC
//              into a word index, enforces word alignment and range checking
//              (preventing high-address aliasing), and returns RV32I NOP
//              (32'h0000_0013) with address_valid = 0 on invalid accesses.
//
// Notes:       $readmemh is used strictly as a simulation/FPGA initialization
//              mechanism, NOT as a runtime write port. There is no clock or
//              write port in this module.
// Standards:   Synthesizable Verilog-2001 (compatible with Icarus Verilog
//              -g2005 / -g2012, Vivado, Quartus, Yosys).
// ============================================================================

`timescale 1ns/1ps

module instruction_memory #(
    parameter integer DEPTH = 256,
    parameter integer ADDR_WIDTH = 8,
    parameter INIT_FILE = "simulation/instruction_memory.hex"
) (
    input  wire [31:0] pc,             // Byte-addressed 32-bit program counter
    output reg  [31:0] instruction,    // 32-bit instruction output (NOP if invalid)
    output reg         address_valid   // 1 if aligned and within [0, DEPTH*4 - 4]
);

    // ------------------------------------------------------------------------
    // Constants
    // ------------------------------------------------------------------------
    localparam [31:0] NOP_INSTR = 32'h0000_0013; // ADDI x0, x0, 0
    localparam [31:0] DEPTH_U32 = DEPTH;

    // ------------------------------------------------------------------------
    // Instruction Memory Storage Array (DEPTH words x 32 bits)
    // ------------------------------------------------------------------------
    reg [31:0] mem [0:DEPTH-1];

    // ------------------------------------------------------------------------
    // Program Initialization (simulation / power-up ROM loading)
    // All locations default to RV32I NOP before optional $readmemh load.
    // ------------------------------------------------------------------------
    integer i;
    initial begin
        for (i = 0; i < DEPTH; i = i + 1) begin
            mem[i] = NOP_INSTR;
        end
        if (INIT_FILE != "") begin
            $readmemh(INIT_FILE, mem);
        end
    end

    // ------------------------------------------------------------------------
    // Word-Index Extraction and Range Checking
    // Converts byte-addressed PC into word index pc[ADDR_WIDTH+1:2].
    // Checking full upper bits ({2'b00, pc[31:2]} < DEPTH_U32) prevents
    // high PC addresses from aliasing back into the memory array.
    // ------------------------------------------------------------------------
    wire [ADDR_WIDTH-1:0] word_index;
    wire                  aligned;
    wire                  in_range;

    assign word_index = pc[ADDR_WIDTH+1:2];
    assign aligned    = (pc[1:0] == 2'b00);
    assign in_range   = ({2'b00, pc[31:2]} < DEPTH_U32);

    // ------------------------------------------------------------------------
    // Asynchronous Read Logic (No Clock, No Latches)
    // ------------------------------------------------------------------------
    always @(*) begin
        if (aligned && in_range && ({{(32-ADDR_WIDTH){1'b0}}, word_index} < DEPTH_U32)) begin
            address_valid = 1'b1;
            instruction   = mem[word_index];
        end else begin
            address_valid = 1'b0;
            instruction   = NOP_INSTR;
        end
    end

endmodule
