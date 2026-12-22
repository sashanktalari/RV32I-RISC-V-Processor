// ============================================================================
// Module:      control_unit
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Combinational RV32I main instruction decoder / control unit.
//              Decodes R-type, I-type ALU, Load, Store, Conditional Branch,
//              JAL, JALR, LUI, and AUIPC instructions (37 instructions total).
//              Flags unsupported/invalid encodings via IllegalInstr while
//              keeping all architectural side-effect signals deasserted.
//
// Encodings:   ALUControl matches rtl/core/alu.v (Module 01)
//              ImmSrc     matches rtl/core/immediate_generator.v (Module 03)
// Standards:   Synthesizable Verilog-2001 (compatible with Icarus Verilog
//              -g2005 / -g2012, Vivado, Quartus, Yosys).
// ============================================================================

`timescale 1ns/1ps

module control_unit (
    input  wire [31:0] instruction,  // 32-bit RV32I instruction word

    output reg         RegWrite,     // Register-file write enable
    output reg         MemRead,      // Data-memory read enable
    output reg         MemWrite,     // Data-memory write enable
    output reg         ALUSrc,       // 0 = rs2, 1 = immediate

    output reg         Branch,       // Conditional branch instruction
    output reg         Jump,         // Unconditional jump (JAL)
    output reg         JumpReg,      // Register-indirect jump (JALR)

    output reg  [1:0]  ResultSrc,    // 00=ALU, 01=Mem, 10=PC+4, 11=Imm (LUI)
    output reg  [2:0]  ImmSrc,       // Immediate format selector (Module 03)
    output reg  [3:0]  ALUControl,   // ALU operation selector (Module 01)

    output reg  [2:0]  BranchType,   // Branch funct3 field
    output reg         IllegalInstr  // Asserted for unsupported/invalid encoding
);

    // ------------------------------------------------------------------------
    // RV32I Opcodes
    // ------------------------------------------------------------------------
    localparam [6:0] OP_RTYPE  = 7'b0110011; // ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND
    localparam [6:0] OP_ITYPE  = 7'b0010011; // ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI
    localparam [6:0] OP_LOAD   = 7'b0000011; // LB, LH, LW, LBU, LHU
    localparam [6:0] OP_STORE  = 7'b0100011; // SB, SH, SW
    localparam [6:0] OP_BRANCH = 7'b1100011; // BEQ, BNE, BLT, BGE, BLTU, BGEU
    localparam [6:0] OP_JAL    = 7'b1101111; // JAL
    localparam [6:0] OP_JALR   = 7'b1100111; // JALR
    localparam [6:0] OP_LUI    = 7'b0110111; // LUI
    localparam [6:0] OP_AUIPC  = 7'b0010111; // AUIPC

    // ------------------------------------------------------------------------
    // ResultSrc Encodings
    // ------------------------------------------------------------------------
    localparam [1:0] RES_ALU = 2'b00; // Write back ALU result
    localparam [1:0] RES_MEM = 2'b01; // Write back data memory read data
    localparam [1:0] RES_PC4 = 2'b10; // Write back PC + 4 (JAL / JALR)
    localparam [1:0] RES_IMM = 2'b11; // Write back immediate (LUI)

    // ------------------------------------------------------------------------
    // ImmSrc Encodings (matches Module 03: rtl/core/immediate_generator.v)
    // ------------------------------------------------------------------------
    localparam [2:0] IMM_I = 3'b000;
    localparam [2:0] IMM_S = 3'b001;
    localparam [2:0] IMM_B = 3'b010;
    localparam [2:0] IMM_U = 3'b011;
    localparam [2:0] IMM_J = 3'b100;

    // ------------------------------------------------------------------------
    // ALUControl Encodings (matches Module 01: rtl/core/alu.v)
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
    // Instruction Field Extraction
    // ------------------------------------------------------------------------
    wire [6:0] opcode;
    wire [2:0] funct3;
    wire [6:0] funct7;

    assign opcode = instruction[6:0];
    assign funct3 = instruction[14:12];
    assign funct7 = instruction[31:25];

    // ------------------------------------------------------------------------
    // Combinational Instruction Decoder
    // Fail-safe defaults keep all side effects deasserted and IllegalInstr=1
    // until a valid RV32I instruction encoding explicitly matches.
    // Pre-assigning every output prevents inferred latches.
    // ------------------------------------------------------------------------
    always @(*) begin
        RegWrite     = 1'b0;
        MemRead      = 1'b0;
        MemWrite     = 1'b0;
        ALUSrc       = 1'b0;
        Branch       = 1'b0;
        Jump         = 1'b0;
        JumpReg      = 1'b0;
        ResultSrc    = RES_ALU;
        ImmSrc       = IMM_I;
        ALUControl   = ALU_ADD;
        BranchType   = 3'b000;
        IllegalInstr = 1'b1;

        case (opcode)
            // ----------------------------------------------------------------
            // R-type Arithmetic / Logic (0110011)
            // ----------------------------------------------------------------
            OP_RTYPE: begin
                case (funct3)
                    3'b000: begin
                        if (funct7 == 7'b0000000) begin
                            // ADD
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_ADD;
                            IllegalInstr = 1'b0;
                        end else if (funct7 == 7'b0100000) begin
                            // SUB
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_SUB;
                            IllegalInstr = 1'b0;
                        end
                    end

                    3'b001: begin
                        if (funct7 == 7'b0000000) begin
                            // SLL
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_SLL;
                            IllegalInstr = 1'b0;
                        end
                    end

                    3'b010: begin
                        if (funct7 == 7'b0000000) begin
                            // SLT
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_SLT;
                            IllegalInstr = 1'b0;
                        end
                    end

                    3'b011: begin
                        if (funct7 == 7'b0000000) begin
                            // SLTU
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_SLTU;
                            IllegalInstr = 1'b0;
                        end
                    end

                    3'b100: begin
                        if (funct7 == 7'b0000000) begin
                            // XOR
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_XOR;
                            IllegalInstr = 1'b0;
                        end
                    end

                    3'b101: begin
                        if (funct7 == 7'b0000000) begin
                            // SRL
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_SRL;
                            IllegalInstr = 1'b0;
                        end else if (funct7 == 7'b0100000) begin
                            // SRA
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_SRA;
                            IllegalInstr = 1'b0;
                        end
                    end

                    3'b110: begin
                        if (funct7 == 7'b0000000) begin
                            // OR
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_OR;
                            IllegalInstr = 1'b0;
                        end
                    end

                    3'b111: begin
                        if (funct7 == 7'b0000000) begin
                            // AND
                            RegWrite     = 1'b1;
                            ALUControl   = ALU_AND;
                            IllegalInstr = 1'b0;
                        end
                    end

                    default: begin
                        IllegalInstr = 1'b1;
                    end
                endcase
            end

            // ----------------------------------------------------------------
            // I-type Arithmetic / Logic / Shifts (0010011)
            // ----------------------------------------------------------------
            OP_ITYPE: begin
                case (funct3)
                    3'b000: begin // ADDI
                        RegWrite     = 1'b1;
                        ALUSrc       = 1'b1;
                        ImmSrc       = IMM_I;
                        ResultSrc    = RES_ALU;
                        ALUControl   = ALU_ADD;
                        IllegalInstr = 1'b0;
                    end

                    3'b010: begin // SLTI
                        RegWrite     = 1'b1;
                        ALUSrc       = 1'b1;
                        ImmSrc       = IMM_I;
                        ResultSrc    = RES_ALU;
                        ALUControl   = ALU_SLT;
                        IllegalInstr = 1'b0;
                    end

                    3'b011: begin // SLTIU
                        RegWrite     = 1'b1;
                        ALUSrc       = 1'b1;
                        ImmSrc       = IMM_I;
                        ResultSrc    = RES_ALU;
                        ALUControl   = ALU_SLTU;
                        IllegalInstr = 1'b0;
                    end

                    3'b100: begin // XORI
                        RegWrite     = 1'b1;
                        ALUSrc       = 1'b1;
                        ImmSrc       = IMM_I;
                        ResultSrc    = RES_ALU;
                        ALUControl   = ALU_XOR;
                        IllegalInstr = 1'b0;
                    end

                    3'b110: begin // ORI
                        RegWrite     = 1'b1;
                        ALUSrc       = 1'b1;
                        ImmSrc       = IMM_I;
                        ResultSrc    = RES_ALU;
                        ALUControl   = ALU_OR;
                        IllegalInstr = 1'b0;
                    end

                    3'b111: begin // ANDI
                        RegWrite     = 1'b1;
                        ALUSrc       = 1'b1;
                        ImmSrc       = IMM_I;
                        ResultSrc    = RES_ALU;
                        ALUControl   = ALU_AND;
                        IllegalInstr = 1'b0;
                    end

                    3'b001: begin // SLLI (requires instruction[31:25] == 7'b0000000)
                        if (funct7 == 7'b0000000) begin
                            RegWrite     = 1'b1;
                            ALUSrc       = 1'b1;
                            ImmSrc       = IMM_I;
                            ResultSrc    = RES_ALU;
                            ALUControl   = ALU_SLL;
                            IllegalInstr = 1'b0;
                        end
                    end

                    3'b101: begin // SRLI / SRAI
                        if (funct7 == 7'b0000000) begin
                            RegWrite     = 1'b1;
                            ALUSrc       = 1'b1;
                            ImmSrc       = IMM_I;
                            ResultSrc    = RES_ALU;
                            ALUControl   = ALU_SRL;
                            IllegalInstr = 1'b0;
                        end else if (funct7 == 7'b0100000) begin
                            RegWrite     = 1'b1;
                            ALUSrc       = 1'b1;
                            ImmSrc       = IMM_I;
                            ResultSrc    = RES_ALU;
                            ALUControl   = ALU_SRA;
                            IllegalInstr = 1'b0;
                        end
                    end

                    default: begin
                        IllegalInstr = 1'b1;
                    end
                endcase
            end

            // ----------------------------------------------------------------
            // Load Instructions (0000011): LB, LH, LW, LBU, LHU
            // ----------------------------------------------------------------
            OP_LOAD: begin
                case (funct3)
                    3'b000, // LB
                    3'b001, // LH
                    3'b010, // LW
                    3'b100, // LBU
                    3'b101: // LHU
                    begin
                        RegWrite     = 1'b1;
                        MemRead      = 1'b1;
                        MemWrite     = 1'b0;
                        ALUSrc       = 1'b1;
                        ImmSrc       = IMM_I;
                        ALUControl   = ALU_ADD;
                        ResultSrc    = RES_MEM;
                        IllegalInstr = 1'b0;
                    end

                    default: begin
                        IllegalInstr = 1'b1;
                    end
                endcase
            end

            // ----------------------------------------------------------------
            // Store Instructions (0100011): SB, SH, SW
            // ----------------------------------------------------------------
            OP_STORE: begin
                case (funct3)
                    3'b000, // SB
                    3'b001, // SH
                    3'b010: // SW
                    begin
                        RegWrite     = 1'b0;
                        MemRead      = 1'b0;
                        MemWrite     = 1'b1;
                        ALUSrc       = 1'b1;
                        ImmSrc       = IMM_S;
                        ALUControl   = ALU_ADD;
                        IllegalInstr = 1'b0;
                    end

                    default: begin
                        IllegalInstr = 1'b1;
                    end
                endcase
            end

            // ----------------------------------------------------------------
            // Conditional Branch Instructions (1100011):
            // BEQ, BNE, BLT, BGE, BLTU, BGEU
            // ----------------------------------------------------------------
            OP_BRANCH: begin
                case (funct3)
                    3'b000, // BEQ
                    3'b001, // BNE
                    3'b100, // BLT
                    3'b101, // BGE
                    3'b110, // BLTU
                    3'b111: // BGEU
                    begin
                        RegWrite     = 1'b0;
                        MemRead      = 1'b0;
                        MemWrite     = 1'b0;
                        Branch       = 1'b1;
                        ImmSrc       = IMM_B;
                        ALUSrc       = 1'b0;
                        ALUControl   = ALU_SUB;
                        BranchType   = funct3;
                        IllegalInstr = 1'b0;
                    end

                    default: begin
                        IllegalInstr = 1'b1;
                    end
                endcase
            end

            // ----------------------------------------------------------------
            // JAL (1101111)
            // ----------------------------------------------------------------
            OP_JAL: begin
                RegWrite     = 1'b1;
                Jump         = 1'b1;
                ImmSrc       = IMM_J;
                ResultSrc    = RES_PC4;
                IllegalInstr = 1'b0;
            end

            // ----------------------------------------------------------------
            // JALR (1100111) — only funct3 == 3'b000 is legal
            // ----------------------------------------------------------------
            OP_JALR: begin
                if (funct3 == 3'b000) begin
                    RegWrite     = 1'b1;
                    JumpReg      = 1'b1;
                    ImmSrc       = IMM_I;
                    ALUSrc       = 1'b1;
                    ALUControl   = ALU_ADD;
                    ResultSrc    = RES_PC4;
                    IllegalInstr = 1'b0;
                end
            end

            // ----------------------------------------------------------------
            // LUI (0110111)
            // ----------------------------------------------------------------
            OP_LUI: begin
                RegWrite     = 1'b1;
                ImmSrc       = IMM_U;
                ResultSrc    = RES_IMM;
                IllegalInstr = 1'b0;
            end

            // ----------------------------------------------------------------
            // AUIPC (0010111) — datapath supplies PC as ALU operand A
            // ----------------------------------------------------------------
            OP_AUIPC: begin
                RegWrite     = 1'b1;
                ImmSrc       = IMM_U;
                ALUSrc       = 1'b1;
                ALUControl   = ALU_ADD;
                ResultSrc    = RES_ALU;
                IllegalInstr = 1'b0;
            end

            // ----------------------------------------------------------------
            // Unsupported Opcode — fail-safe illegal defaults remain active
            // ----------------------------------------------------------------
            default: begin
                IllegalInstr = 1'b1;
            end
        endcase
    end

endmodule
