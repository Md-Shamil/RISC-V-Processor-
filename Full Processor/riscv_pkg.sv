`timescale 1ns / 1ps

package riscv_pkg;

    // =========================================================================
    // 1. 3-State Controller FSM States
    // =========================================================================
    typedef enum logic [1:0] {
        STATE_FETCH  = 2'b00,
        STATE_EXEC_1 = 2'b01,
        STATE_EXEC_2 = 2'b10
    } state_t;

    // =========================================================================
    // 2. 7-bit RISC-V RV32I Base Opcodes
    // =========================================================================
    typedef enum logic [6:0] {
        OPCODE_R_TYPE = 7'b0110011, // ADD, SUB, SLT, SLTU, XOR, SLL, SRL, SRA, OR, AND
        OPCODE_I_TYPE = 7'b0010011, // ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI
        OPCODE_LOAD   = 7'b0000011, // LB, LH, LW, LBU, LHU
        OPCODE_STORE  = 7'b0100011, // SB, SH, SW
        OPCODE_BRANCH = 7'b1100011, // BEQ, BNE, BLT, BGE, BLTU, BGEU
        OPCODE_JAL    = 7'b1101111, // JAL (Jump and Link)
        OPCODE_JALR   = 7'b1100111, // JALR (Jump and Link Register)
        OPCODE_LUI    = 7'b0110111, // LUI (Load Upper Immediate)
        OPCODE_AUIPC  = 7'b0010111, // AUIPC (Add Upper Immediate to PC)
        OPCODE_SYSTEM = 7'b1110011, // ECALL, EBREAK
        OPCODE_FENCE  = 7'b0001111  // FENCE
    } opcode_e;

    // =========================================================================
    // 3. Instruction Format Classification (Milestone 3 Decoder Requirement)
    // =========================================================================
    typedef enum logic [2:0] {
        ITYPE_R       = 3'b000, // Register-to-Register
        ITYPE_I       = 3'b001, // Immediate ALU, Load, JALR
        ITYPE_S       = 3'b010, // Store
        ITYPE_B       = 3'b011, // Branch
        ITYPE_U       = 3'b100, // LUI, AUIPC
        ITYPE_J       = 3'b101, // JAL
        ITYPE_SYSTEM  = 3'b110, // System, Fence
        ITYPE_UNKNOWN = 3'b111  // Undefined
    } instr_type_t;

    // =========================================================================
    // 4. 4-bit ALU Operations (Milestone 1 alu.sv)
    // =========================================================================
    typedef enum logic [3:0] {
        ALU_ADD  = 4'b0000,
        ALU_SUB  = 4'b0001,
        ALU_SLL  = 4'b0010,
        ALU_SLT  = 4'b0100,
        ALU_SLTU = 4'b0110,
        ALU_XOR  = 4'b1000,
        ALU_SRL  = 4'b1010,
        ALU_SRA  = 4'b1011,
        ALU_OR   = 4'b1100,
        ALU_AND  = 4'b1110,
        ALU_PASS = 4'b1111
    } alu_op_e;

    // =========================================================================
    // 5. 3-bit funct3 Codes
    // =========================================================================
    localparam logic [2:0] FUNCT3_ADD_SUB = 3'b000;
    localparam logic [2:0] FUNCT3_SLL     = 3'b001;
    localparam logic [2:0] FUNCT3_SLT     = 3'b010;
    localparam logic [2:0] FUNCT3_SLTU    = 3'b011;
    localparam logic [2:0] FUNCT3_XOR     = 3'b100;
    localparam logic [2:0] FUNCT3_SRL_SRA = 3'b101;
    localparam logic [2:0] FUNCT3_OR      = 3'b110;
    localparam logic [2:0] FUNCT3_AND     = 3'b111;

    localparam logic [2:0] BRANCH_BEQ     = 3'b000;
    localparam logic [2:0] BRANCH_BNE     = 3'b001;
    localparam logic [2:0] BRANCH_BLT     = 3'b100;
    localparam logic [2:0] BRANCH_BGE     = 3'b101;
    localparam logic [2:0] BRANCH_BLTU    = 3'b110;
    localparam logic [2:0] BRANCH_BGEU    = 3'b111;

    localparam logic [2:0] MEM_BYTE       = 3'b000;
    localparam logic [2:0] MEM_HALF       = 3'b001;
    localparam logic [2:0] MEM_WORD       = 3'b010;
    localparam logic [2:0] MEM_BYTE_U     = 3'b100;
    localparam logic [2:0] MEM_HALF_U     = 3'b101;

    // =========================================================================
    // 6. Multiplexer Select Encodings
    // =========================================================================
    localparam logic [1:0] RF_SEL_ALU  = 2'b00;
    localparam logic [1:0] RF_SEL_LOAD = 2'b01;
    localparam logic [1:0] RF_SEL_PC4  = 2'b10;
    localparam logic [1:0] RF_SEL_LUI  = 2'b11;

    localparam logic       PC_SRC_ADDER = 1'b0;
    localparam logic       PC_SRC_ALU   = 1'b1;

    localparam logic       ADDER_SEL_4   = 1'b0;
    localparam logic       ADDER_SEL_IMM = 1'b1;

    localparam logic       MEM_ADDR_PC  = 1'b0;
    localparam logic       MEM_ADDR_ALU = 1'b1;

    localparam logic       JALR_SEL_RAW    = 1'b0; // Raw ALU out (for JAL)
    localparam logic       JALR_SEL_MASKED = 1'b1; // Masked ALU out (for JALR)

endpackage : riscv_pkg