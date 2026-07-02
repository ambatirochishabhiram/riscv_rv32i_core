# RV32I 5-stage CPU - simulation + compliance
IV=iverilog -g2012 -I rtl/riscv -I tb
RTL=rtl/riscv/rv_alu.v rtl/riscv/rv_regfile.v rtl/riscv/rv_imm_gen.v \
    rtl/riscv/rv_control.v rtl/riscv/rv_hazard.v rtl/riscv/rv_core.v \
    rtl/riscv/rv_mem.v rtl/riscv/rv_soc.v
.PHONY: sim compliance clean
sim:
	python3 tb/asm.py tb/cpu_test.s cpu_test.hex
	python3 tb/gen_prog_vh.py cpu_test.hex tb/cpu_test_prog.vh
	$(IV) -o tb_rv_core.out $(RTL) tb/tb_rv_core.v
	vvp tb_rv_core.out
compliance:
	cd compliance && bash run_compliance.sh
clean:
	rm -f *.out *.vcd *.hex tb/cpu_test_prog.vh
