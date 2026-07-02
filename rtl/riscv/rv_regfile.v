`timescale 1ns/1ps
//==========================================================================
// rv_regfile.v -- 32x XLEN register file
//   * x0 hardwired to 0
//   * 2 async read ports, 1 sync write port
//   * write-first behaviour modelled in core via WB->ID forwarding,
//     but we ALSO implement internal write-through to be robust.
//==========================================================================
module rv_regfile #(
    parameter XLEN = 32
)(
    input  wire             clk,
    input  wire [4:0]       ra1,
    input  wire [4:0]       ra2,
    output wire [XLEN-1:0]  rd1,
    output wire [XLEN-1:0]  rd2,
    input  wire             we,
    input  wire [4:0]       wa,
    input  wire [XLEN-1:0]  wd
);
    reg [XLEN-1:0] regs [0:31];
    integer i;
    initial for (i=0;i<32;i=i+1) regs[i] = {XLEN{1'b0}};

    // internal write-through (read returns just-written value same cycle)
    wire wr_en = we && (wa != 5'd0);

    assign rd1 = (ra1 == 5'd0)              ? {XLEN{1'b0}} :
                 (wr_en && (wa == ra1))     ? wd           : regs[ra1];
    assign rd2 = (ra2 == 5'd0)              ? {XLEN{1'b0}} :
                 (wr_en && (wa == ra2))     ? wd           : regs[ra2];

    always @(posedge clk) begin
        if (wr_en) regs[wa] <= wd;
    end
endmodule
