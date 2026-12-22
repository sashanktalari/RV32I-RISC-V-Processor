// ============================================================================
// Testbench:   control_unit_tb
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Self-checking testbench for the RV32I Control Unit
//              (rtl/control/control_unit.v). Verifies all 37 supported
//              RV32I instructions, invalid funct3/funct7/shift/JALR/opcode
//              encodings, illegal instruction safety, and deterministic
//              randomized legal and arbitrary 32-bit instruction words.
//
// Waveform:    simulation/control_unit_waveform.vcd
// ============================================================================

`timescale 1ns/1ps

module control_unit_tb;

    // ------------------------------------------------------------------------
    // Encoding Constants (verified against Module 01 alu.v & Module 03 immgen)
    // ------------------------------------------------------------------------
    localparam [6:0] OP_RTYPE  = 7'b0110011;
    localparam [6:0] OP_ITYPE  = 7'b0010011;
    localparam [6:0] OP_LOAD   = 7'b0000011;
    localparam [6:0] OP_STORE  = 7'b0100011;
    localparam [6:0] OP_BRANCH = 7'b1100011;
    localparam [6:0] OP_JAL    = 7'b1101111;
    localparam [6:0] OP_JALR   = 7'b1100111;
    localparam [6:0] OP_LUI    = 7'b0110111;
    localparam [6:0] OP_AUIPC  = 7'b0010111;

    localparam [1:0] RES_ALU = 2'b00;
    localparam [1:0] RES_MEM = 2'b01;
    localparam [1:0] RES_PC4 = 2'b10;
    localparam [1:0] RES_IMM = 2'b11;

    localparam [2:0] IMM_I = 3'b000;
    localparam [2:0] IMM_S = 3'b001;
    localparam [2:0] IMM_B = 3'b010;
    localparam [2:0] IMM_U = 3'b011;
    localparam [2:0] IMM_J = 3'b100;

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
    reg  [31:0] instruction;
    wire        RegWrite;
    wire        MemRead;
    wire        MemWrite;
    wire        ALUSrc;
    wire        Branch;
    wire        Jump;
    wire        JumpReg;
    wire [1:0]  ResultSrc;
    wire [2:0]  ImmSrc;
    wire [3:0]  ALUControl;
    wire [2:0]  BranchType;
    wire        IllegalInstr;

    // ------------------------------------------------------------------------
    // Verification Scoreboard Counters and Randomization Variables
    // ------------------------------------------------------------------------
    integer     total_tests;
    integer     directed_tests;
    integer     random_tests;
    integer     pass_count;
    integer     fail_count;
    integer     seed;
    integer     k;
    reg  [31:0] r_inst;
    reg  [31:0] r_extra;

    // Reference model outputs
    reg         exp_rw, exp_mr, exp_mw, exp_as;
    reg         exp_br, exp_jmp, exp_jmpr, exp_ill;
    reg  [1:0]  exp_rsrc;
    reg  [2:0]  exp_isrc, exp_btype;
    reg  [3:0]  exp_alu;

    // ------------------------------------------------------------------------
    // Instantiate Device Under Test (DUT)
    // ------------------------------------------------------------------------
    control_unit dut (
        .instruction  (instruction),
        .RegWrite     (RegWrite),
        .MemRead      (MemRead),
        .MemWrite     (MemWrite),
        .ALUSrc       (ALUSrc),
        .Branch       (Branch),
        .Jump         (Jump),
        .JumpReg      (JumpReg),
        .ResultSrc    (ResultSrc),
        .ImmSrc       (ImmSrc),
        .ALUControl   (ALUControl),
        .BranchType   (BranchType),
        .IllegalInstr (IllegalInstr)
    );

    // ------------------------------------------------------------------------
    // VCD Waveform Dump
    // ------------------------------------------------------------------------
    initial begin
        $dumpfile("simulation/control_unit_waveform.vcd");
        $dumpvars(0, control_unit_tb);
    end

    // ------------------------------------------------------------------------
    // Instruction Encoding Helper Functions
    // ------------------------------------------------------------------------
    function [31:0] enc_r;
        input [6:0] f7;
        input [4:0] rs2;
        input [4:0] rs1;
        input [2:0] f3;
        input [4:0] rd;
        begin
            enc_r = {f7, rs2, rs1, f3, rd, OP_RTYPE};
        end
    endfunction

    function [31:0] enc_i;
        input [11:0] imm12;
        input [4:0]  rs1;
        input [2:0]  f3;
        input [4:0]  rd;
        input [6:0]  op;
        begin
            enc_i = {imm12, rs1, f3, rd, op};
        end
    endfunction

    function [31:0] enc_s;
        input [11:0] imm12;
        input [4:0]  rs2;
        input [4:0]  rs1;
        input [2:0]  f3;
        begin
            enc_s = {imm12[11:5], rs2, rs1, f3, imm12[4:0], OP_STORE};
        end
    endfunction

    function [31:0] enc_b;
        input [12:0] imm13;
        input [4:0]  rs2;
        input [4:0]  rs1;
        input [2:0]  f3;
        begin
            enc_b = {imm13[12], imm13[10:5], rs2, rs1, f3, imm13[4:1], imm13[11], OP_BRANCH};
        end
    endfunction

    function [31:0] enc_u;
        input [19:0] imm20;
        input [4:0]  rd;
        input [6:0]  op;
        begin
            enc_u = {imm20, rd, op};
        end
    endfunction

    function [31:0] enc_j;
        input [20:0] imm21;
        input [4:0]  rd;
        begin
            enc_j = {imm21[20], imm21[10:1], imm21[11], imm21[19:12], rd, OP_JAL};
        end
    endfunction

    // ------------------------------------------------------------------------
    // Self-Checking Control Output Verification Task (uses !== for X/Z)
    // ------------------------------------------------------------------------
    task check_ctrl;
        input [31:0]  inst_in;
        input         e_rw, e_mr, e_mw, e_as;
        input         e_br, e_jmp, e_jmpr;
        input [1:0]   e_rsrc;
        input [2:0]   e_isrc;
        input [3:0]   e_alu;
        input [2:0]   e_btype;
        input         e_ill;
        input         is_random;
        input [319:0] test_name;
        begin
            instruction = inst_in;
            #10;

            total_tests = total_tests + 1;
            if (is_random) random_tests = random_tests + 1;
            else           directed_tests = directed_tests + 1;

            if ((RegWrite     !== e_rw)    ||
                (MemRead      !== e_mr)    ||
                (MemWrite     !== e_mw)    ||
                (ALUSrc       !== e_as)    ||
                (Branch       !== e_br)    ||
                (Jump         !== e_jmp)   ||
                (JumpReg      !== e_jmpr)  ||
                (ResultSrc    !== e_rsrc)  ||
                (ImmSrc       !== e_isrc)  ||
                (ALUControl   !== e_alu)   ||
                (BranchType   !== e_btype) ||
                (IllegalInstr !== e_ill)) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | Inst=0x%08h", total_tests, test_name, inst_in);
                $display("       ACT: RW=%b MR=%b MW=%b AS=%b BR=%b J=%b JR=%b RSrc=%b ISrc=%b ALU=%b BT=%b ILL=%b",
                         RegWrite, MemRead, MemWrite, ALUSrc, Branch, Jump, JumpReg,
                         ResultSrc, ImmSrc, ALUControl, BranchType, IllegalInstr);
                $display("       EXP: RW=%b MR=%b MW=%b AS=%b BR=%b J=%b JR=%b RSrc=%b ISrc=%b ALU=%b BT=%b ILL=%b",
                         e_rw, e_mr, e_mw, e_as, e_br, e_jmp, e_jmpr,
                         e_rsrc, e_isrc, e_alu, e_btype, e_ill);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | Inst=0x%08h | RW=%b MR=%b MW=%b AS=%b BR=%b J=%b JR=%b RS=%b IS=%b ALU=%b BT=%b ILL=%b",
                         total_tests, test_name, inst_in,
                         RegWrite, MemRead, MemWrite, ALUSrc, Branch, Jump, JumpReg,
                         ResultSrc, ImmSrc, ALUControl, BranchType, IllegalInstr);
            end
        end
    endtask

    task check_illegal;
        input [31:0]  inst_in;
        input         is_random;
        input [319:0] test_name;
        begin
            check_ctrl(inst_in, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0,
                       RES_ALU, IMM_I, ALU_ADD, 3'b000, 1'b1, is_random, test_name);
        end
    endtask

    // ------------------------------------------------------------------------
    // Independent Reference Model for Arbitrary 32-bit Instruction Words
    // ------------------------------------------------------------------------
    task ref_decode;
        input [31:0] inst;
        reg [6:0] op;
        reg [2:0] f3;
        reg [6:0] f7;
        begin
            op = inst[6:0];
            f3 = inst[14:12];
            f7 = inst[31:25];

            exp_rw = 1'b0; exp_mr = 1'b0; exp_mw = 1'b0; exp_as = 1'b0;
            exp_br = 1'b0; exp_jmp = 1'b0; exp_jmpr = 1'b0;
            exp_rsrc = RES_ALU; exp_isrc = IMM_I; exp_alu = ALU_ADD;
            exp_btype = 3'b000; exp_ill = 1'b1;

            if (op == OP_RTYPE) begin
                if      (f3 == 3'b000 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_alu = ALU_ADD;  exp_ill = 1'b0; end
                else if (f3 == 3'b000 && f7 == 7'b0100000) begin exp_rw = 1'b1; exp_alu = ALU_SUB;  exp_ill = 1'b0; end
                else if (f3 == 3'b001 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_alu = ALU_SLL;  exp_ill = 1'b0; end
                else if (f3 == 3'b010 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_alu = ALU_SLT;  exp_ill = 1'b0; end
                else if (f3 == 3'b011 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_alu = ALU_SLTU; exp_ill = 1'b0; end
                else if (f3 == 3'b100 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_alu = ALU_XOR;  exp_ill = 1'b0; end
                else if (f3 == 3'b101 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_alu = ALU_SRL;  exp_ill = 1'b0; end
                else if (f3 == 3'b101 && f7 == 7'b0100000) begin exp_rw = 1'b1; exp_alu = ALU_SRA;  exp_ill = 1'b0; end
                else if (f3 == 3'b110 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_alu = ALU_OR;   exp_ill = 1'b0; end
                else if (f3 == 3'b111 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_alu = ALU_AND;  exp_ill = 1'b0; end
            end else if (op == OP_ITYPE) begin
                if      (f3 == 3'b000) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_ADD;  exp_ill = 1'b0; end
                else if (f3 == 3'b010) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_SLT;  exp_ill = 1'b0; end
                else if (f3 == 3'b011) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_SLTU; exp_ill = 1'b0; end
                else if (f3 == 3'b100) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_XOR;  exp_ill = 1'b0; end
                else if (f3 == 3'b110) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_OR;   exp_ill = 1'b0; end
                else if (f3 == 3'b111) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_AND;  exp_ill = 1'b0; end
                else if (f3 == 3'b001 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_SLL; exp_ill = 1'b0; end
                else if (f3 == 3'b101 && f7 == 7'b0000000) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_SRL; exp_ill = 1'b0; end
                else if (f3 == 3'b101 && f7 == 7'b0100000) begin exp_rw = 1'b1; exp_as = 1'b1; exp_alu = ALU_SRA; exp_ill = 1'b0; end
            end else if (op == OP_LOAD) begin
                if (f3 == 3'b000 || f3 == 3'b001 || f3 == 3'b010 || f3 == 3'b100 || f3 == 3'b101) begin
                    exp_rw = 1'b1; exp_mr = 1'b1; exp_as = 1'b1; exp_rsrc = RES_MEM; exp_ill = 1'b0;
                end
            end else if (op == OP_STORE) begin
                if (f3 == 3'b000 || f3 == 3'b001 || f3 == 3'b010) begin
                    exp_mw = 1'b1; exp_as = 1'b1; exp_isrc = IMM_S; exp_ill = 1'b0;
                end
            end else if (op == OP_BRANCH) begin
                if (f3 == 3'b000 || f3 == 3'b001 || f3 == 3'b100 || f3 == 3'b101 || f3 == 3'b110 || f3 == 3'b111) begin
                    exp_br = 1'b1; exp_isrc = IMM_B; exp_alu = ALU_SUB; exp_btype = f3; exp_ill = 1'b0;
                end
            end else if (op == OP_JAL) begin
                exp_rw = 1'b1; exp_jmp = 1'b1; exp_isrc = IMM_J; exp_rsrc = RES_PC4; exp_ill = 1'b0;
            end else if (op == OP_JALR) begin
                if (f3 == 3'b000) begin
                    exp_rw = 1'b1; exp_jmpr = 1'b1; exp_as = 1'b1; exp_rsrc = RES_PC4; exp_ill = 1'b0;
                end
            end else if (op == OP_LUI) begin
                exp_rw = 1'b1; exp_isrc = IMM_U; exp_rsrc = RES_IMM; exp_ill = 1'b0;
            end else if (op == OP_AUIPC) begin
                exp_rw = 1'b1; exp_as = 1'b1; exp_isrc = IMM_U; exp_rsrc = RES_ALU; exp_ill = 1'b0;
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Test Stimulus Execution
    // ------------------------------------------------------------------------
    initial begin
        instruction    = 32'd0;
        total_tests    = 0;
        directed_tests = 0;
        random_tests   = 0;
        pass_count     = 0;
        fail_count     = 0;
        seed           = 32'h2026_1224;

        $display("================================================================================");
        $display("  RV32I Control Unit Self-Checking Verification Suite");
        $display("================================================================================");

        // --------------------------------------------------------------------
        // A. R-Type Instructions (10 directed tests)
        //    RW=1, MR=0, MW=0, AS=0, BR=0, J=0, JR=0, RS=00, IS=000, BT=000, ILL=0
        // --------------------------------------------------------------------
        check_ctrl(enc_r(7'b0000000, 5'd2, 5'd1, 3'b000, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_ADD,  3'b000, 0, 0, "R-type: ADD");
        check_ctrl(enc_r(7'b0100000, 5'd2, 5'd1, 3'b000, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_SUB,  3'b000, 0, 0, "R-type: SUB");
        check_ctrl(enc_r(7'b0000000, 5'd2, 5'd1, 3'b001, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_SLL,  3'b000, 0, 0, "R-type: SLL");
        check_ctrl(enc_r(7'b0000000, 5'd2, 5'd1, 3'b010, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_SLT,  3'b000, 0, 0, "R-type: SLT");
        check_ctrl(enc_r(7'b0000000, 5'd2, 5'd1, 3'b011, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_SLTU, 3'b000, 0, 0, "R-type: SLTU");
        check_ctrl(enc_r(7'b0000000, 5'd2, 5'd1, 3'b100, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_XOR,  3'b000, 0, 0, "R-type: XOR");
        check_ctrl(enc_r(7'b0000000, 5'd2, 5'd1, 3'b101, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_SRL,  3'b000, 0, 0, "R-type: SRL");
        check_ctrl(enc_r(7'b0100000, 5'd2, 5'd1, 3'b101, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_SRA,  3'b000, 0, 0, "R-type: SRA");
        check_ctrl(enc_r(7'b0000000, 5'd2, 5'd1, 3'b110, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_OR,   3'b000, 0, 0, "R-type: OR");
        check_ctrl(enc_r(7'b0000000, 5'd2, 5'd1, 3'b111, 5'd3), 1,0,0,0, 0,0,0, RES_ALU, IMM_I, ALU_AND,  3'b000, 0, 0, "R-type: AND");

        // --------------------------------------------------------------------
        // B. I-Type Arithmetic / Logic / Shift Instructions (9 directed tests)
        // --------------------------------------------------------------------
        check_ctrl(enc_i(12'h00A, 5'd1, 3'b000, 5'd2, OP_ITYPE),            1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_ADD,  3'b000, 0, 0, "I-type: ADDI");
        check_ctrl(enc_i(12'hFFF, 5'd1, 3'b010, 5'd2, OP_ITYPE),            1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_SLT,  3'b000, 0, 0, "I-type: SLTI");
        check_ctrl(enc_i(12'h123, 5'd1, 3'b011, 5'd2, OP_ITYPE),            1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_SLTU, 3'b000, 0, 0, "I-type: SLTIU");
        check_ctrl(enc_i(12'h0F0, 5'd1, 3'b100, 5'd2, OP_ITYPE),            1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_XOR,  3'b000, 0, 0, "I-type: XORI");
        check_ctrl(enc_i(12'h00F, 5'd1, 3'b110, 5'd2, OP_ITYPE),            1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_OR,   3'b000, 0, 0, "I-type: ORI");
        check_ctrl(enc_i(12'h555, 5'd1, 3'b111, 5'd2, OP_ITYPE),            1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_AND,  3'b000, 0, 0, "I-type: ANDI");
        check_ctrl(enc_i({7'b0000000, 5'd5},  5'd1, 3'b001, 5'd2, OP_ITYPE),1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_SLL,  3'b000, 0, 0, "I-type: SLLI");
        check_ctrl(enc_i({7'b0000000, 5'd31}, 5'd1, 3'b101, 5'd2, OP_ITYPE),1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_SRL,  3'b000, 0, 0, "I-type: SRLI");
        check_ctrl(enc_i({7'b0100000, 5'd4},  5'd1, 3'b101, 5'd2, OP_ITYPE),1,0,0,1, 0,0,0, RES_ALU, IMM_I, ALU_SRA,  3'b000, 0, 0, "I-type: SRAI");

        // --------------------------------------------------------------------
        // C. Load Instructions (5 directed tests)
        // --------------------------------------------------------------------
        check_ctrl(enc_i(12'h004, 5'd2, 3'b000, 5'd5, OP_LOAD), 1,1,0,1, 0,0,0, RES_MEM, IMM_I, ALU_ADD, 3'b000, 0, 0, "Load: LB");
        check_ctrl(enc_i(12'h008, 5'd2, 3'b001, 5'd5, OP_LOAD), 1,1,0,1, 0,0,0, RES_MEM, IMM_I, ALU_ADD, 3'b000, 0, 0, "Load: LH");
        check_ctrl(enc_i(12'h00C, 5'd2, 3'b010, 5'd5, OP_LOAD), 1,1,0,1, 0,0,0, RES_MEM, IMM_I, ALU_ADD, 3'b000, 0, 0, "Load: LW");
        check_ctrl(enc_i(12'h010, 5'd2, 3'b100, 5'd5, OP_LOAD), 1,1,0,1, 0,0,0, RES_MEM, IMM_I, ALU_ADD, 3'b000, 0, 0, "Load: LBU");
        check_ctrl(enc_i(12'h014, 5'd2, 3'b101, 5'd5, OP_LOAD), 1,1,0,1, 0,0,0, RES_MEM, IMM_I, ALU_ADD, 3'b000, 0, 0, "Load: LHU");

        // --------------------------------------------------------------------
        // D. Store Instructions (3 directed tests)
        // --------------------------------------------------------------------
        check_ctrl(enc_s(12'h004, 5'd3, 5'd2, 3'b000), 0,0,1,1, 0,0,0, RES_ALU, IMM_S, ALU_ADD, 3'b000, 0, 0, "Store: SB");
        check_ctrl(enc_s(12'h008, 5'd3, 5'd2, 3'b001), 0,0,1,1, 0,0,0, RES_ALU, IMM_S, ALU_ADD, 3'b000, 0, 0, "Store: SH");
        check_ctrl(enc_s(12'h00C, 5'd3, 5'd2, 3'b010), 0,0,1,1, 0,0,0, RES_ALU, IMM_S, ALU_ADD, 3'b000, 0, 0, "Store: SW");

        // --------------------------------------------------------------------
        // E. Conditional Branch Instructions (6 directed tests)
        // --------------------------------------------------------------------
        check_ctrl(enc_b(13'h0008, 5'd2, 5'd1, 3'b000), 0,0,0,0, 1,0,0, RES_ALU, IMM_B, ALU_SUB, 3'b000, 0, 0, "Branch: BEQ");
        check_ctrl(enc_b(13'h0010, 5'd2, 5'd1, 3'b001), 0,0,0,0, 1,0,0, RES_ALU, IMM_B, ALU_SUB, 3'b001, 0, 0, "Branch: BNE");
        check_ctrl(enc_b(13'h0020, 5'd2, 5'd1, 3'b100), 0,0,0,0, 1,0,0, RES_ALU, IMM_B, ALU_SUB, 3'b100, 0, 0, "Branch: BLT");
        check_ctrl(enc_b(13'h1FF0, 5'd2, 5'd1, 3'b101), 0,0,0,0, 1,0,0, RES_ALU, IMM_B, ALU_SUB, 3'b101, 0, 0, "Branch: BGE");
        check_ctrl(enc_b(13'h0040, 5'd2, 5'd1, 3'b110), 0,0,0,0, 1,0,0, RES_ALU, IMM_B, ALU_SUB, 3'b110, 0, 0, "Branch: BLTU");
        check_ctrl(enc_b(13'h0080, 5'd2, 5'd1, 3'b111), 0,0,0,0, 1,0,0, RES_ALU, IMM_B, ALU_SUB, 3'b111, 0, 0, "Branch: BGEU");

        // --------------------------------------------------------------------
        // F-I. Jumps & Upper Immediates (4 directed tests)
        // --------------------------------------------------------------------
        check_ctrl(enc_j(21'h000100, 5'd1),                    1,0,0,0, 0,1,0, RES_PC4, IMM_J, ALU_ADD, 3'b000, 0, 0, "Jump: JAL");
        check_ctrl(enc_i(12'h008, 5'd1, 3'b000, 5'd5, OP_JALR),1,0,0,1, 0,0,1, RES_PC4, IMM_I, ALU_ADD, 3'b000, 0, 0, "JumpReg: JALR");
        check_ctrl(enc_u(20'h12345, 5'd5, OP_LUI),             1,0,0,0, 0,0,0, RES_IMM, IMM_U, ALU_ADD, 3'b000, 0, 0, "Upper: LUI");
        check_ctrl(enc_u(20'hABCDE, 5'd5, OP_AUIPC),           1,0,0,1, 0,0,0, RES_ALU, IMM_U, ALU_ADD, 3'b000, 0, 0, "Upper: AUIPC");

        // --------------------------------------------------------------------
        // Invalid R-type funct7 combinations (9 directed tests)
        // --------------------------------------------------------------------
        check_illegal(enc_r(7'b0000001, 5'd2, 5'd1, 3'b000, 5'd3), 0, "ILL R: ADD funct7=0000001");
        check_illegal(enc_r(7'b0100000, 5'd2, 5'd1, 3'b001, 5'd3), 0, "ILL R: SLL funct7=0100000");
        check_illegal(enc_r(7'b0100000, 5'd2, 5'd1, 3'b010, 5'd3), 0, "ILL R: SLT funct7=0100000");
        check_illegal(enc_r(7'b0100000, 5'd2, 5'd1, 3'b011, 5'd3), 0, "ILL R: SLTU funct7=0100000");
        check_illegal(enc_r(7'b0100000, 5'd2, 5'd1, 3'b100, 5'd3), 0, "ILL R: XOR funct7=0100000");
        check_illegal(enc_r(7'b0000001, 5'd2, 5'd1, 3'b101, 5'd3), 0, "ILL R: SRL funct7=0000001");
        check_illegal(enc_r(7'b0100000, 5'd2, 5'd1, 3'b110, 5'd3), 0, "ILL R: OR funct7=0100000");
        check_illegal(enc_r(7'b0100000, 5'd2, 5'd1, 3'b111, 5'd3), 0, "ILL R: AND funct7=0100000");
        check_illegal(enc_r(7'b1111111, 5'd2, 5'd1, 3'b000, 5'd3), 0, "ILL R: ADD funct7=1111111");

        // --------------------------------------------------------------------
        // Invalid Shift-Immediate encodings (4 directed tests)
        // --------------------------------------------------------------------
        check_illegal(enc_i({7'b0100000, 5'd5}, 5'd1, 3'b001, 5'd2, OP_ITYPE), 0, "ILL I: SLLI f7=0100000");
        check_illegal(enc_i({7'b0000001, 5'd5}, 5'd1, 3'b001, 5'd2, OP_ITYPE), 0, "ILL I: SLLI f7=0000001");
        check_illegal(enc_i({7'b0000001, 5'd5}, 5'd1, 3'b101, 5'd2, OP_ITYPE), 0, "ILL I: SRLI f7=0000001");
        check_illegal(enc_i({7'b1111111, 5'd5}, 5'd1, 3'b101, 5'd2, OP_ITYPE), 0, "ILL I: SRAI f7=1111111");

        // --------------------------------------------------------------------
        // Invalid Load funct3 (3 directed tests)
        // --------------------------------------------------------------------
        check_illegal(enc_i(12'h000, 5'd2, 3'b011, 5'd5, OP_LOAD), 0, "ILL Load: funct3=011");
        check_illegal(enc_i(12'h000, 5'd2, 3'b110, 5'd5, OP_LOAD), 0, "ILL Load: funct3=110");
        check_illegal(enc_i(12'h000, 5'd2, 3'b111, 5'd5, OP_LOAD), 0, "ILL Load: funct3=111");

        // --------------------------------------------------------------------
        // Invalid Store funct3 (5 directed tests)
        // --------------------------------------------------------------------
        check_illegal(enc_s(12'h000, 5'd3, 5'd2, 3'b011), 0, "ILL Store: funct3=011");
        check_illegal(enc_s(12'h000, 5'd3, 5'd2, 3'b100), 0, "ILL Store: funct3=100");
        check_illegal(enc_s(12'h000, 5'd3, 5'd2, 3'b101), 0, "ILL Store: funct3=101");
        check_illegal(enc_s(12'h000, 5'd3, 5'd2, 3'b110), 0, "ILL Store: funct3=110");
        check_illegal(enc_s(12'h000, 5'd3, 5'd2, 3'b111), 0, "ILL Store: funct3=111");

        // --------------------------------------------------------------------
        // Invalid Branch funct3 (2 directed tests)
        // --------------------------------------------------------------------
        check_illegal(enc_b(13'h0008, 5'd2, 5'd1, 3'b010), 0, "ILL Branch: funct3=010");
        check_illegal(enc_b(13'h0008, 5'd2, 5'd1, 3'b011), 0, "ILL Branch: funct3=011");

        // --------------------------------------------------------------------
        // Invalid JALR funct3 (7 directed tests)
        // --------------------------------------------------------------------
        check_illegal(enc_i(12'h000, 5'd1, 3'b001, 5'd5, OP_JALR), 0, "ILL JALR: funct3=001");
        check_illegal(enc_i(12'h000, 5'd1, 3'b010, 5'd5, OP_JALR), 0, "ILL JALR: funct3=010");
        check_illegal(enc_i(12'h000, 5'd1, 3'b011, 5'd5, OP_JALR), 0, "ILL JALR: funct3=011");
        check_illegal(enc_i(12'h000, 5'd1, 3'b100, 5'd5, OP_JALR), 0, "ILL JALR: funct3=100");
        check_illegal(enc_i(12'h000, 5'd1, 3'b101, 5'd5, OP_JALR), 0, "ILL JALR: funct3=101");
        check_illegal(enc_i(12'h000, 5'd1, 3'b110, 5'd5, OP_JALR), 0, "ILL JALR: funct3=110");
        check_illegal(enc_i(12'h000, 5'd1, 3'b111, 5'd5, OP_JALR), 0, "ILL JALR: funct3=111");

        // --------------------------------------------------------------------
        // Unsupported Opcodes (7 directed tests)
        // --------------------------------------------------------------------
        check_illegal(32'h0000_0000, 0, "ILL OP: 0000000");
        check_illegal(32'hFFFF_FFFF, 0, "ILL OP: 1111111");
        check_illegal(32'h0000_0073, 0, "ILL OP: ECALL (1110011)");
        check_illegal(32'h0000_000F, 0, "ILL OP: FENCE (0001111)");
        check_illegal(32'h0000_002F, 0, "ILL OP: AMO (0101111)");
        check_illegal(32'hDEAD_BE55, 0, "ILL OP: 1010101");
        check_illegal(32'h1234_5601, 0, "ILL OP: 0000001");

        // --------------------------------------------------------------------
        // Deterministic Randomized Instruction Words (30 arbitrary + 20 valid opcodes)
        // --------------------------------------------------------------------
        for (k = 0; k < 30; k = k + 1) begin
            r_inst = $random(seed);
            ref_decode(r_inst);
            check_ctrl(r_inst, exp_rw, exp_mr, exp_mw, exp_as, exp_br, exp_jmp, exp_jmpr,
                       exp_rsrc, exp_isrc, exp_alu, exp_btype, exp_ill, 1, "RAND arbitrary 32-bit");
        end

        for (k = 0; k < 20; k = k + 1) begin
            r_inst  = $random(seed);
            r_extra = $random(seed);
            case (k % 9)
                0: r_inst[6:0] = OP_RTYPE;
                1: r_inst[6:0] = OP_ITYPE;
                2: r_inst[6:0] = OP_LOAD;
                3: r_inst[6:0] = OP_STORE;
                4: r_inst[6:0] = OP_BRANCH;
                5: r_inst[6:0] = OP_JAL;
                6: r_inst[6:0] = OP_JALR;
                7: r_inst[6:0] = OP_LUI;
                default: r_inst[6:0] = OP_AUIPC;
            endcase
            // Mix in occasional valid funct7 bits for R-type and shift-immediate
            if ((k % 9 == 0) || (k % 9 == 1)) begin
                r_inst[31:25] = r_extra[0] ? 7'b0000000 : (r_extra[1] ? 7'b0100000 : r_inst[31:25]);
            end
            if (k % 9 == 6) begin
                r_inst[14:12] = r_extra[0] ? 3'b000 : r_extra[3:1];
            end
            ref_decode(r_inst);
            check_ctrl(r_inst, exp_rw, exp_mr, exp_mw, exp_as, exp_br, exp_jmp, exp_jmpr,
                       exp_rsrc, exp_isrc, exp_alu, exp_btype, exp_ill, 1, "RAND valid-opcode mix");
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
