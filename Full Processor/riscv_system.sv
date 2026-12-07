`timescale 1ns / 1ps

module riscv_system (
    input  logic        clk,
    input  logic        rst_n,

    // Diagnostic/observability ports
    output logic [31:0] pc,
    output logic [31:0] mem_addr,
    output logic [31:0] mem_data_out,
    output logic [31:0] mem_data_in,
    output logic [3:0]  write_en,
    output logic        read_en,
    output logic        memready
);

    // 1. Processor Core Instance (Milestone 3)
    riscv_core u_core (
        .clk          (clk),
        .rst_n        (rst_n),
        .mem_data_in  (mem_data_in),
        .memready     (memready),
        .mem_addr     (mem_addr),
        .mem_data_out (mem_data_out),
        .write_en     (write_en),
        .read_en      (read_en)
    );

    // 2. Memory System Instance (Milestone 2)
    memsys u_memsys (
        .clk      (clk),
        .rst_n    (rst_n),
        .addr     (mem_addr[15:2]), // Word-aligned 14-bit address (drops byte offsets [1:0])
        .data_in  (mem_data_out),
        .read_en  (read_en),
        .write_en (write_en),
        .data_out (mem_data_in),
        .memready (memready)
    );

    // Expose PC for simulation and FPGA display logic
    assign pc = u_core.u_datapath.pc;

endmodule