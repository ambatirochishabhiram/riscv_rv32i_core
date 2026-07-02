`timescale 1ns/1ps
//==========================================================================
// rv_mem.v -- unified instruction+data memory (async read, sync write)
//
//  Word-addressable internal array; byte-enable writes supported.
//  Async (combinational) read keeps the bundled core timing simple and
//  deterministic for simulation.  For FPGA you would swap this for a BRAM
//  wrapper; the core's interfaces are standard.
//
//  Memory image can be preloaded via $readmemh into the `MEMFILE` path.
//==========================================================================
module rv_mem #(
    parameter XLEN     = 32,
    parameter WORDS    = 4096,            // 16 KiB
    parameter AWIDTH   = 12,              // log2(WORDS)
    parameter MEMFILE  = ""
)(
    input  wire             clk,
    // instruction port (read-only, async)
    input  wire [XLEN-1:0]  imem_addr,
    output wire [31:0]      imem_rdata,
    // data port (async read, sync write, byte-enabled)
    input  wire [XLEN-1:0]  dmem_addr,
    input  wire             dmem_we,
    input  wire [3:0]       dmem_be,
    input  wire [XLEN-1:0]  dmem_wdata,
    output wire [XLEN-1:0]  dmem_rdata
);
    reg [31:0] mem [0:WORDS-1];

    integer i;
    initial begin
        for (i=0;i<WORDS;i=i+1) mem[i] = 32'h0000_0013; // NOP fill
        if (MEMFILE != "") $readmemh(MEMFILE, mem);
    end

    wire [AWIDTH-1:0] iword = imem_addr[AWIDTH+1:2];
    wire [AWIDTH-1:0] dword = dmem_addr[AWIDTH+1:2];

    assign imem_rdata = mem[iword];
    assign dmem_rdata = mem[dword];

    always @(posedge clk) begin
        if (dmem_we) begin
            if (dmem_be[0]) mem[dword][7:0]   <= dmem_wdata[7:0];
            if (dmem_be[1]) mem[dword][15:8]  <= dmem_wdata[15:8];
            if (dmem_be[2]) mem[dword][23:16] <= dmem_wdata[23:16];
            if (dmem_be[3]) mem[dword][31:24] <= dmem_wdata[31:24];
        end
    end
endmodule
