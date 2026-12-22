// ============================================================================
// Module:      data_memory
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Parameterized, byte-addressable, little-endian 32-bit RV32I
//              Data Memory supporting all standard RV32I load and store
//              instructions:
//                Load : LB (000), LH (001), LW (010), LBU (100), LHU (101)
//                Store: SB (000), SH (001), SW (010)
//              Enforces strict alignment, full-width range validation (no
//              high-address aliasing), unsupported funct3 rejection, and
//              rejects simultaneous MemRead & MemWrite requests.
//
// Standards:   Synthesizable Verilog-2001 (compatible with Icarus Verilog
//              -g2005 / -g2012, Vivado, Quartus, Yosys).
// ============================================================================

`timescale 1ns/1ps

module data_memory #(
    parameter integer DEPTH = 256,
    parameter integer ADDR_WIDTH = 8
) (
    input  wire        clk,            // System clock (synchronous stores on posedge)
    input  wire        MemRead,        // Load request enable (active high)
    input  wire        MemWrite,       // Store request enable (active high)
    input  wire [2:0]  funct3,         // RV32I transfer width / signedness field
    input  wire [31:0] address,        // 32-bit byte address
    input  wire [31:0] write_data,     // 32-bit store data (LSB/halfword/word)
    output reg  [31:0] read_data,      // 32-bit load data (0 when inactive/invalid)
    output reg         address_valid   // 1 if active request is legal, aligned, in-range
);

    // ------------------------------------------------------------------------
    // RV32I Load / Store funct3 Encodings
    // ------------------------------------------------------------------------
    localparam [2:0] F3_LB  = 3'b000; // Load Byte (signed)
    localparam [2:0] F3_LH  = 3'b001; // Load Halfword (signed)
    localparam [2:0] F3_LW  = 3'b010; // Load Word
    localparam [2:0] F3_LBU = 3'b100; // Load Byte Unsigned
    localparam [2:0] F3_LHU = 3'b101; // Load Halfword Unsigned

    localparam [2:0] F3_SB  = 3'b000; // Store Byte
    localparam [2:0] F3_SH  = 3'b001; // Store Halfword
    localparam [2:0] F3_SW  = 3'b010; // Store Word

    localparam [31:0] DEPTH_U32 = DEPTH;

    // ------------------------------------------------------------------------
    // Memory Array: DEPTH words x 32 bits (default 256 words = 1024 bytes)
    // Little-endian lane mapping inside each 32-bit word:
    //   byte_offset 2'b00 -> bits [7:0]   (lowest byte address)
    //   byte_offset 2'b01 -> bits [15:8]
    //   byte_offset 2'b10 -> bits [23:16]
    //   byte_offset 2'b11 -> bits [31:24] (highest byte address)
    // ------------------------------------------------------------------------
    reg [31:0] mem [0:DEPTH-1];

    // Deterministic zero initialization for simulation / FPGA power-up
    integer i;
    initial begin
        for (i = 0; i < DEPTH; i = i + 1) begin
            mem[i] = 32'h0000_0000;
        end
    end

    // ------------------------------------------------------------------------
    // Address Decoding, Alignment, and Full-Width Range Validation
    // Checking ({2'b00, address[31:2]} < DEPTH_U32) ensures high address bits
    // are never truncated in a way that causes memory aliasing.
    // ------------------------------------------------------------------------
    wire [ADDR_WIDTH-1:0] word_index;
    wire [1:0]            byte_offset;
    wire                  in_word_range;
    wire                  word_idx_ok;

    wire                  load_funct3_ok;
    wire                  store_funct3_ok;
    wire                  load_aligned;
    wire                  store_aligned;

    wire                  valid_read;
    wire                  valid_write;

    assign word_index    = address[ADDR_WIDTH+1:2];
    assign byte_offset   = address[1:0];
    assign in_word_range = ({2'b00, address[31:2]} < DEPTH_U32);
    assign word_idx_ok   = ({{(32-ADDR_WIDTH){1'b0}}, word_index} < DEPTH_U32);

    assign load_funct3_ok = (funct3 == F3_LB)  ||
                            (funct3 == F3_LH)  ||
                            (funct3 == F3_LW)  ||
                            (funct3 == F3_LBU) ||
                            (funct3 == F3_LHU);

    assign store_funct3_ok = (funct3 == F3_SB) ||
                             (funct3 == F3_SH) ||
                             (funct3 == F3_SW);

    // Alignment rules:
    //   Byte     (LB, LBU, SB): any byte address allowed
    //   Halfword (LH, LHU, SH): address[0] must be 0
    //   Word     (LW, SW)     : address[1:0] must be 2'b00
    assign load_aligned =
        ((funct3 == F3_LB)  || (funct3 == F3_LBU)) ? 1'b1 :
        ((funct3 == F3_LH)  || (funct3 == F3_LHU)) ? (byte_offset[0] == 1'b0) :
        (funct3 == F3_LW)                          ? (byte_offset == 2'b00) :
                                                     1'b0;

    assign store_aligned =
        (funct3 == F3_SB) ? 1'b1 :
        (funct3 == F3_SH) ? (byte_offset[0] == 1'b0) :
        (funct3 == F3_SW) ? (byte_offset == 2'b00) :
                            1'b0;

    // Simultaneous MemRead and MemWrite is treated as invalid (no store occurs)
    assign valid_read  = MemRead  && !MemWrite && in_word_range && word_idx_ok &&
                         load_aligned  && load_funct3_ok;
    assign valid_write = MemWrite && !MemRead  && in_word_range && word_idx_ok &&
                         store_aligned && store_funct3_ok;

    // ------------------------------------------------------------------------
    // Synchronous Store Logic (Positive Clock Edge, Little-Endian Byte Lanes)
    // Only updates addressed bytes; all unaffected bytes are preserved.
    // Invalid, misaligned, out-of-range, or conflicting stores are ignored.
    // ------------------------------------------------------------------------
    always @(posedge clk) begin
        if (valid_write) begin
            case (funct3)
                F3_SB: begin
                    case (byte_offset)
                        2'b00: mem[word_index][7:0]   <= write_data[7:0];
                        2'b01: mem[word_index][15:8]  <= write_data[7:0];
                        2'b10: mem[word_index][23:16] <= write_data[7:0];
                        2'b11: mem[word_index][31:24] <= write_data[7:0];
                    endcase
                end

                F3_SH: begin
                    if (byte_offset[1] == 1'b0) begin
                        mem[word_index][15:0]  <= write_data[15:0];
                    end else begin
                        mem[word_index][31:16] <= write_data[15:0];
                    end
                end

                F3_SW: begin
                    mem[word_index] <= write_data;
                end

                default: begin
                    // Guarded by store_funct3_ok; no write performed
                end
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // Combinational Load Logic and address_valid Output
    // Returns 32'd0 whenever MemRead is disabled or request is invalid.
    // ------------------------------------------------------------------------
    reg [31:0] selected_word;
    reg [7:0]  selected_byte;
    reg [15:0] selected_half;

    always @(*) begin
        read_data     = 32'h0000_0000;
        address_valid = valid_read || valid_write;
        selected_word = 32'h0000_0000;
        selected_byte = 8'h00;
        selected_half = 16'h0000;

        if (valid_read) begin
            selected_word = mem[word_index];

            case (byte_offset)
                2'b00: selected_byte = selected_word[7:0];
                2'b01: selected_byte = selected_word[15:8];
                2'b10: selected_byte = selected_word[23:16];
                2'b11: selected_byte = selected_word[31:24];
            endcase

            selected_half = (byte_offset[1] == 1'b0) ? selected_word[15:0]
                                                     : selected_word[31:16];

            case (funct3)
                F3_LB:   read_data = {{24{selected_byte[7]}},  selected_byte};
                F3_LH:   read_data = {{16{selected_half[15]}}, selected_half};
                F3_LW:   read_data = selected_word;
                F3_LBU:  read_data = {24'h000000, selected_byte};
                F3_LHU:  read_data = {16'h0000,   selected_half};
                default: read_data = 32'h0000_0000;
            endcase
        end
    end

endmodule
