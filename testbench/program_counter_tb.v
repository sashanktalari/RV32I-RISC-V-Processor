// ============================================================================
// Testbench:   program_counter_tb
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Self-checking reference-model testbench for the 32-bit RV32I
//              Program Counter (rtl/core/program_counter.v). Tests reset,
//              sequential PC+4, branch/jump targets, control priority,
//              enable/stall holding, boundary wraparound, and deterministic
//              randomized control sequences.
//
// Waveform:    simulation/program_counter_waveform.vcd
// ============================================================================

`timescale 1ns/1ps

module program_counter_tb;

    // ------------------------------------------------------------------------
    // DUT Interface Signals
    // ------------------------------------------------------------------------
    reg         clk;
    reg         reset;
    reg         enable;
    reg         branch;
    reg         jump;
    reg  [31:0] branch_target;
    reg  [31:0] jump_target;
    wire [31:0] pc;

    // ------------------------------------------------------------------------
    // Independent Reference Model & Verification Counters
    // ------------------------------------------------------------------------
    reg  [31:0] expected_pc;
    integer     total_tests;
    integer     pass_count;
    integer     fail_count;
    integer     seed;
    integer     i;

    reg         r_rst;
    reg         r_en;
    reg         r_br;
    reg         r_jmp;
    reg  [31:0] r_bt;
    reg  [31:0] r_jt;
    reg  [31:0] rng_val;
    reg  [31:0] prev_pc;

    // ------------------------------------------------------------------------
    // Instantiate Device Under Test (DUT)
    // ------------------------------------------------------------------------
    program_counter dut (
        .clk           (clk),
        .reset         (reset),
        .enable        (enable),
        .branch        (branch),
        .jump          (jump),
        .branch_target (branch_target),
        .jump_target   (jump_target),
        .pc            (pc)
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
        $dumpfile("simulation/program_counter_waveform.vcd");
        $dumpvars(0, program_counter_tb);
    end

    // ------------------------------------------------------------------------
    // Self-Checking Step Task with Independent Reference Model
    // Drives stimulus on negedge clk (away from posedge clk), updates the
    // reference model expected_pc, waits for posedge clk + 1 ns for NBA
    // settling, and checks pc !== expected_pc to catch X/Z states.
    // ------------------------------------------------------------------------
    task step_and_check;
        input         t_reset;
        input         t_enable;
        input         t_branch;
        input         t_jump;
        input  [31:0] t_branch_target;
        input  [31:0] t_jump_target;
        input [319:0] test_name;
        begin
            @(negedge clk);
            reset         = t_reset;
            enable        = t_enable;
            branch        = t_branch;
            jump          = t_jump;
            branch_target = t_branch_target;
            jump_target   = t_jump_target;

            // Independent reference-model prediction
            if (t_reset) begin
                expected_pc = 32'h0000_0000;
            end else if (!t_enable) begin
                expected_pc = expected_pc;
            end else if (t_jump) begin
                expected_pc = t_jump_target;
            end else if (t_branch) begin
                expected_pc = t_branch_target;
            end else begin
                expected_pc = expected_pc + 32'd4;
            end

            @(posedge clk);
            #1;

            total_tests = total_tests + 1;
            if (pc !== expected_pc) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | rst=%b en=%b br=%b jmp=%b bt=0x%08h jt=0x%08h | pc=0x%08h (exp 0x%08h)",
                         total_tests, test_name, t_reset, t_enable, t_branch, t_jump,
                         t_branch_target, t_jump_target, pc, expected_pc);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | rst=%b en=%b br=%b jmp=%b bt=0x%08h jt=0x%08h | pc=0x%08h (exp 0x%08h)",
                         total_tests, test_name, t_reset, t_enable, t_branch, t_jump,
                         t_branch_target, t_jump_target, pc, expected_pc);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Test Stimulus Execution
    // ------------------------------------------------------------------------
    initial begin
        reset         = 1'b0;
        enable        = 1'b0;
        branch        = 1'b0;
        jump          = 1'b0;
        branch_target = 32'h0000_0000;
        jump_target   = 32'h0000_0000;
        expected_pc   = 32'h0000_0000;
        total_tests   = 0;
        pass_count    = 0;
        fail_count    = 0;
        seed          = 32'h2026_1223;

        $display("================================================================================");
        $display("  RV32I 32-bit Program Counter Self-Checking Verification Suite");
        $display("================================================================================");

        // 1-2. Initial synchronous reset clears PC to zero
        step_and_check(1'b1, 1'b1, 1'b0, 1'b0, 32'h0000_0100, 32'h0000_0200, "Init reset PC -> 0");
        step_and_check(1'b1, 1'b0, 1'b1, 1'b1, 32'hDEAD_BEE0, 32'hCAFE_BAB0, "Reset overrides en=0,br,jmp");

        // 3-4. Sequential increment from zero & multiple consecutive PC+4
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq PC+4 -> 0x04");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq PC+4 -> 0x08");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq PC+4 -> 0x0C");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq PC+4 -> 0x10");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq PC+4 -> 0x14");

        // 5, 8, 15, 16. Branch target selection (jump low), low & high addresses
        step_and_check(1'b0, 1'b1, 1'b1, 1'b0, 32'h0000_0040, 32'h0000_0999, "Branch low target");
        step_and_check(1'b0, 1'b1, 1'b1, 1'b0, 32'hF000_1234, 32'h0000_0888, "Branch high target");

        // 6, 17, 18. Jump target selection, low & high addresses
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0000_0777, 32'h0000_0080, "Jump low target");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0000_0666, 32'h8000_4000, "Jump high target");

        // 7. Jump priority when both branch and jump are asserted
        step_and_check(1'b0, 1'b1, 1'b1, 1'b1, 32'h1111_1110, 32'h2222_2220, "Jump priority over branch");

        // 9-11, 26-27. Stall/hold behavior (enable=0)
        step_and_check(1'b0, 1'b0, 1'b0, 1'b0, 32'h0, 32'h0,                "Hold PC (en=0)");
        step_and_check(1'b0, 1'b0, 1'b1, 1'b0, 32'hAAAA_AAA0, 32'h0,        "Hold during branch req");
        step_and_check(1'b0, 1'b0, 1'b0, 1'b1, 32'h0, 32'hBBBB_BBB0,        "Hold during jump req");
        step_and_check(1'b0, 1'b0, 1'b1, 1'b1, 32'hCCCC_CCC0, 32'hDDDD_DDD0,"Hold during br+jmp req");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0,                "Re-enable PC+4 after stall");

        // 19. Back-to-back branch operations
        step_and_check(1'b0, 1'b1, 1'b1, 1'b0, 32'h0000_0100, 32'h0, "Back-to-back branch #1");
        step_and_check(1'b0, 1'b1, 1'b1, 1'b0, 32'h0000_0140, 32'h0, "Back-to-back branch #2");
        step_and_check(1'b0, 1'b1, 1'b1, 1'b0, 32'h0000_0180, 32'h0, "Back-to-back branch #3");

        // 21. Branch followed by sequential execution
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq after branch #1");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq after branch #2");

        // 20. Back-to-back jump operations
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0, 32'h0000_1000, "Back-to-back jump #1");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0, 32'h0000_2000, "Back-to-back jump #2");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0, 32'h0000_3000, "Back-to-back jump #3");

        // 22. Jump followed by sequential execution
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq after jump #1");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Seq after jump #2");

        // 23. Alternating branch and jump operations
        step_and_check(1'b0, 1'b1, 1'b1, 1'b0, 32'h0000_4000, 32'h0,         "Alt: branch");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0,         32'h0000_5000, "Alt: jump");
        step_and_check(1'b0, 1'b1, 1'b1, 1'b0, 32'h0000_6000, 32'h0,         "Alt: branch");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0,         32'h0000_7000, "Alt: jump");

        // Unmodified target pass-through check (even non-4-byte-aligned address)
        step_and_check(1'b0, 1'b1, 1'b1, 1'b0, 32'h0000_0022, 32'h0, "Unmasked branch_target");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0, 32'h0000_0055, "Unmasked jump_target");

        // 24-25. 32-bit boundary and wraparound (0xFFFFFFFC + 4 -> 0x00000000)
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0, 32'hFFFF_FFF4, "Jump near 32-bit boundary");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0,         "Boundary PC+4 -> 0xFFFFFFF8");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0,         "Boundary PC+4 -> 0xFFFFFFFC");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0,         "Wrap PC+4 -> 0x00000000");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0,         "Post-wrap PC+4 -> 0x00000004");

        // 12-13. Verify reset is strictly synchronous (does not clear before posedge clk)
        step_and_check(1'b0, 1'b1, 1'b0, 1'b1, 32'h0, 32'hABCD_EF00, "Load nonzero before sync rst");
        @(negedge clk);
        prev_pc = pc;
        reset   = 1'b1;
        enable  = 1'b1;
        branch  = 1'b1;
        jump    = 1'b1;
        #1;
        total_tests = total_tests + 1;
        if (pc !== prev_pc) begin
            fail_count = fail_count + 1;
            $display("[FAIL] %03d | Pre-posedge sync reset holds | pc=0x%08h (exp 0x%08h)",
                     total_tests, pc, prev_pc);
        end else begin
            pass_count = pass_count + 1;
            $display("[PASS] %03d | Pre-posedge sync reset holds | pc=0x%08h (exp 0x%08h)",
                     total_tests, pc, prev_pc);
        end

        // Complete the rising edge for reset priority over all controls
        expected_pc = 32'h0000_0000;
        @(posedge clk);
        #1;
        total_tests = total_tests + 1;
        if (pc !== expected_pc) begin
            fail_count = fail_count + 1;
            $display("[FAIL] %03d | Reset clears nonzero + all ctrl | pc=0x%08h (exp 0x%08h)",
                     total_tests, pc, expected_pc);
        end else begin
            pass_count = pass_count + 1;
            $display("[PASS] %03d | Reset clears nonzero + all ctrl | pc=0x%08h (exp 0x%08h)",
                     total_tests, pc, expected_pc);
        end

        // 14. Sequential execution after reset
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Post-reset seq PC+4 -> 0x04");
        step_and_check(1'b0, 1'b1, 1'b0, 1'b0, 32'h0, 32'h0, "Post-reset seq PC+4 -> 0x08");

        // 28. Deterministic randomized control sequences (35 cycles)
        for (i = 0; i < 35; i = i + 1) begin
            rng_val = $random(seed);
            // Weight reset low (~1/8) and enable mostly high (~3/4) for rich paths
            r_rst   = (rng_val[2:0] == 3'b000);
            r_en    = (rng_val[4:3] != 2'b00);
            r_br    = rng_val[5];
            r_jmp   = rng_val[6];
            r_bt    = $random(seed);
            r_jt    = $random(seed);
            step_and_check(r_rst, r_en, r_br, r_jmp, r_bt, r_jt, "RAND control sequence");
        end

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
