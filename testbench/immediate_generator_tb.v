// ============================================================================
// Testbench:   immediate_generator_tb
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Self-checking testbench for the RV32I Immediate Generator
//              (rtl/core/immediate_generator.v). Verifies I, S, B, U, and J
//              immediate formats using hand-calculated directed vectors and
//              independent round-trip randomized encode->decode testing,
//              plus alignment checks and invalid ImmSrc default handling.
//
// Waveform:    simulation/immediate_generator_waveform.vcd
// ============================================================================

`timescale 1ns/1ps

module immediate_generator_tb;

    // ------------------------------------------------------------------------
    // Immediate Format Selector Encodings (matches rtl/core/immediate_generator.v)
    // ------------------------------------------------------------------------
    localparam [2:0] IMM_I = 3'b000;
    localparam [2:0] IMM_S = 3'b001;
    localparam [2:0] IMM_B = 3'b010;
    localparam [2:0] IMM_U = 3'b011;
    localparam [2:0] IMM_J = 3'b100;

    // ------------------------------------------------------------------------
    // DUT Interface Signals
    // ------------------------------------------------------------------------
    reg  [31:0] instruction;
    reg  [2:0]  ImmSrc;
    wire [31:0] ImmExt;

    // ------------------------------------------------------------------------
    // Verification Scoreboard Counters and Randomization Variables
    // ------------------------------------------------------------------------
    integer     total_tests;
    integer     pass_count;
    integer     fail_count;
    integer     seed;
    integer     k;

    reg [11:0]  rand_imm12;
    reg [12:0]  rand_imm13;
    reg [19:0]  rand_imm20;
    reg [20:0]  rand_imm21;
    reg [19:0]  rand_low;
    reg [31:0]  rand_inst;
    reg [31:0]  rand_exp;

    // ------------------------------------------------------------------------
    // Instantiate Device Under Test (DUT)
    // ------------------------------------------------------------------------
    immediate_generator dut (
        .instruction (instruction),
        .ImmSrc      (ImmSrc),
        .ImmExt      (ImmExt)
    );

    // ------------------------------------------------------------------------
    // VCD Waveform Dump
    // ------------------------------------------------------------------------
    initial begin
        $dumpfile("simulation/immediate_generator_waveform.vcd");
        $dumpvars(0, immediate_generator_tb);
    end

    // ------------------------------------------------------------------------
    // Independent RV32I Instruction Encoder Functions (Inverse of DUT)
    // Packs known target immediates and non-immediate fields into 32-bit
    // RV32I instruction words so tests do not duplicate DUT decoding logic.
    // ------------------------------------------------------------------------
    function [31:0] enc_i;
        input [11:0] imm12;
        input [4:0]  rs1;
        input [2:0]  funct3;
        input [4:0]  rd;
        input [6:0]  opcode;
        begin
            enc_i = {imm12, rs1, funct3, rd, opcode};
        end
    endfunction

    function [31:0] enc_s;
        input [11:0] imm12;
        input [4:0]  rs2;
        input [4:0]  rs1;
        input [2:0]  funct3;
        input [6:0]  opcode;
        begin
            enc_s = {imm12[11:5], rs2, rs1, funct3, imm12[4:0], opcode};
        end
    endfunction

    function [31:0] enc_b;
        input [12:0] imm13;
        input [4:0]  rs2;
        input [4:0]  rs1;
        input [2:0]  funct3;
        input [6:0]  opcode;
        begin
            enc_b = {imm13[12], imm13[10:5], rs2, rs1, funct3, imm13[4:1], imm13[11], opcode};
        end
    endfunction

    function [31:0] enc_u;
        input [19:0] imm20;
        input [4:0]  rd;
        input [6:0]  opcode;
        begin
            enc_u = {imm20, rd, opcode};
        end
    endfunction

    function [31:0] enc_j;
        input [20:0] imm21;
        input [4:0]  rd;
        input [6:0]  opcode;
        begin
            enc_j = {imm21[20], imm21[10:1], imm21[11], imm21[19:12], rd, opcode};
        end
    endfunction

    // ------------------------------------------------------------------------
    // Self-Checking Verification Task (uses !== to catch X/Z states)
    // ------------------------------------------------------------------------
    task check_imm;
        input [31:0]  inst_in;
        input [2:0]   src_in;
        input [31:0]  exp_imm;
        input [319:0] test_name;
        begin
            instruction = inst_in;
            ImmSrc      = src_in;
            #10;

            total_tests = total_tests + 1;
            if (ImmExt !== exp_imm) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %02d | %0s | Src=%b Inst=0x%08h | ImmExt=0x%08h (exp 0x%08h)",
                         total_tests, test_name, src_in, inst_in, ImmExt, exp_imm);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %02d | %0s | Src=%b Inst=0x%08h | ImmExt=0x%08h (exp 0x%08h)",
                         total_tests, test_name, src_in, inst_in, ImmExt, exp_imm);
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
        instruction = 32'd0;
        ImmSrc      = 3'b000;
        seed        = 32'h2026_1222;

        $display("================================================================================");
        $display("  RV32I Immediate Generator Self-Checking Verification Suite");
        $display("================================================================================");

        // --------------------------------------------------------------------
        // 1. I-Type (ImmSrc = 000): 12-bit signed immediate in inst[31:20]
        // --------------------------------------------------------------------
        // addi x1, x2, 5    -> inst = 0x00510093, exp = 0x00000005
        check_imm(32'h0051_0093, IMM_I, 32'h0000_0005, "I-type: positive +5 (ADDI)");
        // addi x3, x4, 123  -> inst = 0x07B20193, exp = 0x0000007B
        check_imm(32'h07B2_0193, IMM_I, 32'h0000_007B, "I-type: positive +123");
        // addi x1, x1, -1   -> inst = 0xFFF08093, exp = 0xFFFFFFFF
        check_imm(32'hFFF0_8093, IMM_I, 32'hFFFF_FFFF, "I-type: negative -1");
        // lw x5, -256(x6)   -> inst = 0xF0032283, exp = 0xFFFFFF00
        check_imm(32'hF003_2283, IMM_I, 32'hFFFF_FF00, "I-type: negative -256 (LW)");
        // addi x0, x0, 0    -> inst = 0x00000013, exp = 0x00000000
        check_imm(32'h0000_0013, IMM_I, 32'h0000_0000, "I-type: zero immediate (NOP)");
        // max positive +2047 (0x7FF) with non-zero lower fields
        check_imm(32'h7FFF_FFFF, IMM_I, 32'h0000_07FF, "I-type: max positive +2047");
        // min negative -2048 (0x800) with zero lower fields
        check_imm(32'h8000_0000, IMM_I, 32'hFFFF_F800, "I-type: min negative -2048");

        // --------------------------------------------------------------------
        // 2. S-Type (ImmSrc = 001): inst[31:25], inst[11:7]
        // --------------------------------------------------------------------
        // sw x5, 16(x2)     -> inst = 0x00512823, exp = 0x00000010
        check_imm(32'h0051_2823, IMM_S, 32'h0000_0010, "S-type: positive +16 (SW)");
        // sw x7, 1023(x1)   -> inst = 0x3E70AFA3, exp = 0x000003FF
        check_imm(32'h3E70_AFA3, IMM_S, 32'h0000_03FF, "S-type: positive +1023");
        // sw x2, -1(x3)     -> inst = 0xFE21AFA3, exp = 0xFFFFFFFF
        check_imm(32'hFE21_AFA3, IMM_S, 32'hFFFF_FFFF, "S-type: negative -1");
        // sw x4, -128(x5)   -> inst = 0xF842A023, exp = 0xFFFFFF80
        check_imm(32'hF842_A023, IMM_S, 32'hFFFF_FF80, "S-type: negative -128");
        // sw x0, 0(x0)      -> inst = 0x00002023, exp = 0x00000000
        check_imm(32'h0000_2023, IMM_S, 32'h0000_0000, "S-type: zero immediate");
        // max positive +2047 (0x7FF) -> inst[31:25]=0x3F, inst[11:7]=0x1F
        check_imm(32'h7E00_0F80, IMM_S, 32'h0000_07FF, "S-type: max positive +2047");
        // min negative -2048 (0x800) -> inst[31:25]=0x40, inst[11:7]=0x00
        check_imm(32'h8000_0000, IMM_S, 32'hFFFF_F800, "S-type: min negative -2048");

        // --------------------------------------------------------------------
        // 3. B-Type (ImmSrc = 010): 13-bit signed offset, bit 0 = 0
        //    inst[7] maps to imm[11]
        // --------------------------------------------------------------------
        // beq x1, x2, +8    -> inst = 0x00208463, exp = 0x00000008
        check_imm(32'h0020_8463, IMM_B, 32'h0000_0008, "B-type: positive +8 (BEQ)");
        // bne x3, x4, +256  -> inst = 0x10419063, exp = 0x00000100
        check_imm(32'h1041_9063, IMM_B, 32'h0000_0100, "B-type: positive +256");
        // beq x1, x2, -8    -> inst = 0xFE208CE3, exp = 0xFFFFFFF8
        check_imm(32'hFE20_8CE3, IMM_B, 32'hFFFF_FFF8, "B-type: negative -8");
        // blt x5, x6, -2048 -> imm[12]=1, imm[11]=1, imm[10:1]=0 -> inst = 0x8062C0E3
        check_imm(32'h8062_C0E3, IMM_B, 32'hFFFF_F800, "B-type: negative -2048");
        // beq x0, x0, 0     -> inst = 0x00000063, exp = 0x00000000
        check_imm(32'h0000_0063, IMM_B, 32'h0000_0000, "B-type: zero offset");
        // Isolate inst[7] -> imm[11]: +2048 = 0x00000800
        check_imm(32'h0000_0080, IMM_B, 32'h0000_0800, "B-type: imm[11] from inst[7]");
        // Max positive +4094 (0x0FFE): imm[12]=0, imm[11]=1, imm[10:1]=all 1s
        check_imm(32'h7FFF_FFE0, IMM_B, 32'h0000_0FFE, "B-type: max +4094 (bit0=0)");
        // Min negative -4096 (0xFFFFF000): imm[12]=1, imm[11:0]=0
        check_imm(32'h8000_0000, IMM_B, 32'hFFFF_F000, "B-type: min -4096 (bit0=0)");

        // --------------------------------------------------------------------
        // 4. U-Type (ImmSrc = 011): {inst[31:12], 12'b0}
        // --------------------------------------------------------------------
        // lui x5, 0x12345   -> inst = 0x123452B7, exp = 0x12345000
        check_imm(32'h1234_52B7, IMM_U, 32'h1234_5000, "U-type: LUI 0x12345000");
        // auipc x1, 0xFFFFF -> inst = 0xFFFFF097, exp = 0xFFFFF000
        check_imm(32'hFFFF_F097, IMM_U, 32'hFFFF_F000, "U-type: all 1s lower 12 = 0");
        // MSB set only      -> inst = 0x80000FFF, exp = 0x80000000
        check_imm(32'h8000_0FFF, IMM_U, 32'h8000_0000, "U-type: 0x80000000 lower 12 = 0");
        // Zero upper        -> inst = 0x00000FFF, exp = 0x00000000
        check_imm(32'h0000_0FFF, IMM_U, 32'h0000_0000, "U-type: zero upper, junk low");
        // Alternating pattern -> inst = 0xABCDE337, exp = 0xABCDE000
        check_imm(32'hABCD_E337, IMM_U, 32'hABCD_E000, "U-type: 0xABCDE000");

        // --------------------------------------------------------------------
        // 5. J-Type (ImmSrc = 100): 21-bit signed offset, bit 0 = 0
        //    inst[20] maps to imm[11]
        // --------------------------------------------------------------------
        // jal x1, +16       -> inst = 0x010000EF, exp = 0x00000010
        check_imm(32'h0100_00EF, IMM_J, 32'h0000_0010, "J-type: positive +16 (JAL)");
        // jal x1, +4096     -> imm[12]=1 (inst[12]) -> inst = 0x000010EF
        check_imm(32'h0000_10EF, IMM_J, 32'h0000_1000, "J-type: positive +4096");
        // jal x0, -4        -> inst = 0xFFDFF06F, exp = 0xFFFFFFFC
        check_imm(32'hFFDF_F06F, IMM_J, 32'hFFFF_FFFC, "J-type: negative -4");
        // jal x1, 0         -> inst = 0x000000EF, exp = 0x00000000
        check_imm(32'h0000_00EF, IMM_J, 32'h0000_0000, "J-type: zero offset");
        // Isolate inst[20] -> imm[11]: +2048 = 0x00000800
        check_imm(32'h0010_0000, IMM_J, 32'h0000_0800, "J-type: imm[11] from inst[20]");
        // Isolate inst[19:12] -> imm[19:12]: 0x000FF000
        check_imm(32'h000F_F000, IMM_J, 32'h000F_F000, "J-type: imm[19:12] mapping");
        // Max positive +1048574 (0x000FFFFE)
        check_imm(32'h7FFF_F06F, IMM_J, 32'h000F_FFFE, "J-type: max +1048574 (bit0=0)");
        // Min negative -1048576 (0xFFF00000)
        check_imm(32'h8000_006F, IMM_J, 32'hFFF0_0000, "J-type: min -1048576 (bit0=0)");

        // --------------------------------------------------------------------
        // 6. Invalid ImmSrc Default Handling (101, 110, 111)
        // --------------------------------------------------------------------
        check_imm(32'hFFFF_FFFF, 3'b101, 32'h0000_0000, "DEFAULT: invalid ImmSrc 101");
        check_imm(32'hDEAD_BEEF, 3'b110, 32'h0000_0000, "DEFAULT: invalid ImmSrc 110");
        check_imm(32'h1234_5678, 3'b111, 32'h0000_0000, "DEFAULT: invalid ImmSrc 111");

        // --------------------------------------------------------------------
        // 7. Randomized Round-Trip Testing (5 vectors per format = 25 tests)
        //    Encodes random immediates + random non-imm fields, then verifies
        //    DUT recovers the exact sign-extended/aligned immediate.
        // --------------------------------------------------------------------
        for (k = 0; k < 5; k = k + 1) begin
            rand_imm12 = $random(seed);
            rand_low   = $random(seed);
            rand_inst  = enc_i(rand_imm12, rand_low[19:15], rand_low[14:12], rand_low[11:7], rand_low[6:0]);
            rand_exp   = {{20{rand_imm12[11]}}, rand_imm12};
            check_imm(rand_inst, IMM_I, rand_exp, "RAND I-type round-trip");
        end

        for (k = 0; k < 5; k = k + 1) begin
            rand_imm12 = $random(seed);
            rand_low   = $random(seed);
            rand_inst  = enc_s(rand_imm12, rand_low[19:15], rand_low[14:10], rand_low[9:7], rand_low[6:0]);
            rand_exp   = {{20{rand_imm12[11]}}, rand_imm12};
            check_imm(rand_inst, IMM_S, rand_exp, "RAND S-type round-trip");
        end

        for (k = 0; k < 5; k = k + 1) begin
            rand_imm13 = {$random(seed)};
            rand_imm13[0] = 1'b0; // Branch offsets are 2-byte aligned
            rand_low   = $random(seed);
            rand_inst  = enc_b(rand_imm13, rand_low[19:15], rand_low[14:10], rand_low[9:7], rand_low[6:0]);
            rand_exp   = {{19{rand_imm13[12]}}, rand_imm13};
            check_imm(rand_inst, IMM_B, rand_exp, "RAND B-type round-trip");
        end

        for (k = 0; k < 5; k = k + 1) begin
            rand_imm20 = $random(seed);
            rand_low   = $random(seed);
            rand_inst  = enc_u(rand_imm20, rand_low[11:7], rand_low[6:0]);
            rand_exp   = {rand_imm20, 12'b0};
            check_imm(rand_inst, IMM_U, rand_exp, "RAND U-type round-trip");
        end

        for (k = 0; k < 5; k = k + 1) begin
            rand_imm21 = $random(seed);
            rand_imm21[0] = 1'b0; // Jump offsets are 2-byte aligned
            rand_low   = $random(seed);
            rand_inst  = enc_j(rand_imm21, rand_low[11:7], rand_low[6:0]);
            rand_exp   = {{11{rand_imm21[20]}}, rand_imm21};
            check_imm(rand_inst, IMM_J, rand_exp, "RAND J-type round-trip");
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
