`timescale 1ns/1ps
//==========================================================================
// rv_control.v -- main decoder for RV32I (combinational)
//   Produces control signals consumed in EX/MEM/WB stages.
//==========================================================================
`include "rv32i_defs.vh"

module rv_control (
    input  wire [31:0] instr,
    output reg         reg_write,   // writes architectural register
    output reg  [1:0]  wb_sel,      // WB_ALU / WB_MEM / WB_PC4
    output reg         mem_read,
    output reg         mem_write,
    output reg         alu_src_b,   // 1 = immediate, 0 = rs2
    output reg  [1:0]  alu_src_a,   // ALUA_RS1 / ALUA_PC / ALUA_ZERO
    output reg  [3:0]  alu_op,
    output reg         is_branch,
    output reg         is_jal,
    output reg         is_jalr,
    output reg         illegal
);
    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    // ALU op decode for OP_REG / OP_IMM
    reg [3:0] arith_op;
    always @* begin
        case (funct3)
            3'b000: arith_op = (opcode==`OP_REG && funct7[5]) ? `ALU_SUB : `ALU_ADD; // ADD/SUB (imm always ADD)
            3'b001: arith_op = `ALU_SLL;
            3'b010: arith_op = `ALU_SLT;
            3'b011: arith_op = `ALU_SLTU;
            3'b100: arith_op = `ALU_XOR;
            3'b101: arith_op = funct7[5] ? `ALU_SRA : `ALU_SRL;  // SRAI/SRA vs SRLI/SRL
            3'b110: arith_op = `ALU_OR;
            3'b111: arith_op = `ALU_AND;
            default:arith_op = `ALU_ADD;
        endcase
    end

    always @* begin
        // defaults (NOP-safe)
        reg_write = 1'b0;
        wb_sel    = `WB_ALU;
        mem_read  = 1'b0;
        mem_write = 1'b0;
        alu_src_b = 1'b0;
        alu_src_a = `ALUA_RS1;
        alu_op    = `ALU_ADD;
        is_branch = 1'b0;
        is_jal    = 1'b0;
        is_jalr   = 1'b0;
        illegal   = 1'b0;

        case (opcode)
            `OP_LUI: begin
                reg_write = 1'b1; wb_sel = `WB_ALU;
                alu_src_a = `ALUA_ZERO; alu_src_b = 1'b1; alu_op = `ALU_ADD; // 0 + imm
            end
            `OP_AUIPC: begin
                reg_write = 1'b1; wb_sel = `WB_ALU;
                alu_src_a = `ALUA_PC; alu_src_b = 1'b1; alu_op = `ALU_ADD; // pc + imm
            end
            `OP_JAL: begin
                reg_write = 1'b1; wb_sel = `WB_PC4; is_jal = 1'b1;
                alu_src_a = `ALUA_PC; alu_src_b = 1'b1; alu_op = `ALU_ADD; // target = pc+imm
            end
            `OP_JALR: begin
                reg_write = 1'b1; wb_sel = `WB_PC4; is_jalr = 1'b1;
                alu_src_a = `ALUA_RS1; alu_src_b = 1'b1; alu_op = `ALU_ADD; // target = rs1+imm
            end
            `OP_BRANCH: begin
                is_branch = 1'b1;
                alu_src_a = `ALUA_RS1; alu_src_b = 1'b0; alu_op = `ALU_SUB; // compare via subtract path
            end
            `OP_LOAD: begin
                reg_write = 1'b1; wb_sel = `WB_MEM; mem_read = 1'b1;
                alu_src_a = `ALUA_RS1; alu_src_b = 1'b1; alu_op = `ALU_ADD; // addr = rs1+imm
            end
            `OP_STORE: begin
                mem_write = 1'b1;
                alu_src_a = `ALUA_RS1; alu_src_b = 1'b1; alu_op = `ALU_ADD; // addr = rs1+imm
            end
            `OP_IMM: begin
                reg_write = 1'b1; wb_sel = `WB_ALU;
                alu_src_a = `ALUA_RS1; alu_src_b = 1'b1; alu_op = arith_op;
            end
            `OP_REG: begin
                reg_write = 1'b1; wb_sel = `WB_ALU;
                alu_src_a = `ALUA_RS1; alu_src_b = 1'b0; alu_op = arith_op;
            end
            `OP_FENCE: begin
                // treat as NOP
            end
            `OP_SYSTEM: begin
                // ECALL/EBREAK/CSR treated as NOP in this minimal core
            end
            default: begin
                illegal = 1'b1;
            end
        endcase
    end
endmodule
