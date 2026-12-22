// ============================================================================
// Testbench:   alu_tb
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Self-checking testbench for the 32-bit RISC-V ALU (alu.v).
//              Tests all 10 supported operations, Zero flag behavior, signed
//              vs. unsigned comparisons, logical vs. arithmetic shifts, 5-bit
//              shift amount masking, overflow/underflow wraparound, shift
//              boundary conditions, and invalid ALU_Sel default handling.
//
// Waveform:    simulation/alu_waveform.vcd
// ============================================================================

`timescale 1ns/1ps

module alu_tb;

    // ------------------------------------------------------------------------
    // ALU Operation Encodings (matches rtl/core/alu.v)
    // ------------------------------------------------------------------------
    localparam [3:0] ALU_ADD  = 4'b0000;
    localparam [3:0] ALU_SUB  = 4'b0001;
    localparam [3:0] ALU_AND  = 4'b0010;
    localparam [3:0] ALU_OR   = 4'b0011;
    localparam [3:0] ALU_XOR  = 4'b0100;
    localparam [3:0] ALU_SLL  = 4'b0101;
    localparam [3:0] ALU_SRL  = 4'b0110;
    localparam [3:0] ALU_SRA  = 4'b0111;
    localparam [3:0] ALU_SLT  = 4'b1000;
    localparam [3:0] ALU_SLTU = 4'b1001;

    // ------------------------------------------------------------------------
    // DUT Interface Signals
    // ------------------------------------------------------------------------
    reg  [31:0] A;
    reg  [31:0] B;
    reg  [3:0]  ALU_Sel;
    wire [31:0] Result;
    wire        Zero;

    // ------------------------------------------------------------------------
    // Verification Scoreboard Counters
    // ------------------------------------------------------------------------
    integer total_tests;
    integer pass_count;
    integer fail_count;

    // ------------------------------------------------------------------------
    // Instantiate Device Under Test (DUT)
    // ------------------------------------------------------------------------
    alu dut (
        .A       (A),
        .B       (B),
        .ALU_Sel (ALU_Sel),
        .Result  (Result),
        .Zero    (Zero)
    );

    // ------------------------------------------------------------------------
    // VCD Waveform Dump
    // ------------------------------------------------------------------------
    initial begin
        $dumpfile("simulation/alu_waveform.vcd");
        $dumpvars(0, alu_tb);
    end

    // ------------------------------------------------------------------------
    // Self-Checking Verification Task
    // Drives inputs, waits for combinational settling, compares Result and
    // Zero using case equality (===) to catch X/Z states, and updates counts.
    // ------------------------------------------------------------------------
    task check_alu;
        input [31:0]  test_a;
        input [31:0]  test_b;
        input [3:0]   test_sel;
        input [31:0]  exp_result;
        input         exp_zero;
        input [319:0] test_name;
        begin
            A       = test_a;
            B       = test_b;
            ALU_Sel = test_sel;
            #10;

            total_tests = total_tests + 1;
            if ((Result === exp_result) && (Zero === exp_zero)) begin
                pass_count = pass_count + 1;
                $display("[PASS] %02d | %0s | Sel=%b A=0x%08h B=0x%08h | Res=0x%08h (exp 0x%08h) Z=%b (exp %b)",
                         total_tests, test_name, test_sel, test_a, test_b, Result, exp_result, Zero, exp_zero);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %02d | %0s | Sel=%b A=0x%08h B=0x%08h | Res=0x%08h (exp 0x%08h) Z=%b (exp %b)",
                         total_tests, test_name, test_sel, test_a, test_b, Result, exp_result, Zero, exp_zero);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Test Stimulus Execution
    // ------------------------------------------------------------------------
    initial begin
        total_tests = 0;
        pass_count  = 0;
        fail_count  = 0;
        A           = 32'd0;
        B           = 32'd0;
        ALU_Sel     = 4'b0000;

        $display("================================================================================");
        $display("  RV32I 32-bit ALU Self-Checking Verification Suite");
        $display("================================================================================");

        // ---- ADD (0000) ----
        check_alu(32'd10,        32'd5,         ALU_ADD,  32'd15,        1'b0, "ADD: 10 + 5");
        check_alu(32'd0,         32'd0,         ALU_ADD,  32'd0,         1'b1, "ADD: 0 + 0 (Zero)");
        check_alu(32'hFFFF_FFFF, 32'd1,         ALU_ADD,  32'h0000_0000, 1'b1, "ADD: 0xFFFFFFFF + 1 wrap");
        check_alu(32'h7FFF_FFFF, 32'd1,         ALU_ADD,  32'h8000_0000, 1'b0, "ADD: INT_MAX + 1 overflow");
        check_alu(-32'd10,       -32'd5,        ALU_ADD,  -32'd15,       1'b0, "ADD: -10 + -5");

        // ---- SUB (0001) ----
        check_alu(32'd10,        32'd5,         ALU_SUB,  32'd5,         1'b0, "SUB: 10 - 5");
        check_alu(32'd10,        32'd10,        ALU_SUB,  32'd0,         1'b1, "SUB: 10 - 10 (Zero)");
        check_alu(32'd5,         32'd10,        ALU_SUB,  -32'd5,        1'b0, "SUB: 5 - 10 (negative)");
        check_alu(32'd0,         32'd1,         ALU_SUB,  32'hFFFF_FFFF, 1'b0, "SUB: 0 - 1 underflow");

        // ---- AND (0010) ----
        check_alu(32'd10,        32'd5,         ALU_AND,  32'd0,         1'b1, "AND: 10 & 5 (Zero)");
        check_alu(32'hAAAA_5555, 32'h0F0F_0F0F, ALU_AND,  32'h0A0A_0505, 1'b0, "AND: mask pattern");

        // ---- OR (0011) ----
        check_alu(32'd10,        32'd5,         ALU_OR,   32'd15,        1'b0, "OR: 10 | 5");
        check_alu(32'd0,         32'd0,         ALU_OR,   32'd0,         1'b1, "OR: 0 | 0 (Zero)");

        // ---- XOR (0100) ----
        check_alu(32'd10,        32'd5,         ALU_XOR,  32'd15,        1'b0, "XOR: 10 ^ 5");
        check_alu(32'hDEAD_BEEF, 32'hDEAD_BEEF, ALU_XOR,  32'h0000_0000, 1'b1, "XOR: self cancel (Zero)");

        // ---- SLL (0101) ----
        check_alu(32'd10,        32'd5,         ALU_SLL,  32'd320,       1'b0, "SLL: 10 << 5");
        check_alu(32'h0000_0001, 32'd31,        ALU_SLL,  32'h8000_0000, 1'b0, "SLL: 1 << 31 (boundary)");
        check_alu(32'h1234_5678, 32'd0,         ALU_SLL,  32'h1234_5678, 1'b0, "SLL: shift by 0");
        check_alu(32'h0000_0001, 32'd33,        ALU_SLL,  32'h0000_0002, 1'b0, "SLL: B=33 masked to 1");
        check_alu(32'h8000_0000, 32'd1,         ALU_SLL,  32'h0000_0000, 1'b1, "SLL: MSB shifted out (Zero)");

        // ---- SRL (0110) ----
        check_alu(32'h8000_0000, 32'd4,         ALU_SRL,  32'h0800_0000, 1'b0, "SRL: 0x80000000 >> 4");
        check_alu(32'h8000_0000, 32'd31,        ALU_SRL,  32'h0000_0001, 1'b0, "SRL: 0x80000000 >> 31");
        check_alu(32'h8000_0000, 32'd36,        ALU_SRL,  32'h0800_0000, 1'b0, "SRL: B=36 masked to 4");
        check_alu(32'h0000_0001, 32'd1,         ALU_SRL,  32'h0000_0000, 1'b1, "SRL: LSB shifted out (Zero)");

        // ---- SRA (0111) ----
        check_alu(32'hFFFF_FFF0, 32'd2,         ALU_SRA,  32'hFFFF_FFFC, 1'b0, "SRA: -16 >>> 2 (neg)");
        check_alu(32'h8000_0000, 32'd31,        ALU_SRA,  32'hFFFF_FFFF, 1'b0, "SRA: 0x80000000 >>> 31");
        check_alu(32'h7000_0000, 32'd4,         ALU_SRA,  32'h0700_0000, 1'b0, "SRA: positive >>> 4");
        check_alu(32'hFFFF_FFF0, 32'd34,        ALU_SRA,  32'hFFFF_FFFC, 1'b0, "SRA: B=34 masked to 2");
        check_alu(32'hFFFF_FFFF, 32'd31,        ALU_SRA,  32'hFFFF_FFFF, 1'b0, "SRA: -1 >>> 31");

        // ---- SLT (1000) ----
        check_alu(-32'd1,        32'd1,         ALU_SLT,  32'd1,         1'b0, "SLT: -1 < +1 (signed true)");
        check_alu(32'd1,         -32'd1,        ALU_SLT,  32'd0,         1'b1, "SLT: +1 < -1 (signed false)");
        check_alu(-32'd5,        -32'd5,        ALU_SLT,  32'd0,         1'b1, "SLT: -5 < -5 (equal)");
        check_alu(32'h8000_0000, 32'h7FFF_FFFF, ALU_SLT,  32'd1,         1'b0, "SLT: INT_MIN < INT_MAX");

        // ---- SLTU (1001) ----
        check_alu(32'hFFFF_FFFF, 32'd1,         ALU_SLTU, 32'd0,         1'b1, "SLTU: 0xFFFFFFFF < 1 (false)");
        check_alu(32'd1,         32'hFFFF_FFFF, ALU_SLTU, 32'd1,         1'b0, "SLTU: 1 < 0xFFFFFFFF (true)");
        check_alu(32'd5,         32'd5,         ALU_SLTU, 32'd0,         1'b1, "SLTU: 5 < 5 (equal)");

        // ---- Invalid ALU_Sel (Default Case) ----
        check_alu(32'h1234_5678, 32'h8765_4321, 4'b1010,  32'd0,         1'b1, "DEFAULT: invalid sel 1010");
        check_alu(32'hFFFF_FFFF, 32'hFFFF_FFFF, 4'b1111,  32'd0,         1'b1, "DEFAULT: invalid sel 1111");

        // ---- Verification Summary ----
        $display("================================================================================");
        $display("  VERIFICATION SUMMARY");
        $display("  Total Tests : %0d", total_tests);
        $display("  Passed      : %0d", pass_count);
        $display("  Failed      : %0d", fail_count);
        if (fail_count == 0) begin
            $display("  Status      : ALL TESTS PASSED");
        end else begin
            $display("  Status      : VERIFICATION FAILED");
        end
        $display("================================================================================");

        $finish;
    end

endmodule
