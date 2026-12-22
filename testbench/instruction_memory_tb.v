// ============================================================================
// Testbench:   instruction_memory_tb
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Self-checking testbench for the parameterized 32-bit RV32I
//              Instruction Memory (rtl/memory/instruction_memory.v).
//              Independently checks program initialization, NOP defaults,
//              boundary addresses, misalignment handling, anti-aliasing for
//              high PCs, valid/invalid recovery, repeated reads, and
//              deterministic randomized address sweeps.
//
// Waveform:    simulation/instruction_memory_waveform.vcd
// ============================================================================

`timescale 1ns/1ps

module instruction_memory_tb;

    // ------------------------------------------------------------------------
    // Configuration (matches default DUT parameters)
    // ------------------------------------------------------------------------
    localparam integer TB_DEPTH      = 256;
    localparam integer TB_ADDR_WIDTH = 8;
    localparam integer PROG_WORDS    = 18;
    localparam [31:0]  NOP_INSTR     = 32'h0000_0013;

    // ------------------------------------------------------------------------
    // DUT Interface Signals
    // ------------------------------------------------------------------------
    reg  [31:0] pc;
    wire [31:0] instruction;
    wire        address_valid;

    // ------------------------------------------------------------------------
    // Independent Reference Model & Waveform Visibility Signals
    // ------------------------------------------------------------------------
    reg  [31:0] ref_mem [0:TB_DEPTH-1];
    reg  [31:0] exp_instruction;
    reg         exp_valid;
    wire [TB_ADDR_WIDTH-1:0] tb_word_index;

    assign tb_word_index = pc[TB_ADDR_WIDTH+1:2];

    // ------------------------------------------------------------------------
    // Verification Scoreboard Counters & Randomization Variables
    // ------------------------------------------------------------------------
    integer     total_tests;
    integer     directed_tests;
    integer     random_tests;
    integer     pass_count;
    integer     fail_count;
    integer     seed;
    integer     k;
    reg  [7:0]  rand_idx;
    reg  [31:0] rand_pc;
    reg  [31:0] saved_inst;

    // ------------------------------------------------------------------------
    // Instantiate Device Under Test (DUT) — default 256-word memory
    // ------------------------------------------------------------------------
    instruction_memory #(
        .DEPTH      (TB_DEPTH),
        .ADDR_WIDTH (TB_ADDR_WIDTH),
        .INIT_FILE  ("simulation/instruction_memory.hex")
    ) dut (
        .pc            (pc),
        .instruction   (instruction),
        .address_valid (address_valid)
    );

    // ------------------------------------------------------------------------
    // VCD Waveform Dump
    // ------------------------------------------------------------------------
    initial begin
        $dumpfile("simulation/instruction_memory_waveform.vcd");
        $dumpvars(0, instruction_memory_tb);
    end

    // ------------------------------------------------------------------------
    // Independent Expected Memory Contents (matches simulation/instruction_memory.hex)
    // ------------------------------------------------------------------------
    task init_reference_model;
        integer idx;
        begin
            for (idx = 0; idx < TB_DEPTH; idx = idx + 1) begin
                ref_mem[idx] = NOP_INSTR;
            end
            ref_mem[0]  = 32'h00A0_0093; // addi  x1,  x0, 10
            ref_mem[1]  = 32'h0050_0113; // addi  x2,  x0, 5
            ref_mem[2]  = 32'h0020_81B3; // add   x3,  x1, x2
            ref_mem[3]  = 32'h4020_8233; // sub   x4,  x1, x2
            ref_mem[4]  = 32'h0020_F2B3; // and   x5,  x1, x2
            ref_mem[5]  = 32'h0020_E333; // or    x6,  x1, x2
            ref_mem[6]  = 32'h0020_C3B3; // xor   x7,  x1, x2
            ref_mem[7]  = 32'h0030_2023; // sw    x3,  0(x0)
            ref_mem[8]  = 32'h0000_2403; // lw    x8,  0(x0)
            ref_mem[9]  = 32'h0081_8463; // beq   x3,  x8, +8
            ref_mem[10] = 32'h0020_9463; // bne   x1,  x2, +8
            ref_mem[11] = 32'h1234_54B7; // lui   x9,  0x12345
            ref_mem[12] = 32'h0001_0517; // auipc x10, 0x00010
            ref_mem[13] = 32'h0080_00EF; // jal   x1,  +8
            ref_mem[14] = 32'h0000_0013; // nop
            ref_mem[15] = 32'h0000_8067; // jalr  x0,  0(x1)
            ref_mem[16] = 32'h0000_0013; // nop
            ref_mem[17] = 32'h02A0_0593; // addi  x11, x0, 42
        end
    endtask

    // ------------------------------------------------------------------------
    // Self-Checking Verification Task (uses !== to catch X/Z states)
    // ------------------------------------------------------------------------
    task check_fetch;
        input [31:0]  addr;
        input         is_random;
        input [319:0] test_name;
        begin
            // Compute independent reference expectation
            if ((addr[1:0] == 2'b00) && ({2'b00, addr[31:2]} < TB_DEPTH)) begin
                exp_valid       = 1'b1;
                exp_instruction = ref_mem[addr[TB_ADDR_WIDTH+1:2]];
            end else begin
                exp_valid       = 1'b0;
                exp_instruction = NOP_INSTR;
            end

            pc = addr;
            #10; // Allow combinational read to settle & produce clean waveform steps

            total_tests = total_tests + 1;
            if (is_random) random_tests = random_tests + 1;
            else           directed_tests = directed_tests + 1;

            if ((instruction !== exp_instruction) || (address_valid !== exp_valid)) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | PC=0x%08h idx=%0d | inst=0x%08h (exp 0x%08h) valid=%b (exp %b)",
                         total_tests, test_name, addr, tb_word_index,
                         instruction, exp_instruction, address_valid, exp_valid);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | PC=0x%08h idx=%0d | inst=0x%08h (exp 0x%08h) valid=%b (exp %b)",
                         total_tests, test_name, addr, tb_word_index,
                         instruction, exp_instruction, address_valid, exp_valid);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Test Stimulus Execution
    // ------------------------------------------------------------------------
    initial begin
        pc             = 32'h0000_0000;
        exp_instruction= NOP_INSTR;
        exp_valid      = 1'b0;
        total_tests    = 0;
        directed_tests = 0;
        random_tests   = 0;
        pass_count     = 0;
        fail_count     = 0;
        seed           = 32'h2026_1225;

        init_reference_model;
        #1; // Allow DUT initial $readmemh block to complete before first check

        $display("================================================================================");
        $display("  RV32I Instruction Memory Self-Checking Verification Suite");
        $display("================================================================================");

        // --------------------------------------------------------------------
        // A. Program Initialization Checks (all 18 loaded words)
        // --------------------------------------------------------------------
        for (k = 0; k < PROG_WORDS; k = k + 1) begin
            check_fetch(k * 4, 0, "Program word fetch");
        end

        // --------------------------------------------------------------------
        // B. Unspecified Memory Entries Default to NOP
        // --------------------------------------------------------------------
        check_fetch(32'h0000_0048, 0, "Uninit word 18 (NOP)");
        check_fetch(32'h0000_004C, 0, "Uninit word 19 (NOP)");
        check_fetch(32'h0000_0100, 0, "Uninit word 64 (NOP)");
        check_fetch(32'h0000_0200, 0, "Uninit word 128 (NOP)");
        check_fetch(32'h0000_03F8, 0, "Uninit word 254 (NOP)");
        check_fetch(32'h0000_03FC, 0, "Last valid addr 0x3FC");

        // --------------------------------------------------------------------
        // C. Out-of-Range & Anti-Aliasing Checks
        // --------------------------------------------------------------------
        check_fetch(32'h0000_0400, 0, "First invalid addr 0x400");
        check_fetch(32'h0000_0404, 0, "Invalid alias of word 1");
        check_fetch(32'h0000_0800, 0, "Invalid alias of word 0 (0x800)");
        check_fetch(32'h0000_1004, 0, "Invalid alias of word 1 (0x1004)");
        check_fetch(32'h0001_0000, 0, "High PC out of range");
        check_fetch(32'h8000_0000, 0, "Upper half PC out of range");
        check_fetch(32'hDEAD_BEE0, 0, "Arbitrary high aligned PC");
        check_fetch(32'hFFFF_0000, 0, "High PC alias probe 0xFFFF0000");
        check_fetch(32'hFFFF_FFFC, 0, "Near-max aligned PC");
        check_fetch(32'hFFFF_FFFF, 0, "Max 32-bit PC (misaligned+OOR)");

        // --------------------------------------------------------------------
        // D. Misaligned Address Checks (01, 10, 11)
        // --------------------------------------------------------------------
        check_fetch(32'h0000_0001, 0, "Misaligned PC=0x01");
        check_fetch(32'h0000_0002, 0, "Misaligned PC=0x02");
        check_fetch(32'h0000_0003, 0, "Misaligned PC=0x03");
        check_fetch(32'h0000_0005, 0, "Misaligned PC=0x05");
        check_fetch(32'h0000_0006, 0, "Misaligned PC=0x06");
        check_fetch(32'h0000_0007, 0, "Misaligned PC=0x07");
        check_fetch(32'h0000_03FD, 0, "Misaligned near end 0x3FD");
        check_fetch(32'h0000_03FE, 0, "Misaligned near end 0x3FE");
        check_fetch(32'h0000_03FF, 0, "Misaligned near end 0x3FF");

        // --------------------------------------------------------------------
        // E. Recovery, Repeatability & Read-Only Stability Checks
        // --------------------------------------------------------------------
        check_fetch(32'h0000_0008, 0, "Recover invalid -> valid 0x08");
        saved_inst = instruction;
        check_fetch(32'h0000_0400, 0, "Valid -> invalid 0x400");
        check_fetch(32'h0000_0008, 0, "Repeat read 0x08 unchanged");
        total_tests = total_tests + 1;
        directed_tests = directed_tests + 1;
        if ((instruction !== saved_inst) || (address_valid !== 1'b1)) begin
            fail_count = fail_count + 1;
            $display("[FAIL] %03d | Read-only repeatability check | saved=0x%08h now=0x%08h",
                     total_tests, saved_inst, instruction);
        end else begin
            pass_count = pass_count + 1;
            $display("[PASS] %03d | Read-only repeatability check | saved=0x%08h now=0x%08h",
                     total_tests, saved_inst, instruction);
        end
        check_fetch(32'h0000_0000, 0, "Return to PC=0x00");
        check_fetch(32'h0000_0044, 0, "Last init word 17 (0x44)");
        check_fetch(32'h0000_002C, 0, "Async jump to LUI (0x2C)");

        // --------------------------------------------------------------------
        // F. Deterministic Randomized Checks (30 valid-range + 30 arbitrary = 60)
        // --------------------------------------------------------------------
        for (k = 0; k < 30; k = k + 1) begin
            rand_idx = $random(seed);
            rand_pc  = {22'd0, rand_idx, 2'b00};
            check_fetch(rand_pc, 1, "RAND valid aligned fetch");
        end

        for (k = 0; k < 30; k = k + 1) begin
            rand_pc = $random(seed);
            check_fetch(rand_pc, 1, "RAND arbitrary 32-bit PC");
        end

        // --------------------------------------------------------------------
        // Verification Summary
        // --------------------------------------------------------------------
        $display("================================================================================");
        $display("  VERIFICATION SUMMARY");
        $display("  Directed Tests : %0d", directed_tests);
        $display("  Random Tests   : %0d", random_tests);
        $display("  Total Checks   : %0d", total_tests);
        $display("  Passed         : %0d", pass_count);
        $display("  Failed         : %0d", fail_count);
        if (fail_count == 0) begin
            $display("  Status         : ALL TESTS PASSED");
        end else begin
            $display("  Status         : VERIFICATION FAILED");
        end
        $display("================================================================================");

        $finish;
    end

endmodule
