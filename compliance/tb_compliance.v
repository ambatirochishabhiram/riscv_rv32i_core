//==========================================================================
// tb_compliance.v -- runs an official riscv-tests rv32ui program on rv_core
//
//  The program (compiled from isa/rv32ui/<name>.S with our bare-metal env)
//  is preloaded via +HEX=<file>. The test signals completion by storing a
//  result word at TOHOST_ADDR (0x2000):
//      value == 1          -> PASS (all sub-tests passed)
//      value == (n<<1)|1   -> FAIL at sub-test number n
//
//  This TB watches the data-memory write bus for that store and reports.
//  Pass +NAME=<name> to label the output line.
//==========================================================================
`timescale 1ns/1ps

module tb_compliance;
    localparam TOHOST_ADDR = 32'h0000_2000;

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = ~clk;

    // SoC with empty MEMFILE; we load the program manually with $readmemh.
    wire        dbg_we;
    wire [4:0]  dbg_wa;
    wire [31:0] dbg_wd;

    rv_soc #(.XLEN(32), .WORDS(4096), .AWIDTH(12), .MEMFILE("")) dut (
        .clk(clk), .rst_n(rst_n),
        .dbg_rf_we(dbg_we), .dbg_rf_wa(dbg_wa), .dbg_rf_wd(dbg_wd)
    );

    reg [1023:0] hexfile;
    reg [1023:0] testname;
    integer i;

    initial begin
        if (!$value$plusargs("HEX=%s", hexfile)) begin
            $display("ERROR: provide +HEX=<file>");
            $fatal(1);
        end
        if (!$value$plusargs("NAME=%s", testname)) testname = "test";

        // clear memory to NOPs, then load program image
        for (i = 0; i < 4096; i = i + 1) dut.u_mem.mem[i] = 32'h0000_0013;
        $readmemh(hexfile, dut.u_mem.mem);

        // reset
        rst_n = 1'b0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
    end

    // Watch the data-memory write port for the tohost store.
    // rv_core drives dmem_addr/dmem_we/dmem_wdata; tap them via the SoC nets.
    wire        d_we   = dut.dmem_we;
    wire [31:0] d_addr = dut.dmem_addr;
    wire [31:0] d_wd   = dut.dmem_wdata;

    integer cycles = 0;
    always @(posedge clk) cycles = cycles + 1;

    always @(posedge clk) begin
        if (rst_n && d_we && (d_addr == TOHOST_ADDR)) begin
            if (d_wd == 32'h1) begin
                $display("[%0s] *** PASS *** (%0d cycles)", testname, cycles);
                $finish;
            end else begin
                $display("[%0s] *** FAIL *** at sub-test %0d (tohost=0x%08x, %0d cycles)",
                         testname, d_wd >> 1, d_wd, cycles);
                $fatal(1);
            end
        end
    end

    // timeout safety net
    initial begin
        #500000;
        $display("[%0s] *** TIMEOUT *** (no tohost write)", testname);
        $fatal(1);
    end
endmodule
