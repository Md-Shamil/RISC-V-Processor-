`timescale 1ns / 1ps

import riscv_pkg::*;

module controller (
    input  logic        clk,
    input  logic        rst_n,

    // Instruction Decode Inputs
    input  logic [6:0]  opcode,
    input  logic [2:0]  funct3,
    input  logic [6:0]  funct7,
    input  instr_type_t instr_type,

    // Status & Handshake Inputs
    input  logic [2:0]  flags,          // [0]: zero, [1]: negative, [2]: overflow
    input  logic        memready,

    // PC Control Outputs
    output logic        pc_write_en,
    output logic        pc_src_sel,     // PC_SRC_ADDER or PC_SRC_ALU
    output logic        pc_target_sel,  // ADDER_SEL_4 or ADDER_SEL_IMM

    // Memory & IR Control Outputs
    output logic        ir_write_en,
    output logic        mem_addr_sel,   // MEM_ADDR_PC or MEM_ADDR_ALU
    output logic        read_en,
    output logic        store_en,

    // ALU Control Outputs
    output logic        alu_src_a_sel,  // 0: rs1, 1: PC
    output logic        alu_src_b_sel,  // 0: rs2, 1: imm
    output logic [3:0]  alu_op,

    // Register File Control Outputs
    output logic        rf_write_en_n,  // Active-LOW write enable
    output logic [1:0]  rf_sel,         // RF_SEL_ALU, RF_SEL_LOAD, RF_SEL_PC4, RF_SEL_LUI

    // JALR Target Alignment Control
    output logic        jalr_sel        // JALR_SEL_RAW (0) or JALR_SEL_MASKED (1)
);

    state_t state, next_state;

    // State Register
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= STATE_FETCH;
        else
            state <= next_state;
    end

    // Branch Condition Evaluation using Zero Flag (flags[0])
    logic branch_condition_met;
    always_comb begin
        branch_condition_met = 1'b0;
        case (funct3)
            BRANCH_BEQ:  branch_condition_met = flags[0];
            BRANCH_BNE:  branch_condition_met = ~flags[0];
            BRANCH_BLT:  branch_condition_met = ~flags[0];
            BRANCH_BGE:  branch_condition_met = flags[0];
            BRANCH_BLTU: branch_condition_met = ~flags[0];
            BRANCH_BGEU: branch_condition_met = flags[0];
            default:     branch_condition_met = 1'b0;
        endcase
    end

    // 3-State FSM Combinational Output & Next-State Logic
    always_comb begin
        // Safe Default Values
        next_state     = state;
        pc_write_en    = 1'b0;
        pc_src_sel     = PC_SRC_ADDER;
        pc_target_sel  = ADDER_SEL_4;
        ir_write_en    = 1'b0;
        mem_addr_sel   = MEM_ADDR_PC;
        read_en        = 1'b0;
        store_en       = 1'b0;
        alu_src_a_sel  = 1'b0;
        alu_src_b_sel  = 1'b0;
        alu_op         = ALU_ADD;
        rf_write_en_n  = 1'b1;
        rf_sel         = RF_SEL_ALU;
        jalr_sel       = JALR_SEL_RAW;

        case (state)
   
            // 1. FETCH STATE
            STATE_FETCH: begin
                mem_addr_sel = MEM_ADDR_PC;
                read_en      = 1'b1;
                store_en     = 1'b0;
                ir_write_en  = memready ? 1'b1 : 1'b0;
                next_state   = memready ? STATE_EXEC_1 : STATE_FETCH;
            end

            // 2. EXECUTE 1 STATE
            STATE_EXEC_1: begin
                case (opcode)
                    // R-Type Instructions
                    OPCODE_R_TYPE: begin
                        alu_src_a_sel = 1'b0; // rs1
                        alu_src_b_sel = 1'b0; // rs2
                        rf_sel        = RF_SEL_ALU;
                        rf_write_en_n = 1'b0;
                        pc_target_sel = ADDER_SEL_4;
                        pc_src_sel    = PC_SRC_ADDER;
                        pc_write_en   = 1'b1;
                        next_state    = STATE_FETCH;

                        case (funct3)
                            FUNCT3_ADD_SUB: alu_op = (funct7[5]) ? ALU_SUB : ALU_ADD;
                            FUNCT3_SLL:     alu_op = ALU_SLL;
                            FUNCT3_SLT:     alu_op = ALU_SLT;
                            FUNCT3_SLTU:    alu_op = ALU_SLTU;
                            FUNCT3_XOR:     alu_op = ALU_XOR;
                            FUNCT3_SRL_SRA: alu_op = (funct7[5]) ? ALU_SRA : ALU_SRL;
                            FUNCT3_OR:      alu_op = ALU_OR;
                            FUNCT3_AND:     alu_op = ALU_AND;
                            default:        alu_op = ALU_ADD;
                        endcase
                    end

                    // I-Type ALU Instructions
                    OPCODE_I_TYPE: begin
                        alu_src_a_sel = 1'b0; // rs1
                        alu_src_b_sel = 1'b1; // imm
                        rf_sel        = RF_SEL_ALU;
                        rf_write_en_n = 1'b0;
                        pc_target_sel = ADDER_SEL_4;
                        pc_src_sel    = PC_SRC_ADDER;
                        pc_write_en   = 1'b1;
                        next_state    = STATE_FETCH;

                        case (funct3)
                            FUNCT3_ADD_SUB: alu_op = ALU_ADD;
                            FUNCT3_SLL:     alu_op = ALU_SLL;
                            FUNCT3_SLT:     alu_op = ALU_SLT;
                            FUNCT3_SLTU:    alu_op = ALU_SLTU;
                            FUNCT3_XOR:     alu_op = ALU_XOR;
                            FUNCT3_SRL_SRA: alu_op = (funct7[5]) ? ALU_SRA : ALU_SRL;
                            FUNCT3_OR:      alu_op = ALU_OR;
                            FUNCT3_AND:     alu_op = ALU_AND;
                            default:        alu_op = ALU_ADD;
                        endcase
                    end

                    // Load & Store Instructions (Calculate Effective Address)
                    OPCODE_LOAD,
                    OPCODE_STORE: begin
                        alu_src_a_sel = 1'b0; // rs1
                        alu_src_b_sel = 1'b1; // imm
                        alu_op        = ALU_ADD;
                        pc_write_en   = 1'b0;
                        rf_write_en_n = 1'b1;
                        next_state    = STATE_EXEC_2;
                    end

                    // Conditional Branch Instructions
                    OPCODE_BRANCH: begin
                        alu_src_a_sel = 1'b0; // rs1
                        alu_src_b_sel = 1'b0; // rs2
                        rf_write_en_n = 1'b1;
                        pc_src_sel    = PC_SRC_ADDER;
                        pc_target_sel = branch_condition_met ? ADDER_SEL_IMM : ADDER_SEL_4;
                        pc_write_en   = 1'b1;
                        next_state    = STATE_FETCH;

                        case (funct3)
                            BRANCH_BEQ,
                            BRANCH_BNE:  alu_op = ALU_SUB;
                            BRANCH_BLT,
                            BRANCH_BGE:  alu_op = ALU_SLT;
                            BRANCH_BLTU,
                            BRANCH_BGEU: alu_op = ALU_SLTU;
                            default:     alu_op = ALU_SUB;
                        endcase
                    end

                    // JAL (Jump and Link)
                    OPCODE_JAL: begin
                        alu_src_a_sel = 1'b1; // PC
                        alu_src_b_sel = 1'b1; // imm
                        alu_op        = ALU_ADD;
                        pc_target_sel = ADDER_SEL_4;
                        rf_sel        = RF_SEL_PC4;
                        rf_write_en_n = 1'b0;
                        pc_src_sel    = PC_SRC_ALU;
                        jalr_sel      = JALR_SEL_RAW; // Raw PC + imm (unmasked)
                        pc_write_en   = 1'b1;
                        next_state    = STATE_FETCH;
                    end

                    // JALR (Jump and Link Register)
                    OPCODE_JALR: begin
                        alu_src_a_sel = 1'b0; // rs1
                        alu_src_b_sel = 1'b1; // imm
                        alu_op        = ALU_ADD;
                        pc_target_sel = ADDER_SEL_4;
                        rf_sel        = RF_SEL_PC4;
                        rf_write_en_n = 1'b0;
                        pc_src_sel    = PC_SRC_ALU;
                        jalr_sel      = JALR_SEL_MASKED; // Mask lowest 2 bits: (rs1 + imm) & ~32'b11
                        pc_write_en   = 1'b1;
                        next_state    = STATE_FETCH;
                    end

                    // LUI (Load Upper Immediate)
                    OPCODE_LUI: begin
                        rf_sel        = RF_SEL_LUI;
                        rf_write_en_n = 1'b0;
                        pc_target_sel = ADDER_SEL_4;
                        pc_src_sel    = PC_SRC_ADDER;
                        pc_write_en   = 1'b1;
                        next_state    = STATE_FETCH;
                    end

                    // AUIPC (Add Upper Immediate to PC)
                    OPCODE_AUIPC: begin
                        alu_src_a_sel = 1'b1; // PC
                        alu_src_b_sel = 1'b1; // imm
                        alu_op        = ALU_ADD;
                        rf_sel        = RF_SEL_ALU;
                        rf_write_en_n = 1'b0;
                        pc_target_sel = ADDER_SEL_4;
                        pc_src_sel    = PC_SRC_ADDER;
                        pc_write_en   = 1'b1;
                        next_state    = STATE_FETCH;
                    end

                    // SYSTEM / FENCE
                    OPCODE_SYSTEM,
                    OPCODE_FENCE: begin
                        pc_target_sel = ADDER_SEL_4;
                        pc_src_sel    = PC_SRC_ADDER;
                        pc_write_en   = 1'b1;
                        rf_write_en_n = 1'b1;
                        next_state    = STATE_FETCH;
                    end

                    default: next_state = STATE_FETCH;
                endcase
            end

            // 3. EXECUTE 2 STATE (Memory Load / Store Handshake)
            STATE_EXEC_2: begin
                mem_addr_sel  = MEM_ADDR_ALU;
                pc_target_sel = ADDER_SEL_4;
                pc_src_sel    = PC_SRC_ADDER;
                alu_src_a_sel = 1'b0; // Maintain rs1 + imm effective address
                alu_src_b_sel = 1'b1;
                alu_op        = ALU_ADD;

                if (opcode == OPCODE_LOAD) begin
                    read_en       = 1'b1;
                    store_en      = 1'b0;
                    rf_sel        = RF_SEL_LOAD;
                    rf_write_en_n = memready ? 1'b0 : 1'b1;
                    pc_write_en   = memready ? 1'b1 : 1'b0;
                    next_state    = memready ? STATE_FETCH : STATE_EXEC_2;
                end
                else if (opcode == OPCODE_STORE) begin
                    read_en       = 1'b0;
                    store_en      = 1'b1;
                    rf_write_en_n = 1'b1;
                    pc_write_en   = memready ? 1'b1 : 1'b0;
                    next_state    = memready ? STATE_FETCH : STATE_EXEC_2;
                end
                else begin
                    next_state = STATE_FETCH;
                end
            end

            default: next_state = STATE_FETCH;
        endcase
    end

endmodule : controller