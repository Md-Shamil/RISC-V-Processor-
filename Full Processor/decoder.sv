`timescale 1ns / 1ps

import riscv_pkg::*;

module decoder (
    input  logic [31:0]  instruction,

    // Instruction Field Slices
    output logic [6:0]   opcode,
    output logic [2:0]   funct3,
    output logic [6:0]   funct7,
    output logic [4:0]   rs1,
    output logic [4:0]   rs2,
    output logic [4:0]   rd,

    // Immediate & Classification Outputs
    output logic [31:0]  imm,
    output instr_type_t  instr_type,
    output logic         is_valid_inst
);

    // Direct Wire Slicing
    assign opcode = instruction[6:0];
    assign rd     = instruction[11:7];
    assign funct3 = instruction[14:12];
    assign rs1    = instruction[19:15];
    assign rs2    = instruction[24:20];
    assign funct7 = instruction[31:25];

    // Instruction Classification and Immediate Construction
    always_comb begin
        imm           = 32'b0;
        instr_type    = ITYPE_UNKNOWN;
        is_valid_inst = 1'b1;

        case (opcode)
            // R-Type: Register-to-Register Operations
            OPCODE_R_TYPE: begin
                instr_type = ITYPE_R;
                imm        = 32'b0;
            end

            // I-Type: Immediate ALU, Loads, and JALR
            OPCODE_I_TYPE,
            OPCODE_LOAD,
            OPCODE_JALR: begin
                instr_type = ITYPE_I;
                imm        = {{20{instruction[31]}}, instruction[31:20]};
            end

            // S-Type: Store Operations
            OPCODE_STORE: begin
                instr_type = ITYPE_S;
                imm        = {{20{instruction[31]}}, instruction[31:25], instruction[11:7]};
            end

            // B-Type: Conditional Branches
            OPCODE_BRANCH: begin
                instr_type = ITYPE_B;
                imm        = {{20{instruction[31]}}, instruction[7], instruction[30:25], instruction[11:8], 1'b0};
            end

            // U-Type: LUI, AUIPC
            OPCODE_LUI,
            OPCODE_AUIPC: begin
                instr_type = ITYPE_U;
                imm        = {instruction[31:12], 12'b0};
            end

            // J-Type: JAL
            OPCODE_JAL: begin
                instr_type = ITYPE_J;
                imm        = {{12{instruction[31]}}, instruction[19:12], instruction[20], instruction[30:21], 1'b0};
            end

            // System / Fence Instructions
            OPCODE_SYSTEM,
            OPCODE_FENCE: begin
                instr_type = ITYPE_SYSTEM;
                imm        = 32'b0;
            end

            default: begin
                instr_type    = ITYPE_UNKNOWN;
                imm           = 32'b0;
                is_valid_inst = 1'b0;
            end
        endcase
    end

endmodule : decoder