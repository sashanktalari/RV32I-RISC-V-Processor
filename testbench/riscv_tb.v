// ============================================================================
// Testbench:   riscv_tb
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Comprehensive self-checking integration testbench for the
//              single-cycle RV32I processor (rtl/core/riscv_top.v).
//              Executes simulation/processor_program.hex covering all 29
//              required RV32I instructions, verifies cycle-level fetch,
//              stall/hold, branch/jump control flow, memory transactions,
//              x0 hardwired zero, all 32 final register values, final data
//              memory state, and runs a separate illegal-instruction safety
//              test instance (dut_ill) without modifying processor_program.hex.
//
// Note on hierarchical references:
//   - dut.u_regfile.registers[i] inspects final architectural register state
//   - dut.u_dmem.mem[i]          inspects final architectural memory state
//   - dut_ill.u_imem.mem[i]      loads synthetic illegal-instruction test words
//   - dut_ill.u_regfile.registers[i] and dut_ill.u_dmem.mem[i] verify safety
//
// Waveform:    simulation/riscv_waveform.vcd
// ============================================================================

`timescale 1ns/1ps

module riscv_tb;

    // ------------------------------------------------------------------------
    // Clock and Control Signals (Main Integration DUT)
    // ------------------------------------------------------------------------
    reg         clk;
    reg         reset;
    reg         enable;
    wire [31:0] debug_pc;
    wire [31:0] debug_instruction;
    wire        debug_regwrite;
    wire        debug_memwrite;
    wire        debug_memread;
    wire        debug_branch_taken;
    wire        debug_illegal_instr;
    wire [31:0] debug_alu_result;
    wire [31:0] debug_writeback_data;

    // ------------------------------------------------------------------------
    // Signals for Separate Illegal-Instruction Safety DUT
    // ------------------------------------------------------------------------
    reg         ill_reset;
    reg         ill_enable;
    wire [31:0] ill_pc;
    wire [31:0] ill_inst;
    wire        ill_rw;
    wire        ill_mw;
    wire        ill_mr;
    wire        ill_bt;
    wire        ill_flag;
    wire [31:0] ill_alu;
    wire [31:0] ill_wb;

    // ------------------------------------------------------------------------
    // Scoreboard Counters & Expected Register Table
    // ------------------------------------------------------------------------
    integer     total_tests;
    integer     pass_count;
    integer     fail_count;
    integer     cycle;
    integer     r_idx;
    reg  [31:0] exp_regs [0:31];
    reg  [31:0] saved_pc;
    reg  [31:0] saved_x4;

    // ------------------------------------------------------------------------
    // Main Processor Under Test (loads simulation/processor_program.hex)
    // ------------------------------------------------------------------------
    riscv_top #(
        .IMEM_DEPTH      (256),
        .IMEM_ADDR_WIDTH (8),
        .IMEM_INIT_FILE  ("simulation/processor_program.hex"),
        .DMEM_DEPTH      (256),
        .DMEM_ADDR_WIDTH (8)
    ) dut (
        .clk                  (clk),
        .reset                (reset),
        .enable               (enable),
        .debug_pc             (debug_pc),
        .debug_instruction    (debug_instruction),
        .debug_regwrite       (debug_regwrite),
        .debug_memwrite       (debug_memwrite),
        .debug_memread        (debug_memread),
        .debug_branch_taken   (debug_branch_taken),
        .debug_illegal_instr  (debug_illegal_instr),
        .debug_alu_result     (debug_alu_result),
        .debug_writeback_data (debug_writeback_data)
    );

    // ------------------------------------------------------------------------
    // Secondary Processor Instance for Illegal-Instruction Safety Testing
    // (Leaves simulation/processor_program.hex 100% pure valid RV32I)
    // ------------------------------------------------------------------------
    riscv_top #(
        .IMEM_DEPTH      (256),
        .IMEM_ADDR_WIDTH (8),
        .IMEM_INIT_FILE  (""),
        .DMEM_DEPTH      (256),
        .DMEM_ADDR_WIDTH (8)
    ) dut_ill (
        .clk                  (clk),
        .reset                (ill_reset),
        .enable               (ill_enable),
        .debug_pc             (ill_pc),
        .debug_instruction    (ill_inst),
        .debug_regwrite       (ill_rw),
        .debug_memwrite       (ill_mw),
        .debug_memread        (ill_mr),
        .debug_branch_taken   (ill_bt),
        .debug_illegal_instr  (ill_flag),
        .debug_alu_result     (ill_alu),
        .debug_writeback_data (ill_wb)
    );

    // ------------------------------------------------------------------------
    // Waveform Aliases (expose internal datapath signals cleanly in GTKWave)
    // ------------------------------------------------------------------------
    wire [6:0]  wf_opcode   = dut.opcode;
    wire [4:0]  wf_rs1      = dut.rs1;
    wire [4:0]  wf_rs2      = dut.rs2;
    wire [4:0]  wf_rd       = dut.rd;
    wire [31:0] wf_imm      = dut.imm_ext;
    wire [31:0] wf_alu_a    = dut.alu_src_a;
    wire [31:0] wf_alu_b    = dut.alu_src_b;
    wire [31:0] wf_alu_res  = dut.alu_result;
    wire        wf_branch   = dut.ctrl_branch;
    wire        wf_jump     = dut.jump_active;
    wire [31:0] wf_mem_addr = dut.alu_result;
    wire [31:0] wf_mem_wd   = dut.rs2_data;
    wire [31:0] wf_mem_rd   = dut.dmem_read_data;

    // ------------------------------------------------------------------------
    // Clock Generator: 10 ns period (100 MHz)
    // ------------------------------------------------------------------------
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // ------------------------------------------------------------------------
    // VCD Waveform Dump
    // ------------------------------------------------------------------------
    initial begin
        $dumpfile("simulation/riscv_waveform.vcd");
        $dumpvars(0, riscv_tb);
    end

    // ------------------------------------------------------------------------
    // Strict Checking Tasks (uses !== to catch X/Z states)
    // ------------------------------------------------------------------------
    task check_eq32;
        input [31:0]  actual;
        input [31:0]  expected;
        input [319:0] test_name;
        begin
            total_tests = total_tests + 1;
            if (actual !== expected) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | act=0x%08h exp=0x%08h",
                         total_tests, test_name, actual, expected);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | val=0x%08h",
                         total_tests, test_name, actual);
            end
        end
    endtask

    task check_eq1;
        input         actual;
        input         expected;
        input [319:0] test_name;
        begin
            total_tests = total_tests + 1;
            if (actual !== expected) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | act=%b exp=%b",
                         total_tests, test_name, actual, expected);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | val=%b",
                         total_tests, test_name, actual);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Independent Architectural Expected Register Values for processor_program.hex
    // ------------------------------------------------------------------------
    task init_expected_regs;
        integer idx;
        begin
            for (idx = 0; idx < 32; idx = idx + 1) begin
                exp_regs[idx] = 32'h0000_0000;
            end
            exp_regs[0]  = 32'h0000_0000; // hardwired zero (addi x0, x0, 123 ignored)
            exp_regs[1]  = 32'h0000_000A; // addi x1, x0, 10
            exp_regs[2]  = 32'h0000_0005; // addi x2, x0, 5
            exp_regs[3]  = 32'hFFFF_FFFF; // addi x3, x0, -1
            exp_regs[4]  = 32'h0000_000F; // add  x4, x1, x2
            exp_regs[5]  = 32'h0000_0005; // sub  x5, x1, x2
            exp_regs[6]  = 32'h0000_0000; // and  x6, x1, x2
            exp_regs[7]  = 32'h0000_000F; // or   x7, x1, x2
            exp_regs[8]  = 32'h0000_000F; // xor  x8, x1, x2
            exp_regs[9]  = 32'h0000_0140; // sll  x9, x1, x2 (10 << 5 = 320)
            exp_regs[10] = 32'h003F_FFFF; // srl  x10, x3, x1 (0xFFFFFFFF >> 10)
            exp_regs[11] = 32'hFFFF_FFFF; // sra  x11, x3, x1 (-1 >>> 10)
            exp_regs[12] = 32'hFFFF_FFF0; // addi x12, x0, -16
            exp_regs[13] = 32'hFFFF_FFFC; // sra  x13, x12, x14 (-16 >>> 2 = -4)
            exp_regs[14] = 32'h0000_0002; // addi x14, x0, 2
            exp_regs[15] = 32'h0000_0001; // slt  x15, x3, x1 (-1 < 10)
            exp_regs[16] = 32'h0000_0000; // sltu x16, x3, x1 (0xFFFFFFFF < 10)
            exp_regs[17] = 32'h0000_0001; // sltu x17, x1, x3 (10 < 0xFFFFFFFF)
            exp_regs[18] = 32'h1234_5000; // lui  x18, 0x12345
            exp_regs[19] = 32'h0001_004C; // auipc x19, 0x00010 @ PC=0x4C
            exp_regs[20] = 32'h1234_5000; // lw   x20, 0(x0)
            exp_regs[21] = 32'hFFFF_FF80; // addi x21, x0, -128
            exp_regs[22] = 32'hFFFF_FF80; // lb   x22, 4(x0) (sign-extended)
            exp_regs[23] = 32'h0000_0080; // lbu  x23, 4(x0) (zero-extended)
            exp_regs[24] = 32'hFFFF_FF9C; // addi x24, x0, -100
            exp_regs[25] = 32'hFFFF_FF9C; // lh   x25, 8(x0) (sign-extended)
            exp_regs[26] = 32'h0000_FF9C; // lhu  x26, 8(x0) (zero-extended)
            exp_regs[27] = 32'h0000_00DC; // jal  x27, +8 @ PC=0xD8 (link=0xDC)
            exp_regs[28] = 32'h0000_00ED; // addi x28, x0, 0xED (odd target!)
            exp_regs[29] = 32'h0000_0006; // all 6 not-taken branches fell through
            exp_regs[30] = 32'h0000_0000; // ZERO poison instructions executed
            exp_regs[31] = 32'h0000_00E8; // jalr x31, 0(x28) @ PC=0xE4 (link=0xE8)
        end
    endtask

    // ------------------------------------------------------------------------
    // Main Verification Flow
    // ------------------------------------------------------------------------
    initial begin
        total_tests = 0;
        pass_count  = 0;
        fail_count  = 0;
        reset       = 1'b1;
        enable      = 1'b1;
        ill_reset   = 1'b1;
        ill_enable  = 1'b0;

        init_expected_regs;

        // Preload synthetic illegal-instruction safety program into dut_ill
        #1;
        dut_ill.u_imem.mem[0] = 32'h02A0_0093; // addi x1, x0, 42
        dut_ill.u_imem.mem[1] = 32'h0010_2023; // sw   x1, 0(x0)
        dut_ill.u_imem.mem[2] = 32'h0000_0073; // ECALL (unsupported)
        dut_ill.u_imem.mem[3] = 32'hFFFF_FFFF; // all 1s (invalid opcode)
        dut_ill.u_imem.mem[4] = 32'h0220_81B3; // invalid R-type funct7=0000001
        dut_ill.u_imem.mem[5] = 32'h0000_1067; // invalid JALR funct3=001
        dut_ill.u_imem.mem[6] = 32'h0000_006F; // jal x0, 0 (halt)

        $display("================================================================================");
        $display("  RV32I Single-Cycle Processor Full Integration Verification Suite");
        $display("================================================================================");

        // --------------------------------------------------------------------
        // Phase A: Reset & First Fetch Checks
        // --------------------------------------------------------------------
        @(posedge clk);
        #1;
        @(negedge clk);
        reset = 1'b0;
        #1;
        check_eq32(debug_pc,          32'h0000_0000, "Reset PC == 0x00");
        check_eq32(debug_instruction, 32'h00A0_0093, "First fetch == addi x1,x0,10");
        check_eq1 (debug_illegal_instr, 1'b0,        "First fetch legal");
        check_eq1 (debug_regwrite,      1'b1,        "First fetch RegWrite=1");

        // --------------------------------------------------------------------
        // Phase B: Sequential PC+4 & Mid-Program Enable/Stall Check
        // --------------------------------------------------------------------
        // Execute cycles 0..4 (PC = 0x00, 0x04, 0x08, 0x0C, 0x10 -> stops at 0x14)
        for (cycle = 0; cycle < 5; cycle = cycle + 1) begin
            check_eq32(debug_pc, cycle * 4, "Sequential PC+4 check");
            check_eq1 (debug_illegal_instr, 1'b0, "Seq instr legal");
            @(posedge clk);
            #1;
            @(negedge clk);
            #1;
        end

        // Check PC=0x14, then stall for 2 cycles with enable=0
        saved_pc = debug_pc;
        saved_x4 = dut.u_regfile.registers[4];
        check_eq32(saved_pc, 32'h0000_0014, "Pre-stall PC == 0x14");
        check_eq32(saved_x4, 32'h0000_000F, "Pre-stall x4 (ADD) == 15");

        enable = 1'b0;
        #1;
        check_eq1(debug_regwrite, 1'b0, "Stall gates RegWrite=0");
        check_eq1(debug_memwrite, 1'b0, "Stall gates MemWrite=0");
        @(posedge clk);
        #1;
        check_eq32(debug_pc, saved_pc, "Stall cycle 1 holds PC");
        check_eq32(dut.u_regfile.registers[5], 32'h0000_0000, "Stall cycle 1 blocks SUB write");
        @(posedge clk);
        #1;
        check_eq32(debug_pc, saved_pc, "Stall cycle 2 holds PC");
        check_eq32(dut.u_regfile.registers[5], 32'h0000_0000, "Stall cycle 2 blocks SUB write");

        // Re-enable execution and run through the program deterministically
        @(negedge clk);
        enable = 1'b1;
        #1;

        // Run remaining instructions until halt loop at 0xEC (max 60 cycles)
        for (cycle = 0; cycle < 60; cycle = cycle + 1) begin
            check_eq1(debug_illegal_instr, 1'b0, "Program instr legal");

            // Check specific control-flow events directly as they execute
            if (debug_pc == 32'h0000_0050) begin
                check_eq1 (debug_memwrite, 1'b1, "SW asserts MemWrite");
                check_eq1 (debug_regwrite, 1'b0, "SW deasserts RegWrite");
                check_eq32(debug_alu_result, 32'h0000_0000, "SW eff addr == 0x00");
            end else if (debug_pc == 32'h0000_0054) begin
                check_eq1 (debug_memread,  1'b1, "LW asserts MemRead");
                check_eq32(debug_writeback_data, 32'h1234_5000, "LW wb == 0x12345000");
            end else if (debug_pc == 32'h0000_005C) begin
                check_eq1 (debug_memwrite, 1'b1, "SB asserts MemWrite");
                check_eq32(debug_alu_result, 32'h0000_0004, "SB eff addr == 0x04");
            end else if (debug_pc == 32'h0000_0060) begin
                check_eq32(debug_writeback_data, 32'hFFFF_FF80, "LB sign-ext wb");
            end else if (debug_pc == 32'h0000_0064) begin
                check_eq32(debug_writeback_data, 32'h0000_0080, "LBU zero-ext wb");
            end else if (debug_pc == 32'h0000_006C) begin
                check_eq1 (debug_memwrite, 1'b1, "SH asserts MemWrite");
                check_eq32(debug_alu_result, 32'h0000_0008, "SH eff addr == 0x08");
            end else if (debug_pc == 32'h0000_0070) begin
                check_eq32(debug_writeback_data, 32'hFFFF_FF9C, "LH sign-ext wb");
            end else if (debug_pc == 32'h0000_0074) begin
                check_eq32(debug_writeback_data, 32'h0000_FF9C, "LHU zero-ext wb");
            end else if (debug_pc == 32'h0000_0078) begin
                check_eq1(debug_branch_taken, 1'b1, "BEQ taken");
            end else if (debug_pc == 32'h0000_0080) begin
                check_eq1(debug_branch_taken, 1'b0, "BEQ not taken");
            end else if (debug_pc == 32'h0000_0088) begin
                check_eq1(debug_branch_taken, 1'b1, "BNE taken");
            end else if (debug_pc == 32'h0000_0090) begin
                check_eq1(debug_branch_taken, 1'b0, "BNE not taken");
            end else if (debug_pc == 32'h0000_0098) begin
                check_eq1(debug_branch_taken, 1'b1, "BLT taken");
            end else if (debug_pc == 32'h0000_00A0) begin
                check_eq1(debug_branch_taken, 1'b0, "BLT not taken");
            end else if (debug_pc == 32'h0000_00A8) begin
                check_eq1(debug_branch_taken, 1'b1, "BGE taken");
            end else if (debug_pc == 32'h0000_00B0) begin
                check_eq1(debug_branch_taken, 1'b0, "BGE not taken");
            end else if (debug_pc == 32'h0000_00B8) begin
                check_eq1(debug_branch_taken, 1'b1, "BLTU taken");
            end else if (debug_pc == 32'h0000_00C0) begin
                check_eq1(debug_branch_taken, 1'b0, "BLTU not taken");
            end else if (debug_pc == 32'h0000_00C8) begin
                check_eq1(debug_branch_taken, 1'b1, "BGEU taken");
            end else if (debug_pc == 32'h0000_00D0) begin
                check_eq1(debug_branch_taken, 1'b0, "BGEU not taken");
            end else if (debug_pc == 32'h0000_00D8) begin
                check_eq32(debug_writeback_data, 32'h0000_00DC, "JAL link == 0xDC");
            end else if (debug_pc == 32'h0000_00E4) begin
                check_eq32(debug_writeback_data, 32'h0000_00E8, "JALR link == 0xE8");
                check_eq32(debug_alu_result,     32'h0000_00ED, "JALR odd ALU addr == 0xED");
            end

            // Stop when settled in the final halt loop at 0xEC
            if (debug_pc == 32'h0000_00EC) begin
                cycle = 60; // exit loop cleanly
            end else begin
                @(posedge clk);
                #1;
                @(negedge clk);
                #1;
            end
        end

        // Confirm processor reached exact JALR-aligned target 0xEC (bit 0 cleared)
        check_eq32(debug_pc, 32'h0000_00EC, "Final PC == 0xEC (JALR aligned)");

        // Run 2 more cycles to confirm self-loop stability
        @(posedge clk); #1;
        check_eq32(debug_pc, 32'h0000_00EC, "Halt loop stable cycle 1");
        @(posedge clk); #1;
        check_eq32(debug_pc, 32'h0000_00EC, "Halt loop stable cycle 2");

        // --------------------------------------------------------------------
        // Phase C: Final Architectural Register State Check (ALL 32 registers)
        // --------------------------------------------------------------------
        for (r_idx = 0; r_idx < 32; r_idx = r_idx + 1) begin
            if (r_idx == 0) begin
                check_eq32(dut.u_regfile.registers[0], 32'h0000_0000, "Final reg x0 == 0");
            end else begin
                check_eq32(dut.u_regfile.registers[r_idx], exp_regs[r_idx], "Final reg check");
            end
        end

        // --------------------------------------------------------------------
        // Phase D: Final Architectural Data Memory State Check
        // --------------------------------------------------------------------
        check_eq32(dut.u_dmem.mem[0], 32'h1234_5000, "DMEM[0x00] SW == 0x12345000");
        check_eq32(dut.u_dmem.mem[1], 32'h0000_0080, "DMEM[0x04] SB == 0x00000080");
        check_eq32(dut.u_dmem.mem[2], 32'h0000_FF9C, "DMEM[0x08] SH == 0x0000FF9C");
        check_eq32(dut.u_dmem.mem[3], 32'h0000_0000, "DMEM[0x0C] untouched == 0");

        // --------------------------------------------------------------------
        // Phase E: Illegal Instruction Safety Sub-Test (on dut_ill)
        // --------------------------------------------------------------------
        @(negedge clk);
        ill_reset  = 1'b1;
        ill_enable = 1'b1;
        @(posedge clk); #1;
        @(negedge clk);
        ill_reset  = 1'b0;

        // Execute legal ADDI (0x00) and SW (0x04)
        @(posedge clk); #1; // x1 = 42
        @(posedge clk); #1; // dmem[0] = 42
        check_eq32(dut_ill.u_regfile.registers[1], 32'd42, "ILL DUT setup x1=42");
        check_eq32(dut_ill.u_dmem.mem[0],          32'd42, "ILL DUT setup mem[0]=42");

        // Step through 4 illegal instructions (0x08, 0x0C, 0x10, 0x14)
        for (cycle = 0; cycle < 4; cycle = cycle + 1) begin
            @(negedge clk); #1;
            check_eq32(ill_pc, 32'h0000_0008 + cycle * 4, "ILL PC advances sequentially");
            check_eq1 (ill_flag, 1'b1, "ILL IllegalInstr=1");
            check_eq1 (ill_rw,   1'b0, "ILL RegWrite=0");
            check_eq1 (ill_mw,   1'b0, "ILL MemWrite=0");
            check_eq1 (ill_mr,   1'b0, "ILL MemRead=0");
            check_eq1 (ill_bt,   1'b0, "ILL BranchTaken=0");
            @(posedge clk); #1;
        end

        // Confirm no registers or memory corrupted by illegal instructions
        check_eq32(ill_pc, 32'h0000_0018,                  "ILL ended at halt PC=0x18");
        check_eq32(dut_ill.u_regfile.registers[1], 32'd42, "ILL preserved x1=42");
        check_eq32(dut_ill.u_regfile.registers[3], 32'd0,  "ILL did not write x3");
        check_eq32(dut_ill.u_regfile.registers[5], 32'd0,  "ILL did not write x5");
        check_eq32(dut_ill.u_dmem.mem[0],          32'd42, "ILL preserved mem[0]=42");

        // --------------------------------------------------------------------
        // Verification Summary
        // --------------------------------------------------------------------
        $display("================================================================================");
        $display("  RV32I PROCESSOR INTEGRATION VERIFICATION SUMMARY");
        $display("  Total Checks : %0d", total_tests);
        $display("  Passed       : %0d", pass_count);
        $display("  Failed       : %0d", fail_count);
        if (fail_count == 0) begin
            $display("  Status       : ALL INTEGRATION TESTS PASSED");
        end else begin
            $display("  Status       : INTEGRATION VERIFICATION FAILED");
        end
        $display("================================================================================");

        if (fail_count != 0) begin
            $fatal(1, "RV32I PROCESSOR INTEGRATION FAILED (%0d failures)", fail_count);
        end

        $finish;
    end

endmodule
