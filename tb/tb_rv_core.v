//==========================================================================
// tb_rv_core.v -- self-checking testbench for the 5-stage RV32I core
//
//  The CPU self-test program is deposited DIRECTLY into the SoC memory by
//  including tb/cpu_test_prog.vh (auto-generated from tb/cpu_test.s). This
//  removes any dependence on the simulator's working directory or on an
//  external $readmemh path, so the testbench runs identically in Vivado
//  xsim, Icarus Verilog, ModelSim/Questa, etc. with no extra setup.
//
//  Checks the final value written to x31:
//      0x600DC0DE  => PASS
//      anything else => FAIL (value = failing checkpoint id)
//==========================================================================
`timescale 1ns/1ps

module tb_rv_core;
    reg clk = 1'b0;
    reg rst_n = 1'b0;

    wire        dbg_we;
    wire [4:0]  dbg_wa;
    wire [31:0] dbg_wd;

    // mirror of architectural registers for checking
    reg [31:0] arch [0:31];
    integer k;
    initial for (k=0;k<32;k=k+1) arch[k]=32'b0;

    // MEMFILE left empty: program is deposited via load_program (below) so
    // there is no runtime file-path dependency in any simulator.
    rv_soc #(
        .XLEN(32), .WORDS(4096), .AWIDTH(12),
        .MEMFILE("")
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .dbg_rf_we(dbg_we), .dbg_rf_wa(dbg_wa), .dbg_rf_wd(dbg_wd)
    );

    // Deposit the assembled program into the memory array.
    task load_program;
        integer m;
        begin
            // pre-fill with NOPs (addi x0,x0,0) then overlay the program
            for (m = 0; m < 4096; m = m + 1)
                dut.u_mem.mem[m] = 32'h0000_0013;
`include "cpu_test_prog.vh"
        end
    endtask

    // 100 MHz clock
    always #5 clk = ~clk;

    // track retired writes
    always @(posedge clk) begin
        if (dbg_we) arch[dbg_wa] <= dbg_wd;
    end

    integer cycles = 0;
    always @(posedge clk) cycles = cycles + 1;

    initial begin
        // VCD written to the current working dir (no subdir path so it works
        // in every simulator's run directory).
        $dumpfile("tb_rv_core.vcd");
        $dumpvars(0, tb_rv_core);

        // load the program before releasing reset
        load_program;

        // reset
        rst_n = 1'b0;
        repeat (4) @(posedge clk);
        rst_n = 1'b1;

        // run until x31 is written with a terminal value or timeout
        // success = 0x600DC0DE; any small number = failing checkpoint
        wait_for_done;

        if (arch[31] === 32'h600DC0DE) begin
            $display("================================================");
            $display(" CPU SELF-TEST: *** PASS ***  (x31 = 0x%08x)", arch[31]);
            $display(" cycles executed: %0d", cycles);
            $display("================================================");
        end else begin
            $display("================================================");
            $display(" CPU SELF-TEST: *** FAIL *** at checkpoint %0d (x31=0x%08x)",
                      arch[31], arch[31]);
            $display("================================================");
            $fatal(1);
        end
        $finish;
    end

    // Detect completion: x31 written non-zero and PC looping (we just wait
    // a generous number of cycles after x31 settles).
    task wait_for_done;
        integer i;
        reg [31:0] last;
        begin
            last = 32'hffff_ffff;
            i = 0;
            // wait until x31 becomes a terminal value and stays put 50 cycles
            while (i < 20000) begin
                @(posedge clk);
                i = i + 1;
                if (arch[31] != 32'b0) begin
                    if (arch[31] == last) begin
                        // stable; allow some cycles then exit
                        if (i > 50) begin
                            // ensure mem write of success path also completed
                            repeat (10) @(posedge clk);
                            disable wait_for_done;
                        end
                    end
                    last = arch[31];
                end
            end
            $display("TIMEOUT waiting for completion (x31=0x%08x)", arch[31]);
            $fatal(1);
        end
    endtask
endmodule
