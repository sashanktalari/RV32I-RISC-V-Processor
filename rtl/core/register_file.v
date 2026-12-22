// ============================================================================
// Module:      register_file
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: 32 x 32-bit RISC-V general-purpose register file (x0 - x31)
//              with two asynchronous read ports, one synchronous write port,
//              active-high synchronous reset, and x0 hardwired to zero.
//
// Standards:   Synthesizable Verilog-2001 (compatible with Icarus Verilog
//              -g2005 / -g2012, Vivado, Quartus, Yosys).
// ============================================================================

`timescale 1ns/1ps

module register_file (
    input  wire        clk,        // System clock (positive-edge triggered)
    input  wire        reset,      // Active-high synchronous reset
    input  wire        RegWrite,   // Write enable (active high)
    input  wire [4:0]  ReadReg1,   // Read port 1 register address (x0 - x31)
    input  wire [4:0]  ReadReg2,   // Read port 2 register address (x0 - x31)
    input  wire [4:0]  WriteReg,   // Write port register address (x0 - x31)
    input  wire [31:0] WriteData,  // 32-bit data to write
    output wire [31:0] ReadData1,  // Asynchronous read port 1 output
    output wire [31:0] ReadData2   // Asynchronous read port 2 output
);

    // ------------------------------------------------------------------------
    // Register Storage Array: 32 registers, each 32 bits wide
    // ------------------------------------------------------------------------
    reg [31:0] registers [0:31];

    integer i;

    // ------------------------------------------------------------------------
    // Synchronous Reset and Write Port
    // - Active-high synchronous reset clears x0 - x31 on posedge clk.
    // - Writes occur on posedge clk only when RegWrite is high and
    //   WriteReg != 5'd0 (writes to x0 are silently ignored).
    // ------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            for (i = 0; i < 32; i = i + 1) begin
                registers[i] <= 32'd0;
            end
        end else if (RegWrite && (WriteReg != 5'd0)) begin
            registers[WriteReg] <= WriteData;
        end
    end

    // ------------------------------------------------------------------------
    // Asynchronous Read Ports
    // - Outputs update immediately whenever ReadReg1 / ReadReg2 or the
    //   addressed register contents change (no clock edge required).
    // - Register x0 is permanently hardwired to 32'h0000_0000.
    // ------------------------------------------------------------------------
    assign ReadData1 = (ReadReg1 == 5'd0) ? 32'd0 : registers[ReadReg1];
    assign ReadData2 = (ReadReg2 == 5'd0) ? 32'd0 : registers[ReadReg2];

endmodule
