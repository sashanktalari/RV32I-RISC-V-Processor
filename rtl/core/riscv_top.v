// ============================================================================
// Module:      riscv_top
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Top-level single-cycle RV32I 32-bit RISC-V processor
//              integrating all seven verified modules:
//                1. program_counter     (Module 04)
//                2. instruction_memory  (Module 06)
//                3. control_unit        (Module 05)
//                4. register_file       (Module 02)
//                5. immediate_generator (Module 03)
//                6. alu                 (Module 01)
//                7. data_memory         (Module 07)
//
//              Supports R-type, I-type ALU/shifts, Loads (LB/LH/LW/LBU/LHU),
//              Stores (SB/SH/SW), Branches (BEQ/BNE/BLT/BGE/BLTU/BGEU),
//              JAL, JALR (with target bit 0 cleared), LUI, and AUIPC.
//              Illegal instructions keep all side-effect signals deasserted.
//
// Standards:   Synthesizable Verilog-2001 (compatible with Icarus Verilog
//              -g2005 / -g2012, Vivado, Quartus, Yosys).
// ============================================================================

`timescale 1ns/1ps

module riscv_top #(
    parameter integer IMEM_DEPTH      = 256,
    parameter integer IMEM_ADDR_WIDTH = 8,
    parameter         IMEM_INIT_FILE  = "simulation/processor_program.hex",
    parameter integer DMEM_DEPTH      = 256,
    parameter integer DMEM_ADDR_WIDTH = 8
) (
    input  wire        clk,                  // System clock (positive-edge triggered)
    input  wire        reset,                // Active-high synchronous reset
    input  wire        enable,               // Execution enable (0 = stall PC & writes)
    output wire [31:0] debug_pc,             // Current PC value
    output wire [31:0] debug_instruction,    // Current fetched instruction
    output wire        debug_regwrite,       // Gated register-file write enable
    output wire        debug_memwrite,       // Gated data-memory write enable
    output wire        debug_memread,        // Gated data-memory read enable
    output wire        debug_branch_taken,   // 1 when conditional branch is taken
    output wire        debug_illegal_instr,  // 1 when illegal instruction decoded
    output wire [31:0] debug_alu_result,     // ALU output value
    output wire [31:0] debug_writeback_data  // Data presented to register file write port
);

    // ------------------------------------------------------------------------
    // Constants Matching control_unit.v (Module 05)
    // ------------------------------------------------------------------------
    localparam [6:0] OP_AUIPC = 7'b0010111;

    localparam [1:0] RES_ALU  = 2'b00;
    localparam [1:0] RES_MEM  = 2'b01;
    localparam [1:0] RES_PC4  = 2'b10;
    localparam [1:0] RES_IMM  = 2'b11;

    localparam [2:0] BR_BEQ   = 3'b000;
    localparam [2:0] BR_BNE   = 3'b001;
    localparam [2:0] BR_BLT   = 3'b100;
    localparam [2:0] BR_BGE   = 3'b101;
    localparam [2:0] BR_BLTU  = 3'b110;
    localparam [2:0] BR_BGEU  = 3'b111;

    // ------------------------------------------------------------------------
    // Internal Datapath & Control Signals
    // ------------------------------------------------------------------------
    wire [31:0] pc;
    wire [31:0] pc_plus4;
    wire [31:0] instruction;
    wire        imem_addr_valid;

    // Instruction fields
    wire [6:0]  opcode;
    wire [4:0]  rd;
    wire [2:0]  funct3;
    wire [4:0]  rs1;
    wire [4:0]  rs2;
    wire [6:0]  funct7;

    // Control unit outputs
    wire        ctrl_regwrite;
    wire        ctrl_memread;
    wire        ctrl_memwrite;
    wire        ctrl_alusrc;
    wire        ctrl_branch;
    wire        ctrl_jump;
    wire        ctrl_jumpreg;
    wire [1:0]  ctrl_resultsrc;
    wire [2:0]  ctrl_immsrc;
    wire [3:0]  ctrl_alucontrol;
    wire [2:0]  ctrl_branchtype;
    wire        ctrl_illegal;

    // Gated side-effect controls (prevent writes during stall or illegal instr)
    wire        rf_regwrite;
    wire        dm_memread;
    wire        dm_memwrite;

    // Datapath buses
    wire [31:0] rs1_data;
    wire [31:0] rs2_data;
    wire [31:0] imm_ext;
    wire [31:0] alu_src_a;
    wire [31:0] alu_src_b;
    wire [31:0] alu_result;
    wire        alu_zero;
    wire [31:0] dmem_read_data;
    wire        dmem_addr_valid;
    reg  [31:0] writeback_data;

    // Branch and jump evaluation
    reg         branch_cond;
    wire        branch_taken;
    wire        jump_active;
    wire [31:0] branch_target;
    wire [31:0] jump_target;

    // ------------------------------------------------------------------------
    // Instruction Field Extraction
    // ------------------------------------------------------------------------
    assign opcode   = instruction[6:0];
    assign rd       = instruction[11:7];
    assign funct3   = instruction[14:12];
    assign rs1      = instruction[19:15];
    assign rs2      = instruction[24:20];
    assign funct7   = instruction[31:25];

    assign pc_plus4 = pc + 32'd4;

    // ------------------------------------------------------------------------
    // Module 04: Program Counter
    // ------------------------------------------------------------------------
    program_counter u_pc (
        .clk           (clk),
        .reset         (reset),
        .enable        (enable),
        .branch        (branch_taken),
        .jump          (jump_active),
        .branch_target (branch_target),
        .jump_target   (jump_target),
        .pc            (pc)
    );

    // ------------------------------------------------------------------------
    // Module 06: Instruction Memory (Read-Only ROM)
    // ------------------------------------------------------------------------
    instruction_memory #(
        .DEPTH      (IMEM_DEPTH),
        .ADDR_WIDTH (IMEM_ADDR_WIDTH),
        .INIT_FILE  (IMEM_INIT_FILE)
    ) u_imem (
        .pc            (pc),
        .instruction   (instruction),
        .address_valid (imem_addr_valid)
    );

    // ------------------------------------------------------------------------
    // Module 05: Control Unit (Combinational Decoder)
    // ------------------------------------------------------------------------
    control_unit u_ctrl (
        .instruction  (instruction),
        .RegWrite     (ctrl_regwrite),
        .MemRead      (ctrl_memread),
        .MemWrite     (ctrl_memwrite),
        .ALUSrc       (ctrl_alusrc),
        .Branch       (ctrl_branch),
        .Jump         (ctrl_jump),
        .JumpReg      (ctrl_jumpreg),
        .ResultSrc    (ctrl_resultsrc),
        .ImmSrc       (ctrl_immsrc),
        .ALUControl   (ctrl_alucontrol),
        .BranchType   (ctrl_branchtype),
        .IllegalInstr (ctrl_illegal)
    );

    // Gate side-effect enables with !IllegalInstr and enable (stall protection)
    assign rf_regwrite = ctrl_regwrite && !ctrl_illegal && enable;
    assign dm_memwrite = ctrl_memwrite && !ctrl_illegal && enable;
    assign dm_memread  = ctrl_memread  && !ctrl_illegal;

    // ------------------------------------------------------------------------
    // Module 02: 32 x 32-bit Register File (x0 hardwired to zero)
    // ------------------------------------------------------------------------
    register_file u_regfile (
        .clk       (clk),
        .reset     (reset),
        .RegWrite  (rf_regwrite),
        .ReadReg1  (rs1),
        .ReadReg2  (rs2),
        .WriteReg  (rd),
        .WriteData (writeback_data),
        .ReadData1 (rs1_data),
        .ReadData2 (rs2_data)
    );

    // ------------------------------------------------------------------------
    // Module 03: Immediate Generator
    // ------------------------------------------------------------------------
    immediate_generator u_immgen (
        .instruction (instruction),
        .ImmSrc      (ctrl_immsrc),
        .ImmExt      (imm_ext)
    );

    // ------------------------------------------------------------------------
    // ALU Operand Multiplexers & Module 01: 32-bit ALU
    // Operand A selects PC for AUIPC, otherwise rs1_data.
    // Operand B selects imm_ext when ALUSrc is high, otherwise rs2_data.
    // ------------------------------------------------------------------------
    assign alu_src_a = (opcode == OP_AUIPC) ? pc : rs1_data;
    assign alu_src_b = ctrl_alusrc ? imm_ext : rs2_data;

    alu u_alu (
        .A       (alu_src_a),
        .B       (alu_src_b),
        .ALU_Sel (ctrl_alucontrol),
        .Result  (alu_result),
        .Zero    (alu_zero)
    );

    // ------------------------------------------------------------------------
    // Branch Condition Evaluation & Target Address Generation
    // Uses direct signed/unsigned comparisons for BLT/BGE/BLTU/BGEU to avoid
    // subtraction overflow errors, and alu_zero for BEQ/BNE.
    // ------------------------------------------------------------------------
    always @(*) begin
        branch_cond = 1'b0;
        case (ctrl_branchtype)
            BR_BEQ:  branch_cond = alu_zero;
            BR_BNE:  branch_cond = ~alu_zero;
            BR_BLT:  branch_cond = ($signed(rs1_data) <  $signed(rs2_data));
            BR_BGE:  branch_cond = ($signed(rs1_data) >= $signed(rs2_data));
            BR_BLTU: branch_cond = (rs1_data <  rs2_data);
            BR_BGEU: branch_cond = (rs1_data >= rs2_data);
            default: branch_cond = 1'b0;
        endcase
    end

    assign branch_taken  = ctrl_branch && branch_cond && !ctrl_illegal;
    assign jump_active   = (ctrl_jump || ctrl_jumpreg) && !ctrl_illegal;

    assign branch_target = pc + imm_ext;
    // JALR clears target LSB per RV32I specification; JAL uses PC + imm_ext
    assign jump_target   = ctrl_jumpreg ? {alu_result[31:1], 1'b0} : (pc + imm_ext);

    // ------------------------------------------------------------------------
    // Module 07: 32-bit Byte-Addressable Data Memory
    // ------------------------------------------------------------------------
    data_memory #(
        .DEPTH      (DMEM_DEPTH),
        .ADDR_WIDTH (DMEM_ADDR_WIDTH)
    ) u_dmem (
        .clk           (clk),
        .MemRead       (dm_memread),
        .MemWrite      (dm_memwrite),
        .funct3        (funct3),
        .address       (alu_result),
        .write_data    (rs2_data),
        .read_data     (dmem_read_data),
        .address_valid (dmem_addr_valid)
    );

    // ------------------------------------------------------------------------
    // Result Writeback Multiplexer
    // ------------------------------------------------------------------------
    always @(*) begin
        case (ctrl_resultsrc)
            RES_ALU: writeback_data = alu_result;
            RES_MEM: writeback_data = dmem_read_data;
            RES_PC4: writeback_data = pc_plus4;
            RES_IMM: writeback_data = imm_ext;
            default: writeback_data = 32'h0000_0000;
        endcase
    end

    // ------------------------------------------------------------------------
    // Debug / Verification Observation Outputs
    // ------------------------------------------------------------------------
    assign debug_pc             = pc;
    assign debug_instruction    = instruction;
    assign debug_regwrite       = rf_regwrite;
    assign debug_memwrite       = dm_memwrite;
    assign debug_memread        = dm_memread;
    assign debug_branch_taken   = branch_taken;
    assign debug_illegal_instr  = ctrl_illegal;
    assign debug_alu_result     = alu_result;
    assign debug_writeback_data = writeback_data;

endmodule
