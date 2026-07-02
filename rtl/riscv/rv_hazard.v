`timescale 1ns/1ps
//==========================================================================
// rv_hazard.v -- forwarding + load-use stall unit
//
//  Forwarding: EX operands selected from
//      00 = register file (ID/EX value)
//      01 = EX/MEM ALU result
//      10 = MEM/WB writeback value
//
//  Load-use stall: if the instruction in EX is a load and the instruction
//  in ID reads its destination, stall one cycle (bubble into EX).
//==========================================================================
module rv_hazard (
    // source regs of instruction currently in EX stage
    input  wire [4:0] ex_rs1,
    input  wire [4:0] ex_rs2,
    // dest reg + write enable of instruction in MEM stage (EX/MEM reg)
    input  wire [4:0] mem_rd,
    input  wire       mem_reg_write,
    // dest reg + write enable of instruction in WB stage (MEM/WB reg)
    input  wire [4:0] wb_rd,
    input  wire       wb_reg_write,

    output reg  [1:0] fwd_a,
    output reg  [1:0] fwd_b,

    // load-use detection (decode stage)
    input  wire [4:0] id_rs1,
    input  wire [4:0] id_rs2,
    input  wire [4:0] ex_rd,        // dest of instr currently in EX
    input  wire       ex_mem_read,  // EX instr is a load
    output wire       stall
);
    // ---- Forwarding for ALU operand A ----
    always @* begin
        if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == ex_rs1))
            fwd_a = 2'b01;                       // from EX/MEM
        else if (wb_reg_write && (wb_rd != 5'd0) && (wb_rd == ex_rs1))
            fwd_a = 2'b10;                       // from MEM/WB
        else
            fwd_a = 2'b00;
    end

    // ---- Forwarding for ALU operand B ----
    always @* begin
        if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == ex_rs2))
            fwd_b = 2'b01;
        else if (wb_reg_write && (wb_rd != 5'd0) && (wb_rd == ex_rs2))
            fwd_b = 2'b10;
        else
            fwd_b = 2'b00;
    end

    // ---- Load-use hazard ----
    assign stall = ex_mem_read && (ex_rd != 5'd0) &&
                   ((ex_rd == id_rs1) || (ex_rd == id_rs2));
endmodule
