//==========================================================================
// rv32i_defs.vh  -- opcode / funct / ALU-op definitions for RV32I core
//==========================================================================
`ifndef RV32I_DEFS_VH
`define RV32I_DEFS_VH

// ---- Opcodes (instr[6:0]) ----
`define OP_LUI    7'b0110111
`define OP_AUIPC  7'b0010111
`define OP_JAL    7'b1101111
`define OP_JALR   7'b1100111
`define OP_BRANCH 7'b1100011
`define OP_LOAD   7'b0000011
`define OP_STORE  7'b0100011
`define OP_IMM    7'b0010011
`define OP_REG    7'b0110011
`define OP_FENCE  7'b0001111
`define OP_SYSTEM 7'b1110011

// ---- ALU operations (4-bit) ----
`define ALU_ADD   4'b0000
`define ALU_SUB   4'b0001
`define ALU_SLL   4'b0010
`define ALU_SLT   4'b0011
`define ALU_SLTU  4'b0100
`define ALU_XOR   4'b0101
`define ALU_SRL   4'b0110
`define ALU_SRA   4'b0111
`define ALU_OR    4'b1000
`define ALU_AND   4'b1001
`define ALU_PASSB 4'b1010   // pass operand B (used by LUI : 0 + imm via ADD anyway)

// ---- ALU operand-A select ----
`define ALUA_RS1  2'b00
`define ALUA_PC   2'b01
`define ALUA_ZERO 2'b10

// ---- Writeback result select ----
`define WB_ALU    2'b00
`define WB_MEM    2'b01
`define WB_PC4    2'b10

// ---- funct3 for branches ----
`define F3_BEQ   3'b000
`define F3_BNE   3'b001
`define F3_BLT   3'b100
`define F3_BGE   3'b101
`define F3_BLTU  3'b110
`define F3_BGEU  3'b111

// ---- funct3 for loads/stores ----
`define F3_B   3'b000
`define F3_H   3'b001
`define F3_W   3'b010
`define F3_BU  3'b100
`define F3_HU  3'b101

`endif
