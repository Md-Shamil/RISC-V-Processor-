`timescale 1ns / 1ps

import riscv_pkg::*;

module datapath (
    input  logic        clk,
    input  logic        rst_n,

    // Control Signals from controller.sv
    input  logic        pc_write_en,
    input  logic        pc_src_sel,     // 0: Adder sum, 1: ALU target
    input  logic        pc_target_sel,  // 0: +4, 1: +imm
    input  logic        ir_write_en,
    input  logic        mem_addr_sel,   // 0: PC, 1: alu_out
    input  logic        alu_src_a_sel,  // 0: rs1, 1: PC
    input  logic        alu_src_b_sel,  // 0: rs2, 1: imm
    input  logic [3:0]  alu_op,
    input  logic        rf_write_en_n,  // Active-LOW write enable
    input  logic [1:0]  rf_sel,         // 00: ALU, 01: Load, 10: PC+4, 11: LUI
    input  logic        store_en,       // Enables memory byte writes
    input  logic        jalr_sel,       // 0: Raw ALU out, 1: Masked ALU out

    // Status & Instruction Fields to controller.sv
    output logic [6:0]  opcode,
    output logic [2:0]  funct3,
    output logic [6:0]  funct7,
    output instr_type_t instr_type,
    output logic [2:0]  flags,          // [0]: zero, [1]: negative, [2]: overflow

    // Interface to Memory System (memsys.sv)
    input  logic [31:0] mem_data_in,
    output logic [31:0] mem_addr,
    output logic [31:0] mem_data_out,
    output logic [3:0]  write_en
);

    // Internal Datapath Interconnects
    logic [31:0] pc;
    logic [31:0] next_pc;
    logic [31:0] instruction;
    logic [4:0]  rs1, rs2, rd;
    logic [31:0] imm;
    logic [31:0] rs1_data, rs2_data;
    logic [31:0] alu_in_a, alu_in_b, alu_out;
    logic [31:0] alu_target;
    logic [31:0] adder_in_b, adder_out;
    logic [31:0] load_data_formatted;
    logic [31:0] rf_data_in;
    logic        is_valid_inst;

    // 1. Program Counter Register
    registers #(
        .WIDTH(32)
    ) u_pc (
        .clk      (clk),
        .rst_n    (rst_n),
        .load     (pc_write_en),
        .data_in  (next_pc),
        .data_out (pc)
    );

    // 2. Instruction Register
    registers #(
        .WIDTH(32)
    ) u_ir (
        .clk      (clk),
        .rst_n    (rst_n),
        .load     (ir_write_en),
        .data_in  (mem_data_in),
        .data_out (instruction)
    );

    // 3. Adder Input Mux
    mux2 #(
        .WIDTH(32)
    ) u_adder_in_mux (
        .in0 (32'd4),
        .in1 (imm),
        .sel (pc_target_sel),
        .out (adder_in_b)
    );

    // 4. Dedicated PC Adder
    adder #(
        .WIDTH(32)
    ) u_pc_adder (
        .in_a (pc),
        .in_b (adder_in_b),
        .sum  (adder_out)
    );

    // 5. JALR Target Alignment Mux (Instantiating existing mux2)
    mux2 #(
        .WIDTH(32)
    ) u_jalr_mux (
        .in0 (alu_out),
        .in1 ({alu_out[31:2], 2'b00}),
        .sel (jalr_sel),
        .out (alu_target)
    );

    // 6. PC Next Mux
    mux2 #(
        .WIDTH(32)
    ) u_pc_next_mux (
        .in0 (adder_out),
        .in1 (alu_target),
        .sel (pc_src_sel),
        .out (next_pc)
    );

    // 7. Memory Address Mux
    mux2 #(
        .WIDTH(32)
    ) u_mem_addr_mux (
        .in0 (pc),
        .in1 (alu_out),
        .sel (mem_addr_sel),
        .out (mem_addr)
    );

    // 8. Instruction Decoder
    decoder u_decoder (
        .instruction   (instruction),
        .opcode        (opcode),
        .funct3        (funct3),
        .funct7        (funct7),
        .rs1           (rs1),
        .rs2           (rs2),
        .rd            (rd),
        .imm           (imm),
        .instr_type    (instr_type),
        .is_valid_inst (is_valid_inst)
    );

    // 9. Register File
    reg_file #(
        .BW (32),
        .D  (32)
    ) u_reg_file (
        .clk         (clk),
        .rst_n       (rst_n),
        .chip_en     (1'b1),
        .write_en_n  (rf_write_en_n),
        .write_addr  (rd),
        .data_in     (rf_data_in),
        .read_addr_1 (rs1),
        .data_out_1  (rs1_data),
        .read_addr_2 (rs2),
        .data_out_2  (rs2_data)
    );

    // 10. ALU Operand A Mux
    mux2 #(
        .WIDTH(32)
    ) u_alu_operand_a_mux (
        .in0 (rs1_data),
        .in1 (pc),
        .sel (alu_src_a_sel),
        .out (alu_in_a)
    );

    // 11. ALU Operand B Mux
    mux2 #(
        .WIDTH(32)
    ) u_alu_operand_b_mux (
        .in0 (rs2_data),
        .in1 (imm),
        .sel (alu_src_b_sel),
        .out (alu_in_b)
    );

    // 12. ALU
    alu #(
        .BW (32)
    ) u_alu (
        .in_a   (alu_in_a),
        .in_b   (alu_in_b),
        .opcode (alu_op),
        .out    (alu_out),
        .flags  (flags)
    );

    // 13. Load/Store Alignment Logic
    lsu_align u_lsu_align (
        .funct3              (funct3),
        .alu_out_offset      (alu_out[1:0]),
        .store_en            (store_en),
        .rs2_data            (rs2_data),
        .mem_data_in         (mem_data_in),
        .write_en            (write_en),
        .mem_data_out        (mem_data_out),
        .load_data_formatted (load_data_formatted)
    );

    // 14. Register File Write Data Mux (4-to-1)
    mux4 #(
        .WIDTH(32)
    ) u_rf_write_data_mux (
        .in0 (alu_out),
        .in1 (load_data_formatted),
        .in2 (adder_out),
        .in3 (imm),
        .sel (rf_sel),
        .out (rf_data_in)
    );

endmodule : datapath