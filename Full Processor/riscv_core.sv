`timescale 1ns / 1ps

import riscv_pkg::*;

module riscv_core (
    input  logic        clk,
    input  logic        rst_n,

    // Memory System Bus Interface
    input  logic [31:0] mem_data_in,
    input  logic        memready,
    output logic [31:0] mem_addr,
    output logic [31:0] mem_data_out,
    output logic [3:0]  write_en,
    output logic        read_en
);

    // Internal Core Interconnect Signals
    logic [6:0]  opcode;
    logic [2:0]  funct3;
    logic [6:0]  funct7;
    instr_type_t instr_type;
    logic [2:0]  flags;

    logic        pc_write_en;
    logic        pc_src_sel;
    logic        pc_target_sel;
    logic        ir_write_en;
    logic        mem_addr_sel;
    logic        store_en;
    logic        alu_src_a_sel;
    logic        alu_src_b_sel;
    logic [3:0]  alu_op;
    logic        rf_write_en_n;
    logic [1:0]  rf_sel;
    logic        jalr_sel;

    // 1. Controller Instance
    controller u_controller (
        .clk           (clk),
        .rst_n         (rst_n),
        .opcode        (opcode),
        .funct3        (funct3),
        .funct7        (funct7),
        .instr_type    (instr_type),
        .flags         (flags),
        .memready      (memready),
        .pc_write_en   (pc_write_en),
        .pc_src_sel    (pc_src_sel),
        .pc_target_sel (pc_target_sel),
        .ir_write_en   (ir_write_en),
        .mem_addr_sel  (mem_addr_sel),
        .read_en       (read_en),
        .store_en      (store_en),
        .alu_src_a_sel (alu_src_a_sel),
        .alu_src_b_sel (alu_src_b_sel),
        .alu_op        (alu_op),
        .rf_write_en_n (rf_write_en_n),
        .rf_sel        (rf_sel),
        .jalr_sel      (jalr_sel)
    );

    // 2. Datapath Instance
    datapath u_datapath (
        .clk           (clk),
        .rst_n         (rst_n),
        .pc_write_en   (pc_write_en),
        .pc_src_sel    (pc_src_sel),
        .pc_target_sel (pc_target_sel),
        .ir_write_en   (ir_write_en),
        .mem_addr_sel  (mem_addr_sel),
        .alu_src_a_sel (alu_src_a_sel),
        .alu_src_b_sel (alu_src_b_sel),
        .alu_op        (alu_op),
        .rf_write_en_n (rf_write_en_n),
        .rf_sel        (rf_sel),
        .store_en      (store_en),
        .jalr_sel      (jalr_sel),
        .opcode        (opcode),
        .funct3        (funct3),
        .funct7        (funct7),
        .instr_type    (instr_type),
        .flags         (flags),
        .mem_data_in   (mem_data_in),
        .mem_addr      (mem_addr),
        .mem_data_out  (mem_data_out),
        .write_en      (write_en)
    );

endmodule : riscv_core