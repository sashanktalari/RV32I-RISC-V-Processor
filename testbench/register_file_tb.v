// ============================================================================
// Testbench:   register_file_tb
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Self-checking testbench for the 32 x 32-bit RV32I Register File
//              (rtl/core/register_file.v). Verifies synchronous active-high
//              reset, hardwired x0 = 0, independent read/write storage across
//              x1 - x31, simultaneous dual-port reads, asynchronous read
//              behavior, RegWrite gating, retention, boundary addresses,
//              sequential writes, overwrites, and 32-bit bit-pattern integrity.
//
// Waveform:    simulation/register_file_waveform.vcd
// ============================================================================

`timescale 1ns/1ps

module register_file_tb;

    // ------------------------------------------------------------------------
    // DUT Interface Signals
    // ------------------------------------------------------------------------
    reg         clk;
    reg         reset;
    reg         RegWrite;
    reg  [4:0]  ReadReg1;
    reg  [4:0]  ReadReg2;
    reg  [4:0]  WriteReg;
    reg  [31:0] WriteData;
    wire [31:0] ReadData1;
    wire [31:0] ReadData2;

    // ------------------------------------------------------------------------
    // Verification Scoreboard Counters & Loop Variable
    // ------------------------------------------------------------------------
    integer total_tests;
    integer pass_count;
    integer fail_count;
    integer idx;
    reg     clk_snapshot;

    // ------------------------------------------------------------------------
    // Instantiate Device Under Test (DUT)
    // ------------------------------------------------------------------------
    register_file dut (
        .clk       (clk),
        .reset     (reset),
        .RegWrite  (RegWrite),
        .ReadReg1  (ReadReg1),
        .ReadReg2  (ReadReg2),
        .WriteReg  (WriteReg),
        .WriteData (WriteData),
        .ReadData1 (ReadData1),
        .ReadData2 (ReadData2)
    );

    // ------------------------------------------------------------------------
    // Clock Generator: 10 ns period (100 MHz)
    // ------------------------------------------------------------------------
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // ------------------------------------------------------------------------
    // VCD Waveform Dump
    // ------------------------------------------------------------------------
    initial begin
        $dumpfile("simulation/register_file_waveform.vcd");
        $dumpvars(0, register_file_tb);
    end

    // ------------------------------------------------------------------------
    // Helper Task: Apply Synchronous Reset (aligned cleanly to negedge clk)
    // ------------------------------------------------------------------------
    task apply_sync_reset;
        begin
            @(negedge clk);
            reset    = 1'b1;
            RegWrite = 1'b0;
            @(posedge clk);
            #1;
            @(negedge clk);
            reset    = 1'b0;
        end
    endtask

    // ------------------------------------------------------------------------
    // Helper Task: Synchronous Write Attempt
    // Drives control and data at negedge clk so signals are stable before
    // posedge clk, then waits for posedge clk + 1 ns.
    // ------------------------------------------------------------------------
    task write_reg;
        input [4:0]  addr;
        input [31:0] data;
        input        wr_en;
        begin
            @(negedge clk);
            WriteReg  = addr;
            WriteData = data;
            RegWrite  = wr_en;
            @(posedge clk);
            #1;
            @(negedge clk);
            RegWrite  = 1'b0;
        end
    endtask

    // ------------------------------------------------------------------------
    // Checking Task: Asynchronous Read Port 1 (uses !== to catch X/Z)
    // ------------------------------------------------------------------------
    task check_read1;
        input [4:0]   addr;
        input [31:0]  exp_data;
        input [319:0] test_name;
        begin
            ReadReg1 = addr;
            #1;
            total_tests = total_tests + 1;
            if (ReadData1 !== exp_data) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | P1[x%02d]=0x%08h (exp 0x%08h)",
                         total_tests, test_name, addr, ReadData1, exp_data);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | P1[x%02d]=0x%08h (exp 0x%08h)",
                         total_tests, test_name, addr, ReadData1, exp_data);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Checking Task: Asynchronous Read Port 2 (uses !== to catch X/Z)
    // ------------------------------------------------------------------------
    task check_read2;
        input [4:0]   addr;
        input [31:0]  exp_data;
        input [319:0] test_name;
        begin
            ReadReg2 = addr;
            #1;
            total_tests = total_tests + 1;
            if (ReadData2 !== exp_data) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | P2[x%02d]=0x%08h (exp 0x%08h)",
                         total_tests, test_name, addr, ReadData2, exp_data);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | P2[x%02d]=0x%08h (exp 0x%08h)",
                         total_tests, test_name, addr, ReadData2, exp_data);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Checking Task: Simultaneous Dual-Port Read Check (uses !==)
    // ------------------------------------------------------------------------
    task check_both_ports;
        input [4:0]   addr1;
        input [31:0]  exp1;
        input [4:0]   addr2;
        input [31:0]  exp2;
        input [319:0] test_name;
        begin
            ReadReg1 = addr1;
            ReadReg2 = addr2;
            #1;
            total_tests = total_tests + 1;
            if ((ReadData1 !== exp1) || (ReadData2 !== exp2)) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | P1[x%02d]=0x%08h (exp 0x%08h), P2[x%02d]=0x%08h (exp 0x%08h)",
                         total_tests, test_name, addr1, ReadData1, exp1, addr2, ReadData2, exp2);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | P1[x%02d]=0x%08h (exp 0x%08h), P2[x%02d]=0x%08h (exp 0x%08h)",
                         total_tests, test_name, addr1, ReadData1, exp1, addr2, ReadData2, exp2);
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
        reset       = 1'b0;
        RegWrite    = 1'b0;
        ReadReg1    = 5'd0;
        ReadReg2    = 5'd0;
        WriteReg    = 5'd0;
        WriteData   = 32'd0;

        $display("================================================================================");
        $display("  RV32I 32 x 32-bit Register File Self-Checking Verification Suite");
        $display("================================================================================");

        // --------------------------------------------------------------------
        // Test Group 1: Initial Synchronous Reset Clears x0 - x31
        // --------------------------------------------------------------------
        apply_sync_reset;
        for (idx = 0; idx < 32; idx = idx + 1) begin
            check_read1(idx[4:0], 32'h0000_0000, "Init reset check P1");
        end
        check_both_ports(5'd0, 32'h0000_0000, 5'd31, 32'h0000_0000, "Init reset x0/x31 both ports");

        // --------------------------------------------------------------------
        // Test Group 2: Basic Writes and Reads (x1, x2, x31)
        // --------------------------------------------------------------------
        write_reg(5'd1,  32'h1111_2222, 1'b1);
        check_read1(5'd1, 32'h1111_2222, "Write/Read x1 via P1");

        write_reg(5'd2,  32'h3333_4444, 1'b1);
        check_read2(5'd2, 32'h3333_4444, "Write/Read x2 via P2");

        write_reg(5'd31, 32'hDEAD_BEEF, 1'b1);
        check_read1(5'd31, 32'hDEAD_BEEF, "Write/Read x31 via P1");

        // --------------------------------------------------------------------
        // Test Group 3: Simultaneous Dual-Port Reads (Different & Same Reg)
        // --------------------------------------------------------------------
        check_both_ports(5'd1,  32'h1111_2222, 5'd2,  32'h3333_4444, "Simul read diff: x1 & x2");
        check_both_ports(5'd31, 32'hDEAD_BEEF, 5'd1,  32'h1111_2222, "Simul read diff: x31 & x1");
        check_both_ports(5'd31, 32'hDEAD_BEEF, 5'd31, 32'hDEAD_BEEF, "Simul read same: x31 & x31");
        check_both_ports(5'd0,  32'h0000_0000, 5'd0,  32'h0000_0000, "Simul read same: x0 & x0");

        // --------------------------------------------------------------------
        // Test Group 4: RegWrite = 0 Prevents Writes
        // --------------------------------------------------------------------
        write_reg(5'd1, 32'hCAFE_BABE, 1'b0);
        check_read1(5'd1, 32'h1111_2222, "RegWrite=0 blocks overwrite x1");

        write_reg(5'd5, 32'h1234_5678, 1'b0);
        check_read2(5'd5, 32'h0000_0000, "RegWrite=0 blocks write x5");

        // --------------------------------------------------------------------
        // Test Group 5: Hardwired x0 Ignores Writes
        // --------------------------------------------------------------------
        write_reg(5'd0, 32'hFFFF_FFFF, 1'b1);
        check_both_ports(5'd0, 32'h0000_0000, 5'd0, 32'h0000_0000, "Write 0xFFFFFFFF to x0 ignored");

        write_reg(5'd0, 32'h1234_5678, 1'b1);
        check_both_ports(5'd0, 32'h0000_0000, 5'd0, 32'h0000_0000, "Write 0x12345678 to x0 ignored");

        // --------------------------------------------------------------------
        // Test Group 6: Asynchronous Read Without Clock Edge
        // --------------------------------------------------------------------
        @(negedge clk);
        clk_snapshot = clk;
        ReadReg1     = 5'd2;
        ReadReg2     = 5'd31;
        #1;
        total_tests = total_tests + 1;
        if ((clk !== clk_snapshot) || (ReadData1 !== 32'h3333_4444) || (ReadData2 !== 32'hDEAD_BEEF)) begin
            fail_count = fail_count + 1;
            $display("[FAIL] %03d | Async read no clk edge | clk=%b->%b P1=0x%08h P2=0x%08h",
                     total_tests, clk_snapshot, clk, ReadData1, ReadData2);
        end else begin
            pass_count = pass_count + 1;
            $display("[PASS] %03d | Async read no clk edge | clk=%b->%b P1=0x%08h P2=0x%08h",
                     total_tests, clk_snapshot, clk, ReadData1, ReadData2);
        end

        // --------------------------------------------------------------------
        // Test Group 7: Register Retention, Sequential Writes & Overwrites
        // --------------------------------------------------------------------
        write_reg(5'd10, 32'h0102_0304, 1'b1);
        write_reg(5'd11, 32'h0506_0708, 1'b1);
        write_reg(5'd12, 32'h090A_0B0C, 1'b1);
        write_reg(5'd15, 32'h1515_1515, 1'b1);
        write_reg(5'd16, 32'h1616_1616, 1'b1);
        write_reg(5'd30, 32'h3030_3030, 1'b1);

        check_both_ports(5'd1,  32'h1111_2222, 5'd2,  32'h3333_4444, "Retention check x1 & x2");
        check_both_ports(5'd10, 32'h0102_0304, 5'd11, 32'h0506_0708, "Seq write check x10 & x11");
        check_both_ports(5'd12, 32'h090A_0B0C, 5'd31, 32'hDEAD_BEEF, "Retention check x12 & x31");
        check_both_ports(5'd15, 32'h1515_1515, 5'd16, 32'h1616_1616, "Boundary check x15 & x16");
        check_both_ports(5'd30, 32'h3030_3030, 5'd31, 32'hDEAD_BEEF, "Boundary check x30 & x31");

        // Overwrite existing register x10 multiple times
        write_reg(5'd10, 32'hABCD_EF01, 1'b1);
        check_read1(5'd10, 32'hABCD_EF01, "Overwrite x10 first time");
        write_reg(5'd10, 32'h89AB_CDEF, 1'b1);
        check_read1(5'd10, 32'h89AB_CDEF, "Overwrite x10 second time");

        // --------------------------------------------------------------------
        // Test Group 8: 32-bit Data Patterns
        // --------------------------------------------------------------------
        write_reg(5'd20, 32'h0000_0000, 1'b1);
        write_reg(5'd21, 32'hFFFF_FFFF, 1'b1);
        write_reg(5'd22, 32'hAAAA_AAAA, 1'b1);
        write_reg(5'd23, 32'h5555_5555, 1'b1);
        write_reg(5'd24, 32'h8000_0000, 1'b1);
        write_reg(5'd25, 32'h7FFF_FFFF, 1'b1);

        check_both_ports(5'd20, 32'h0000_0000, 5'd21, 32'hFFFF_FFFF, "Pattern 0x00000000 & 0xFFFFFFFF");
        check_both_ports(5'd22, 32'hAAAA_AAAA, 5'd23, 32'h5555_5555, "Pattern 0xAAAAAAAA & 0x55555555");
        check_both_ports(5'd24, 32'h8000_0000, 5'd25, 32'h7FFF_FFFF, "Pattern 0x80000000 & 0x7FFFFFFF");

        // --------------------------------------------------------------------
        // Test Group 9: Synchronous Read/Write Timing (Same Register)
        // Before posedge clk, read returns old value; after posedge clk, new.
        // --------------------------------------------------------------------
        @(negedge clk);
        ReadReg1  = 5'd1;
        WriteReg  = 5'd1;
        WriteData = 32'hBEEF_CAFE;
        RegWrite  = 1'b1;
        #1;
        check_read1(5'd1, 32'h1111_2222, "Before posedge: old x1 retained");
        @(posedge clk);
        #1;
        check_read1(5'd1, 32'hBEEF_CAFE, "After posedge: new x1 visible");
        @(negedge clk);
        RegWrite = 1'b0;

        // --------------------------------------------------------------------
        // Test Group 10: Synchronous Reset Timing Verification
        // Reset asserted while clk is low must NOT clear before posedge clk;
        // it must clear x1 - x31 on posedge clk.
        // --------------------------------------------------------------------
        @(negedge clk);
        reset    = 1'b1;
        RegWrite = 1'b0;
        #1;
        check_read1(5'd1,  32'hBEEF_CAFE, "Pre-posedge reset: x1 unchanged");
        check_read2(5'd31, 32'hDEAD_BEEF, "Pre-posedge reset: x31 unchanged");

        @(posedge clk);
        #1;
        @(negedge clk);
        reset = 1'b0;

        for (idx = 0; idx < 32; idx = idx + 1) begin
            check_read2(idx[4:0], 32'h0000_0000, "Post-write reset clears P2");
        end

        // --------------------------------------------------------------------
        // Test Group 11: Writing After Reset Works Properly
        // --------------------------------------------------------------------
        write_reg(5'd1,  32'hA5A5_5A5A, 1'b1);
        write_reg(5'd16, 32'h1357_2468, 1'b1);
        write_reg(5'd31, 32'hFEDC_BA98, 1'b1);

        check_both_ports(5'd1,  32'hA5A5_5A5A, 5'd16, 32'h1357_2468, "Post-reset write x1 & x16");
        check_both_ports(5'd31, 32'hFEDC_BA98, 5'd0,  32'h0000_0000, "Post-reset write x31 & x0=0");

        // --------------------------------------------------------------------
        // Verification Summary
        // --------------------------------------------------------------------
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
