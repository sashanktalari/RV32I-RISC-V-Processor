// ============================================================================
// Testbench:   data_memory_tb
// Project:     RV32I 32-bit RISC-V Processor Design and Functional Verification
// Description: Self-checking testbench for the parameterized, byte-addressable
//              little-endian RV32I Data Memory (rtl/memory/data_memory.v).
//              Uses an independent byte-array reference model (ref_bytes) to
//              verify initialization, LB/LH/LW/LBU/LHU, SB/SH/SW, lane
//              preservation, alignment rejection, boundary protection,
//              anti-aliasing, invalid funct3/RW conflicts, and deterministic
//              randomized load/store sequences.
//
// Waveform:    simulation/data_memory_waveform.vcd
// ============================================================================

`timescale 1ns/1ps

module data_memory_tb;

    // ------------------------------------------------------------------------
    // Configuration (matches default DUT parameters)
    // ------------------------------------------------------------------------
    localparam integer TB_DEPTH      = 256;
    localparam integer TB_ADDR_WIDTH = 8;
    localparam integer TB_BYTES      = TB_DEPTH * 4; // 1024 bytes

    localparam [2:0] F3_LB  = 3'b000;
    localparam [2:0] F3_LH  = 3'b001;
    localparam [2:0] F3_LW  = 3'b010;
    localparam [2:0] F3_LBU = 3'b100;
    localparam [2:0] F3_LHU = 3'b101;

    localparam [2:0] F3_SB  = 3'b000;
    localparam [2:0] F3_SH  = 3'b001;
    localparam [2:0] F3_SW  = 3'b010;

    // ------------------------------------------------------------------------
    // DUT Interface Signals
    // ------------------------------------------------------------------------
    reg         clk;
    reg         MemRead;
    reg         MemWrite;
    reg  [2:0]  funct3;
    reg  [31:0] address;
    reg  [31:0] write_data;
    wire [31:0] read_data;
    wire        address_valid;

    // ------------------------------------------------------------------------
    // Independent Byte-Array Golden Reference Model
    // ------------------------------------------------------------------------
    reg  [7:0]  ref_bytes [0:TB_BYTES-1];
    reg  [31:0] exp_data;
    reg         exp_valid;

    // ------------------------------------------------------------------------
    // Scoreboard Counters & Randomization Variables
    // ------------------------------------------------------------------------
    integer     test_count;
    integer     directed_count;
    integer     random_count;
    integer     pass_count;
    integer     fail_count;
    integer     seed;
    integer     k;
    integer     idx;

    reg  [31:0] rng;
    reg  [31:0] r_addr;
    reg  [31:0] r_data;
    reg  [2:0]  r_f3;
    reg  [9:0]  r_byte_addr;

    // ------------------------------------------------------------------------
    // Instantiate Device Under Test (DUT)
    // ------------------------------------------------------------------------
    data_memory #(
        .DEPTH      (TB_DEPTH),
        .ADDR_WIDTH (TB_ADDR_WIDTH)
    ) dut (
        .clk           (clk),
        .MemRead       (MemRead),
        .MemWrite      (MemWrite),
        .funct3        (funct3),
        .address       (address),
        .write_data    (write_data),
        .read_data     (read_data),
        .address_valid (address_valid)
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
        $dumpfile("simulation/data_memory_waveform.vcd");
        $dumpvars(0, data_memory_tb);
    end

    // ------------------------------------------------------------------------
    // Independent Validation Functions (byte-address & size based)
    // ------------------------------------------------------------------------
    function ref_is_valid_load;
        input [31:0] addr;
        input [2:0]  f3;
        begin
            case (f3)
                F3_LB, F3_LBU: ref_is_valid_load = (addr < TB_BYTES);
                F3_LH, F3_LHU: ref_is_valid_load = (addr[0] == 1'b0) && (addr <= (TB_BYTES - 2));
                F3_LW:         ref_is_valid_load = (addr[1:0] == 2'b00) && (addr <= (TB_BYTES - 4));
                default:       ref_is_valid_load = 1'b0;
            endcase
        end
    endfunction

    function ref_is_valid_store;
        input [31:0] addr;
        input [2:0]  f3;
        begin
            case (f3)
                F3_SB:   ref_is_valid_store = (addr < TB_BYTES);
                F3_SH:   ref_is_valid_store = (addr[0] == 1'b0) && (addr <= (TB_BYTES - 2));
                F3_SW:   ref_is_valid_store = (addr[1:0] == 2'b00) && (addr <= (TB_BYTES - 4));
                default: ref_is_valid_store = 1'b0;
            endcase
        end
    endfunction

    function [31:0] ref_read_word;
        input [31:0] word_base_addr;
        begin
            ref_read_word = {ref_bytes[word_base_addr + 3],
                             ref_bytes[word_base_addr + 2],
                             ref_bytes[word_base_addr + 1],
                             ref_bytes[word_base_addr + 0]};
        end
    endfunction

    // ------------------------------------------------------------------------
    // Unified Transaction Verification Task
    // Drives stimulus on negedge clk, checks combinational outputs, clocks
    // posedge clk for synchronous stores, and updates ref_bytes on valid store.
    // Uses strict case inequality (!==) to catch X/Z states.
    // ------------------------------------------------------------------------
    task exec_and_check;
        input         t_mr;
        input         t_mw;
        input  [2:0]  t_f3;
        input  [31:0] t_addr;
        input  [31:0] t_wdata;
        input         is_random;
        input [319:0] test_name;
        reg           v_load;
        reg           v_store;
        reg  [7:0]    b0;
        reg  [15:0]   h0;
        begin
            v_load  = t_mr && !t_mw && ref_is_valid_load(t_addr, t_f3);
            v_store = t_mw && !t_mr && ref_is_valid_store(t_addr, t_f3);

            exp_valid = v_load || v_store;
            exp_data  = 32'h0000_0000;

            if (v_load) begin
                b0 = ref_bytes[t_addr];
                case (t_f3)
                    F3_LB:   exp_data = {{24{b0[7]}}, b0};
                    F3_LBU:  exp_data = {24'h000000, b0};
                    F3_LH: begin
                        h0 = {ref_bytes[t_addr + 1], ref_bytes[t_addr]};
                        exp_data = {{16{h0[15]}}, h0};
                    end
                    F3_LHU: begin
                        h0 = {ref_bytes[t_addr + 1], ref_bytes[t_addr]};
                        exp_data = {16'h0000, h0};
                    end
                    F3_LW: begin
                        exp_data = {ref_bytes[t_addr + 3],
                                    ref_bytes[t_addr + 2],
                                    ref_bytes[t_addr + 1],
                                    ref_bytes[t_addr]};
                    end
                    default: exp_data = 32'h0000_0000;
                endcase
            end

            @(negedge clk);
            MemRead    = t_mr;
            MemWrite   = t_mw;
            funct3     = t_f3;
            address    = t_addr;
            write_data = t_wdata;
            #1; // Allow combinational outputs to settle

            test_count = test_count + 1;
            if (is_random) random_count   = random_count + 1;
            else           directed_count = directed_count + 1;

            if ((read_data !== exp_data) || (address_valid !== exp_valid)) begin
                fail_count = fail_count + 1;
                $display("[FAIL] %03d | %0s | MR=%b MW=%b f3=%b addr=0x%08h wd=0x%08h | rd=0x%08h (exp 0x%08h) val=%b (exp %b)",
                         test_count, test_name, t_mr, t_mw, t_f3, t_addr, t_wdata,
                         read_data, exp_data, address_valid, exp_valid);
            end else begin
                pass_count = pass_count + 1;
                $display("[PASS] %03d | %0s | MR=%b MW=%b f3=%b addr=0x%08h wd=0x%08h | rd=0x%08h (exp 0x%08h) val=%b (exp %b)",
                         test_count, test_name, t_mr, t_mw, t_f3, t_addr, t_wdata,
                         read_data, exp_data, address_valid, exp_valid);
            end

            // Commit synchronous store edge
            @(posedge clk);
            #1;
            if (v_store) begin
                case (t_f3)
                    F3_SB: begin
                        ref_bytes[t_addr] = t_wdata[7:0];
                    end
                    F3_SH: begin
                        ref_bytes[t_addr]     = t_wdata[7:0];
                        ref_bytes[t_addr + 1] = t_wdata[15:8];
                    end
                    F3_SW: begin
                        ref_bytes[t_addr]     = t_wdata[7:0];
                        ref_bytes[t_addr + 1] = t_wdata[15:8];
                        ref_bytes[t_addr + 2] = t_wdata[23:16];
                        ref_bytes[t_addr + 3] = t_wdata[31:24];
                    end
                    default: ;
                endcase
            end

            // Return bus idle between checks
            @(negedge clk);
            MemRead  = 1'b0;
            MemWrite = 1'b0;
        end
    endtask

    // ------------------------------------------------------------------------
    // Verify Complete Word Against Reference Byte Array (Preservation Check)
    // ------------------------------------------------------------------------
    task check_word_integrity;
        input [31:0]  word_addr;
        input         is_random;
        input [319:0] test_name;
        begin
            exec_and_check(1'b1, 1'b0, F3_LW, word_addr, 32'd0, is_random, test_name);
        end
    endtask

    // ------------------------------------------------------------------------
    // Test Stimulus Execution
    // ------------------------------------------------------------------------
    initial begin
        MemRead        = 1'b0;
        MemWrite       = 1'b0;
        funct3         = 3'b000;
        address        = 32'd0;
        write_data     = 32'd0;
        exp_data       = 32'd0;
        exp_valid      = 1'b0;
        test_count     = 0;
        directed_count = 0;
        random_count   = 0;
        pass_count     = 0;
        fail_count     = 0;
        seed           = 32'h2026_1226;

        for (idx = 0; idx < TB_BYTES; idx = idx + 1) begin
            ref_bytes[idx] = 8'h00;
        end
        #1; // Allow DUT initial zero-fill

        $display("================================================================================");
        $display("  RV32I 32-bit Data Memory Self-Checking Verification Suite");
        $display("================================================================================");

        // --------------------------------------------------------------------
        // A. Initialization Tests (10 checks)
        // --------------------------------------------------------------------
        check_word_integrity(32'h0000_0000, 0, "Init LW @ 0x000 = 0");
        check_word_integrity(32'h0000_0004, 0, "Init LW @ 0x004 = 0");
        check_word_integrity(32'h0000_0100, 0, "Init LW @ 0x100 = 0");
        check_word_integrity(32'h0000_03FC, 0, "Init LW @ 0x3FC = 0");
        exec_and_check(1'b1, 1'b0, F3_LB,  32'h0000_0000, 32'd0, 0, "Init LB @ 0x000 = 0");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_03FF, 32'd0, 0, "Init LBU @ 0x3FF = 0");
        exec_and_check(1'b1, 1'b0, F3_LH,  32'h0000_0002, 32'd0, 0, "Init LH @ 0x002 = 0");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_03FE, 32'd0, 0, "Init LHU @ 0x3FE = 0");
        exec_and_check(1'b1, 1'b0, F3_LB,  32'h0000_0201, 32'd0, 0, "Init LB @ 0x201 = 0");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_0200, 32'd0, 0, "Init LHU @ 0x200 = 0");

        // --------------------------------------------------------------------
        // B. Store Tests (SW, SB all 4 lanes, SH both alignments) + Preservation
        // --------------------------------------------------------------------
        // SW + little-endian byte readback at 0x000
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0000, 32'h1122_3344, 0, "SW 0x11223344 @ 0x000");
        check_word_integrity(32'h0000_0000, 0, "LW readback @ 0x000");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_0000, 32'd0, 0, "LE byte0 == 0x44");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_0001, 32'd0, 0, "LE byte1 == 0x33");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_0002, 32'd0, 0, "LE byte2 == 0x22");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_0003, 32'd0, 0, "LE byte3 == 0x11");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_0000, 32'd0, 0, "LE half0 == 0x3344");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_0002, 32'd0, 0, "LE half1 == 0x1122");

        // SB across all 4 byte lanes at 0x004 (checking preservation each step)
        exec_and_check(1'b0, 1'b1, F3_SB, 32'h0000_0004, 32'hFFFF_FFAA, 0, "SB lane0 0xAA @ 0x004");
        check_word_integrity(32'h0000_0004, 0, "Verify word after SB lane0");
        exec_and_check(1'b0, 1'b1, F3_SB, 32'h0000_0005, 32'h0000_00BB, 0, "SB lane1 0xBB @ 0x005");
        check_word_integrity(32'h0000_0004, 0, "Verify word after SB lane1");
        exec_and_check(1'b0, 1'b1, F3_SB, 32'h0000_0006, 32'h1234_56CC, 0, "SB lane2 0xCC @ 0x006");
        check_word_integrity(32'h0000_0004, 0, "Verify word after SB lane2");
        exec_and_check(1'b0, 1'b1, F3_SB, 32'h0000_0007, 32'hDEAD_BEDD, 0, "SB lane3 0xDD @ 0x007");
        check_word_integrity(32'h0000_0004, 0, "Verify word after SB lane3");

        // SH at both halfword alignments at 0x008 (checking preservation)
        exec_and_check(1'b0, 1'b1, F3_SH, 32'h0000_0008, 32'hFFFF_1234, 0, "SH low half 0x1234 @ 0x008");
        check_word_integrity(32'h0000_0008, 0, "Verify word after SH low");
        exec_and_check(1'b0, 1'b1, F3_SH, 32'h0000_000A, 32'h0000_ABCD, 0, "SH high half 0xABCD @ 0x00A");
        check_word_integrity(32'h0000_0008, 0, "Verify word after SH high");
        exec_and_check(1'b0, 1'b1, F3_SH, 32'h0000_0008, 32'h0000_5678, 0, "SH overwrite low @ 0x008");
        check_word_integrity(32'h0000_0008, 0, "High half preserved after SH");

        // Verify neighboring words untouched
        check_word_integrity(32'h0000_0000, 0, "Word 0x000 preserved");
        check_word_integrity(32'h0000_000C, 0, "Word 0x00C still 0");

        // --------------------------------------------------------------------
        // C. Load Sign Extension & Zero Extension Tests (16 checks)
        // --------------------------------------------------------------------
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0010, 32'hFF80_7F00, 0, "SW sign/zero byte pattern");
        exec_and_check(1'b1, 1'b0, F3_LB,  32'h0000_0010, 32'd0, 0, "LB zero (0x00)");
        exec_and_check(1'b1, 1'b0, F3_LB,  32'h0000_0011, 32'd0, 0, "LB pos (0x7F -> +127)");
        exec_and_check(1'b1, 1'b0, F3_LB,  32'h0000_0012, 32'd0, 0, "LB neg (0x80 -> -128)");
        exec_and_check(1'b1, 1'b0, F3_LB,  32'h0000_0013, 32'd0, 0, "LB neg (0xFF -> -1)");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_0010, 32'd0, 0, "LBU 0x00");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_0011, 32'd0, 0, "LBU 0x7F");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_0012, 32'd0, 0, "LBU 0x80 zero-ext");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_0013, 32'd0, 0, "LBU 0xFF zero-ext");

        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0014, 32'h8000_7FFF, 0, "SW halfword pattern");
        exec_and_check(1'b1, 1'b0, F3_LH,  32'h0000_0014, 32'd0, 0, "LH pos (0x7FFF)");
        exec_and_check(1'b1, 1'b0, F3_LH,  32'h0000_0016, 32'd0, 0, "LH neg (0x8000)");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_0014, 32'd0, 0, "LHU 0x7FFF");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_0016, 32'd0, 0, "LHU 0x8000 zero-ext");

        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0018, 32'hDEAD_BEEF, 0, "SW 0xDEADBEEF @ 0x018");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_0018, 32'd0, 0, "LW 0xDEADBEEF @ 0x018");

        // --------------------------------------------------------------------
        // D. Misalignment Rejection Tests (18 checks)
        // --------------------------------------------------------------------
        exec_and_check(1'b1, 1'b0, F3_LH,  32'h0000_0001, 32'd0, 0, "Misaligned LH @ 0x001");
        exec_and_check(1'b1, 1'b0, F3_LH,  32'h0000_0003, 32'd0, 0, "Misaligned LH @ 0x003");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_0005, 32'd0, 0, "Misaligned LHU @ 0x005");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_03FF, 32'd0, 0, "Misaligned LHU @ 0x3FF");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_0001, 32'd0, 0, "Misaligned LW @ 0x001");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_0002, 32'd0, 0, "Misaligned LW @ 0x002");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_0003, 32'd0, 0, "Misaligned LW @ 0x003");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_03FD, 32'd0, 0, "Misaligned LW @ 0x3FD");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_03FE, 32'd0, 0, "Misaligned LW @ 0x3FE");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_03FF, 32'd0, 0, "Misaligned LW @ 0x3FF");

        exec_and_check(1'b0, 1'b1, F3_SH,  32'h0000_0001, 32'h0000_BEEF, 0, "Misaligned SH @ 0x001");
        exec_and_check(1'b0, 1'b1, F3_SH,  32'h0000_0003, 32'h0000_CAFE, 0, "Misaligned SH @ 0x003");
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0001, 32'hBAD0_0001, 0, "Misaligned SW @ 0x001");
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0002, 32'hBAD0_0002, 0, "Misaligned SW @ 0x002");
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0003, 32'hBAD0_0003, 0, "Misaligned SW @ 0x003");
        check_word_integrity(32'h0000_0000, 0, "Misaligned stores left 0x000 intact");
        check_word_integrity(32'h0000_0004, 0, "Misaligned stores left 0x004 intact");
        check_word_integrity(32'h0000_03FC, 0, "Misaligned stores left 0x3FC intact");

        // --------------------------------------------------------------------
        // E. Boundary & Anti-Aliasing Tests (20 checks)
        // --------------------------------------------------------------------
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_03FC, 32'h1357_2468, 0, "Last valid SW @ 0x3FC");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_03FC, 32'd0,         0, "Last valid LW @ 0x3FC");
        exec_and_check(1'b0, 1'b1, F3_SH,  32'h0000_03FE, 32'h0000_9ABC, 0, "Last valid SH @ 0x3FE");
        exec_and_check(1'b1, 1'b0, F3_LH,  32'h0000_03FE, 32'd0,         0, "Last valid LH @ 0x3FE");
        exec_and_check(1'b1, 1'b0, F3_LHU, 32'h0000_03FE, 32'd0,         0, "Last valid LHU @ 0x3FE");
        exec_and_check(1'b0, 1'b1, F3_SB,  32'h0000_03FF, 32'h0000_00FE, 0, "Last valid SB @ 0x3FF");
        exec_and_check(1'b1, 1'b0, F3_LB,  32'h0000_03FF, 32'd0,         0, "Last valid LB @ 0x3FF");
        exec_and_check(1'b1, 1'b0, F3_LBU, 32'h0000_03FF, 32'd0,         0, "Last valid LBU @ 0x3FF");
        check_word_integrity(32'h0000_03FC, 0, "Boundary word 0x3FC updated ok");

        // Boundary crossing & OOR & anti-aliasing
        exec_and_check(1'b0, 1'b1, F3_SH,  32'h0000_03FF, 32'h0000_DEAD, 0, "SH crosses boundary @ 0x3FF");
        exec_and_check(1'b1, 1'b0, F3_LH,  32'h0000_03FF, 32'd0,         0, "LH crosses boundary @ 0x3FF");
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0400, 32'hDEAD_BEEF, 0, "OOR SW @ 0x400 rejected");
        exec_and_check(1'b1, 1'b0, F3_LW,  32'h0000_0400, 32'd0,         0, "OOR LW @ 0x400 rejected");
        exec_and_check(1'b0, 1'b1, F3_SB,  32'h0000_0400, 32'h0000_0077, 0, "OOR SB @ 0x400 rejected");
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0000_0800, 32'hBAD1_BAD1, 0, "Alias probe SW @ 0x800");
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h0001_0000, 32'hBAD2_BAD2, 0, "High addr SW @ 0x10000");
        exec_and_check(1'b0, 1'b1, F3_SW,  32'h8000_0000, 32'hBAD3_BAD3, 0, "High addr SW @ 0x80000000");
        exec_and_check(1'b0, 1'b1, F3_SW,  32'hFFFF_FFFC, 32'hBAD4_BAD4, 0, "Near-max SW @ 0xFFFFFFFC");
        exec_and_check(1'b1, 1'b0, F3_LB,  32'hFFFF_FFFF, 32'd0,         0, "Max addr LB @ 0xFFFFFFFF");
        check_word_integrity(32'h0000_0000, 0, "No alias corruption @ 0x000");

        // --------------------------------------------------------------------
        // F. Invalid funct3, Simultaneous R+W, and Idle Requests (16 checks)
        // --------------------------------------------------------------------
        exec_and_check(1'b1, 1'b0, 3'b011, 32'h0000_0000, 32'd0, 0, "Invalid load funct3=011");
        exec_and_check(1'b1, 1'b0, 3'b110, 32'h0000_0000, 32'd0, 0, "Invalid load funct3=110");
        exec_and_check(1'b1, 1'b0, 3'b111, 32'h0000_0000, 32'd0, 0, "Invalid load funct3=111");

        exec_and_check(1'b0, 1'b1, 3'b011, 32'h0000_0000, 32'hBAD0_0000, 0, "Invalid store funct3=011");
        exec_and_check(1'b0, 1'b1, 3'b100, 32'h0000_0000, 32'hBAD0_0000, 0, "Invalid store funct3=100");
        exec_and_check(1'b0, 1'b1, 3'b101, 32'h0000_0000, 32'hBAD0_0000, 0, "Invalid store funct3=101");
        exec_and_check(1'b0, 1'b1, 3'b110, 32'h0000_0000, 32'hBAD0_0000, 0, "Invalid store funct3=110");
        exec_and_check(1'b0, 1'b1, 3'b111, 32'h0000_0000, 32'hBAD0_0000, 0, "Invalid store funct3=111");

        // Simultaneous MemRead and MemWrite must be rejected with no store
        exec_and_check(1'b1, 1'b1, F3_SB,  32'h0000_0000, 32'h0000_00FF, 0, "Simul MR+MW SB rejected");
        exec_and_check(1'b1, 1'b1, F3_SH,  32'h0000_0000, 32'h0000_FFFF, 0, "Simul MR+MW SH rejected");
        exec_and_check(1'b1, 1'b1, F3_SW,  32'h0000_0000, 32'hFFFF_FFFF, 0, "Simul MR+MW SW rejected");
        check_word_integrity(32'h0000_0000, 0, "Invalid/conflict left 0x000 ok");

        // Idle requests
        exec_and_check(1'b0, 1'b0, F3_LW,  32'h0000_0000, 32'd0, 0, "Idle request @ valid 0x000");
        exec_and_check(1'b0, 1'b0, F3_SW,  32'h0000_0000, 32'h9999_9999, 0, "Idle with write_data @ 0x000");
        exec_and_check(1'b0, 1'b0, F3_LW,  32'h0000_0400, 32'd0, 0, "Idle request @ invalid 0x400");
        check_word_integrity(32'h0000_0000, 0, "Idle write_data ignored @ 0x000");

        // --------------------------------------------------------------------
        // G. Deterministic Randomized Verification (80 operations + 10 readbacks)
        // --------------------------------------------------------------------
        for (k = 0; k < 80; k = k + 1) begin
            rng         = $random(seed);
            r_data      = $random(seed);
            r_byte_addr = rng[9:0];

            case (rng[13:12])
                2'b00: begin
                    // Valid-range store (SB/SH/SW)
                    r_addr = {22'd0, r_byte_addr};
                    case (rng[15:14])
                        2'b00:   r_f3 = F3_SB;
                        2'b01:   r_f3 = F3_SH;
                        2'b10:   r_f3 = F3_SW;
                        default: r_f3 = F3_SW;
                    endcase
                    exec_and_check(1'b0, 1'b1, r_f3, r_addr, r_data, 1, "RAND store op");
                end

                2'b01: begin
                    // Valid-range load (LB/LH/LW/LBU/LHU)
                    r_addr = {22'd0, r_byte_addr};
                    case (rng[16:14])
                        3'b000:  r_f3 = F3_LB;
                        3'b001:  r_f3 = F3_LH;
                        3'b010:  r_f3 = F3_LW;
                        3'b011:  r_f3 = F3_LBU;
                        3'b100:  r_f3 = F3_LHU;
                        3'b101:  r_f3 = F3_LW;
                        3'b110:  r_f3 = F3_LB;
                        default: r_f3 = F3_LHU;
                    endcase
                    exec_and_check(1'b1, 1'b0, r_f3, r_addr, 32'd0, 1, "RAND load op");
                end

                2'b10: begin
                    // Aligned valid-range store/load (higher hit rate on word/halfword)
                    r_addr = {22'd0, r_byte_addr[9:2], 2'b00};
                    r_f3   = rng[14] ? F3_SW : F3_LW;
                    exec_and_check(!rng[14], rng[14], r_f3, r_addr, r_data, 1, "RAND aligned SW/LW");
                end

                default: begin
                    // Stress invalid/OOR/conflict/arbitrary funct3/high addresses
                    r_addr = $random(seed);
                    r_f3   = rng[16:14];
                    exec_and_check(rng[17], rng[18], r_f3, r_addr, r_data, 1, "RAND stress invalid/OOR");
                end
            endcase
        end

        // Final integrity readback of 10 sampled word addresses
        check_word_integrity(32'h0000_0000, 1, "Final check word 0x000");
        check_word_integrity(32'h0000_0004, 1, "Final check word 0x004");
        check_word_integrity(32'h0000_0008, 1, "Final check word 0x008");
        check_word_integrity(32'h0000_0010, 1, "Final check word 0x010");
        check_word_integrity(32'h0000_0018, 1, "Final check word 0x018");
        check_word_integrity(32'h0000_0100, 1, "Final check word 0x100");
        check_word_integrity(32'h0000_0200, 1, "Final check word 0x200");
        check_word_integrity(32'h0000_0300, 1, "Final check word 0x300");
        check_word_integrity(32'h0000_03F8, 1, "Final check word 0x3F8");
        check_word_integrity(32'h0000_03FC, 1, "Final check word 0x3FC");

        // --------------------------------------------------------------------
        // Verification Summary
        // --------------------------------------------------------------------
        $display("================================================================================");
        $display("  VERIFICATION SUMMARY");
        $display("  Directed Tests : %0d", directed_count);
        $display("  Random Tests   : %0d", random_count);
        $display("  Total Checks   : %0d", test_count);
        $display("  Passed         : %0d", pass_count);
        $display("  Failed         : %0d", fail_count);
        if (fail_count == 0) begin
            $display("  Status         : ALL TESTS PASSED");
        end else begin
            $display("  Status         : VERIFICATION FAILED");
        end
        $display("================================================================================");

        if (fail_count != 0) begin
            $fatal(1, "DATA MEMORY VERIFICATION FAILED (%0d failures)", fail_count);
        end

        $finish;
    end

endmodule
