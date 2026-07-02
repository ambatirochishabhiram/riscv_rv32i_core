`timescale 1ns/1ps
//==========================================================================
// rv_core.v -- 5-stage pipelined RV32I core (IF, ID, EX, MEM, WB)
//
//  * Full data forwarding (EX/MEM, MEM/WB -> EX)
//  * Load-use hazard interlock (1-cycle stall)
//  * Branches/jumps resolved in EX; IF/ID + ID/EX flushed on taken
//  * Harvard-style external memory interfaces (instr + data)
//  * Synthesizable Verilog-2001
//
//  Memory interfaces are simple synchronous-read style:
//     - instruction memory: provide instr at imem_rdata for imem_addr
//       (combinational/async read assumed from external memory model)
//     - data memory: synchronous, 1-cycle; here MEM stage drives address
//       and read data is captured into MEM/WB the following edge.
//  To keep timing simple & deterministic for the bundled testbench, both
//  memories are modelled as asynchronous-read in rv_mem.v.
//==========================================================================
`include "rv32i_defs.vh"

module rv_core #(
    parameter XLEN       = 32,
    parameter RESET_PC   = 32'h0000_0000
)(
    input  wire             clk,
    input  wire             rst_n,

    // Instruction memory (async read)
    output wire [XLEN-1:0]  imem_addr,
    input  wire [31:0]      imem_rdata,

    // Data memory (async read, sync write)
    output wire [XLEN-1:0]  dmem_addr,
    output wire             dmem_we,
    output wire [3:0]       dmem_be,     // byte enables
    output wire [XLEN-1:0]  dmem_wdata,
    input  wire [XLEN-1:0]  dmem_rdata,

    // debug: retired register-write bus
    output wire             dbg_rf_we,
    output wire [4:0]       dbg_rf_wa,
    output wire [XLEN-1:0]  dbg_rf_wd
);

    //======================================================================
    // IF stage
    //======================================================================
    reg  [XLEN-1:0] pc;
    wire [XLEN-1:0] pc_plus4 = pc + 32'd4;

    // control feedback from EX (branch/jump)
    wire            pc_redirect;
    wire [XLEN-1:0] pc_target;

    // hazard
    wire            stall;        // load-use -> freeze PC and IF/ID
    wire            flush;        // taken branch/jump -> kill IF/ID & ID/EX

    assign imem_addr = pc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            pc <= RESET_PC;
        else if (pc_redirect)
            pc <= pc_target;
        else if (!stall)
            pc <= pc_plus4;
    end

    //======================================================================
    // IF/ID pipeline register
    //======================================================================
    reg [XLEN-1:0] ifid_pc;
    reg [31:0]     ifid_instr;
    reg            ifid_valid;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ifid_pc    <= 32'b0;
            ifid_instr <= 32'h0000_0013; // NOP (addi x0,x0,0)
            ifid_valid <= 1'b0;
        end else if (flush) begin
            ifid_instr <= 32'h0000_0013;
            ifid_valid <= 1'b0;
        end else if (!stall) begin
            ifid_pc    <= pc;
            ifid_instr <= imem_rdata;
            ifid_valid <= 1'b1;
        end
        // if stall: hold
    end

    //======================================================================
    // ID stage
    //======================================================================
    wire [31:0] id_instr = ifid_instr;
    wire [4:0]  id_rs1   = id_instr[19:15];
    wire [4:0]  id_rs2   = id_instr[24:20];
    wire [4:0]  id_rd    = id_instr[11:7];
    wire [2:0]  id_funct3= id_instr[14:12];

    wire [XLEN-1:0] id_rdata1, id_rdata2;
    wire [XLEN-1:0] id_imm;

    // control
    wire        c_reg_write, c_mem_read, c_mem_write, c_alu_src_b;
    wire [1:0]  c_wb_sel, c_alu_src_a;
    wire [3:0]  c_alu_op;
    wire        c_is_branch, c_is_jal, c_is_jalr, c_illegal;

    // WB writeback signals (declared early; assigned in WB section)
    wire            wb_we;
    wire [4:0]      wb_wa;
    wire [XLEN-1:0] wb_wd;

    rv_regfile #(.XLEN(XLEN)) u_rf (
        .clk(clk),
        .ra1(id_rs1), .ra2(id_rs2),
        .rd1(id_rdata1), .rd2(id_rdata2),
        .we (wb_we), .wa(wb_wa), .wd(wb_wd)
    );

    rv_imm_gen u_imm (.instr(id_instr), .imm(id_imm));

    rv_control u_ctrl (
        .instr     (id_instr),
        .reg_write (c_reg_write),
        .wb_sel    (c_wb_sel),
        .mem_read  (c_mem_read),
        .mem_write (c_mem_write),
        .alu_src_b (c_alu_src_b),
        .alu_src_a (c_alu_src_a),
        .alu_op    (c_alu_op),
        .is_branch (c_is_branch),
        .is_jal    (c_is_jal),
        .is_jalr   (c_is_jalr),
        .illegal   (c_illegal)
    );

    // Bubble injection: on stall or flush, force a NOP into ID/EX
    wire kill_id = stall | flush | ~ifid_valid;

    //======================================================================
    // ID/EX pipeline register
    //======================================================================
    reg [XLEN-1:0] idex_pc;
    reg [XLEN-1:0] idex_rdata1, idex_rdata2, idex_imm;
    reg [4:0]      idex_rs1, idex_rs2, idex_rd;
    reg [2:0]      idex_funct3;
    reg            idex_reg_write, idex_mem_read, idex_mem_write, idex_alu_src_b;
    reg [1:0]      idex_wb_sel, idex_alu_src_a;
    reg [3:0]      idex_alu_op;
    reg            idex_is_branch, idex_is_jal, idex_is_jalr;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // asynchronous reset
            idex_pc        <= 32'b0;
            idex_rdata1    <= 32'b0;
            idex_rdata2    <= 32'b0;
            idex_imm       <= 32'b0;
            idex_rs1       <= 5'b0;
            idex_rs2       <= 5'b0;
            idex_rd        <= 5'b0;
            idex_funct3    <= 3'b0;
            idex_reg_write <= 1'b0;
            idex_mem_read  <= 1'b0;
            idex_mem_write <= 1'b0;
            idex_alu_src_b <= 1'b0;
            idex_wb_sel    <= `WB_ALU;
            idex_alu_src_a <= `ALUA_RS1;
            idex_alu_op    <= `ALU_ADD;
            idex_is_branch <= 1'b0;
            idex_is_jal    <= 1'b0;
            idex_is_jalr   <= 1'b0;
        end else if (kill_id) begin
            // synchronous bubble (stall / flush / invalid IF): inject NOP.
            // Datapath values are don't-care; only control must be inert.
            idex_pc        <= 32'b0;
            idex_rdata1    <= 32'b0;
            idex_rdata2    <= 32'b0;
            idex_imm       <= 32'b0;
            idex_rs1       <= 5'b0;
            idex_rs2       <= 5'b0;
            idex_rd        <= 5'b0;
            idex_funct3    <= 3'b0;
            idex_reg_write <= 1'b0;
            idex_mem_read  <= 1'b0;
            idex_mem_write <= 1'b0;
            idex_alu_src_b <= 1'b0;
            idex_wb_sel    <= `WB_ALU;
            idex_alu_src_a <= `ALUA_RS1;
            idex_alu_op    <= `ALU_ADD;
            idex_is_branch <= 1'b0;
            idex_is_jal    <= 1'b0;
            idex_is_jalr   <= 1'b0;
        end else begin
            idex_pc        <= ifid_pc;
            idex_rdata1    <= id_rdata1;
            idex_rdata2    <= id_rdata2;
            idex_imm       <= id_imm;
            idex_rs1       <= id_rs1;
            idex_rs2       <= id_rs2;
            idex_rd        <= id_rd;
            idex_funct3    <= id_funct3;
            idex_reg_write <= c_reg_write;
            idex_mem_read  <= c_mem_read;
            idex_mem_write <= c_mem_write;
            idex_alu_src_b <= c_alu_src_b;
            idex_wb_sel    <= c_wb_sel;
            idex_alu_src_a <= c_alu_src_a;
            idex_alu_op    <= c_alu_op;
            idex_is_branch <= c_is_branch;
            idex_is_jal    <= c_is_jal;
            idex_is_jalr   <= c_is_jalr;
        end
    end

    //======================================================================
    // EX stage
    //======================================================================
    // forwarding selects
    wire [1:0] fwd_a, fwd_b;

    // EX/MEM pipeline registers are declared here (before first use in the
    // EX-stage forwarding muxes) so strict elaborators (e.g. Vivado xsim)
    // do not warn about use-before-declaration.
    reg [XLEN-1:0] exmem_alu, exmem_pc4, exmem_wdata;
    reg [4:0]      exmem_rd;
    reg [2:0]      exmem_funct3;
    reg            exmem_reg_write, exmem_mem_read, exmem_mem_write;
    reg [1:0]      exmem_wb_sel;

    // forwarded register values
    reg  [XLEN-1:0] fwd_val_a, fwd_val_b;
    always @* begin
        case (fwd_a)
            2'b01:   fwd_val_a = exmem_alu;   // from EX/MEM
            2'b10:   fwd_val_a = wb_wd;       // from MEM/WB
            default: fwd_val_a = idex_rdata1;
        endcase
        case (fwd_b)
            2'b01:   fwd_val_b = exmem_alu;
            2'b10:   fwd_val_b = wb_wd;
            default: fwd_val_b = idex_rdata2;
        endcase
    end

    // ALU operand selection
    reg [XLEN-1:0] alu_in_a, alu_in_b;
    always @* begin
        case (idex_alu_src_a)
            `ALUA_PC  : alu_in_a = idex_pc;
            `ALUA_ZERO: alu_in_a = 32'b0;
            default   : alu_in_a = fwd_val_a;
        endcase
        alu_in_b = idex_alu_src_b ? idex_imm : fwd_val_b;
    end

    wire [XLEN-1:0] alu_y;
    wire            alu_zero;
    rv_alu #(.XLEN(XLEN)) u_alu (
        .alu_op(idex_alu_op), .a(alu_in_a), .b(alu_in_b),
        .y(alu_y), .zero(alu_zero)
    );

    // Branch comparison uses forwarded rs1/rs2 (fwd_val_a/b)
    reg branch_take;
    always @* begin
        case (idex_funct3)
            `F3_BEQ : branch_take = (fwd_val_a == fwd_val_b);
            `F3_BNE : branch_take = (fwd_val_a != fwd_val_b);
            `F3_BLT : branch_take = ($signed(fwd_val_a) <  $signed(fwd_val_b));
            `F3_BGE : branch_take = ($signed(fwd_val_a) >= $signed(fwd_val_b));
            `F3_BLTU: branch_take = (fwd_val_a <  fwd_val_b);
            `F3_BGEU: branch_take = (fwd_val_a >= fwd_val_b);
            default : branch_take = 1'b0;
        endcase
    end

    wire take_branch = idex_is_branch & branch_take;

    // PC redirect target
    assign pc_redirect = take_branch | idex_is_jal | idex_is_jalr;
    assign pc_target   = idex_is_jalr ? ((fwd_val_a + idex_imm) & ~32'b1)
                                      : (idex_pc + idex_imm);

    // For JAL/JALR, ALU result not needed for WB (we use PC+4); but AUIPC/LUI use alu_y
    wire [XLEN-1:0] ex_result = alu_y;
    wire [XLEN-1:0] ex_pc4    = idex_pc + 32'd4;

    //======================================================================
    // EX/MEM pipeline register  (declarations hoisted above the EX stage)
    //======================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            exmem_alu       <= 32'b0;
            exmem_pc4       <= 32'b0;
            exmem_wdata     <= 32'b0;
            exmem_rd        <= 5'b0;
            exmem_funct3    <= 3'b0;
            exmem_reg_write <= 1'b0;
            exmem_mem_read  <= 1'b0;
            exmem_mem_write <= 1'b0;
            exmem_wb_sel    <= `WB_ALU;
        end else begin
            exmem_alu       <= ex_result;
            exmem_pc4       <= ex_pc4;
            exmem_wdata     <= fwd_val_b;      // store data (forwarded rs2)
            exmem_rd        <= idex_rd;
            exmem_funct3    <= idex_funct3;
            exmem_reg_write <= idex_reg_write;
            exmem_mem_read  <= idex_mem_read;
            exmem_mem_write <= idex_mem_write;
            exmem_wb_sel    <= idex_wb_sel;
        end
    end

    //======================================================================
    // MEM stage
    //======================================================================
    assign dmem_addr  = exmem_alu;
    assign dmem_we    = exmem_mem_write;
    assign dmem_wdata = store_align(exmem_funct3, exmem_alu[1:0], exmem_wdata);
    assign dmem_be    = store_be   (exmem_funct3, exmem_alu[1:0]);

    // Load data alignment/extension
    wire [XLEN-1:0] mem_load_data =
        load_extend(exmem_funct3, exmem_alu[1:0], dmem_rdata);

    //======================================================================
    // MEM/WB pipeline register
    //======================================================================
    reg [XLEN-1:0] memwb_alu, memwb_pc4, memwb_load;
    reg [4:0]      memwb_rd;
    reg            memwb_reg_write;
    reg [1:0]      memwb_wb_sel;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            memwb_alu       <= 32'b0;
            memwb_pc4       <= 32'b0;
            memwb_load      <= 32'b0;
            memwb_rd        <= 5'b0;
            memwb_reg_write <= 1'b0;
            memwb_wb_sel    <= `WB_ALU;
        end else begin
            memwb_alu       <= exmem_alu;
            memwb_pc4       <= exmem_pc4;
            memwb_load      <= mem_load_data;
            memwb_rd        <= exmem_rd;
            memwb_reg_write <= exmem_reg_write;
            memwb_wb_sel    <= exmem_wb_sel;
        end
    end

    //======================================================================
    // WB stage
    //======================================================================
    reg [XLEN-1:0] wb_result;
    always @* begin
        case (memwb_wb_sel)
            `WB_MEM : wb_result = memwb_load;
            `WB_PC4 : wb_result = memwb_pc4;
            default : wb_result = memwb_alu;
        endcase
    end

    assign wb_we = memwb_reg_write;
    assign wb_wa = memwb_rd;
    assign wb_wd = wb_result;

    assign dbg_rf_we = wb_we && (wb_wa != 5'd0);
    assign dbg_rf_wa = wb_wa;
    assign dbg_rf_wd = wb_wd;

    //======================================================================
    // Hazard / forwarding unit
    //======================================================================
    assign flush = pc_redirect;   // flush IF/ID & ID/EX on taken control transfer

    rv_hazard u_hz (
        .ex_rs1       (idex_rs1),
        .ex_rs2       (idex_rs2),
        .mem_rd       (exmem_rd),
        .mem_reg_write(exmem_reg_write),
        .wb_rd        (memwb_rd),
        .wb_reg_write (memwb_reg_write),
        .fwd_a        (fwd_a),
        .fwd_b        (fwd_b),
        .id_rs1       (id_rs1),
        .id_rs2       (id_rs2),
        .ex_rd        (idex_rd),
        .ex_mem_read  (idex_mem_read),
        .stall        (stall)
    );

    //======================================================================
    // Functions: store byte-enable, store data align, load extend
    //======================================================================
    function [3:0] store_be;
        input [2:0] f3;
        input [1:0] off;
        begin
            case (f3)
                `F3_B  : store_be = (4'b0001 << off);
                `F3_H  : store_be = (off[1] ? 4'b1100 : 4'b0011);
                `F3_W  : store_be = 4'b1111;
                default: store_be = 4'b0000;
            endcase
        end
    endfunction

    function [31:0] store_align;
        input [2:0]  f3;
        input [1:0]  off;
        input [31:0] data;
        begin
            case (f3)
                `F3_B  : store_align = {4{data[7:0]}};
                `F3_H  : store_align = {2{data[15:0]}};
                default: store_align = data;
            endcase
        end
    endfunction

    function [31:0] load_extend;
        input [2:0]  f3;
        input [1:0]  off;
        input [31:0] data;
        reg   [7:0]  b;
        reg   [15:0] h;
        begin
            case (f3)
                `F3_B : begin
                    case (off)
                        2'b00: b = data[7:0];
                        2'b01: b = data[15:8];
                        2'b10: b = data[23:16];
                        default: b = data[31:24];
                    endcase
                    load_extend = {{24{b[7]}}, b};
                end
                `F3_BU: begin
                    case (off)
                        2'b00: b = data[7:0];
                        2'b01: b = data[15:8];
                        2'b10: b = data[23:16];
                        default: b = data[31:24];
                    endcase
                    load_extend = {24'b0, b};
                end
                `F3_H : begin
                    h = off[1] ? data[31:16] : data[15:0];
                    load_extend = {{16{h[15]}}, h};
                end
                `F3_HU: begin
                    h = off[1] ? data[31:16] : data[15:0];
                    load_extend = {16'b0, h};
                end
                default: load_extend = data; // word
            endcase
        end
    endfunction

endmodule
