`timescale 1ns/1ps
//==========================================================================
// rv_soc.v -- minimal SoC: rv_core + rv_mem
//   Convenience top for simulation/synthesis of the CPU subsystem.
//==========================================================================
module rv_soc #(
    parameter XLEN    = 32,
    parameter WORDS   = 4096,
    parameter AWIDTH  = 12,
    parameter MEMFILE = ""
)(
    input  wire             clk,
    input  wire             rst_n,
    output wire             dbg_rf_we,
    output wire [4:0]       dbg_rf_wa,
    output wire [XLEN-1:0]  dbg_rf_wd
);
    wire [XLEN-1:0] imem_addr, imem_rdata;
    wire [XLEN-1:0] dmem_addr, dmem_wdata, dmem_rdata;
    wire            dmem_we;
    wire [3:0]      dmem_be;

    rv_core #(.XLEN(XLEN)) u_cpu (
        .clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_addr(dmem_addr), .dmem_we(dmem_we), .dmem_be(dmem_be),
        .dmem_wdata(dmem_wdata), .dmem_rdata(dmem_rdata),
        .dbg_rf_we(dbg_rf_we), .dbg_rf_wa(dbg_rf_wa), .dbg_rf_wd(dbg_rf_wd)
    );

    rv_mem #(.XLEN(XLEN), .WORDS(WORDS), .AWIDTH(AWIDTH), .MEMFILE(MEMFILE)) u_mem (
        .clk(clk),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_addr(dmem_addr), .dmem_we(dmem_we), .dmem_be(dmem_be),
        .dmem_wdata(dmem_wdata), .dmem_rdata(dmem_rdata)
    );
endmodule
