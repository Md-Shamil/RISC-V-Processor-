`timescale 1ns / 1ps

module reg_file #(
    parameter int BW = 32,      // Bit Width (32-bit registers)
    parameter int D  = 32       // Depth (32 registers, x0 to x31)
) (
    input  logic                   clk,
    input  logic                   rst_n,

    // Control Signals
    input  logic                   chip_en,       // Tied to 1'b1 in datapath
    input  logic                   write_en_n,    // Active-LOW write enable

    // Write Port
    input  logic [$clog2(D)-1:0]   write_addr,    // rd [4:0]
    input  logic [BW-1:0]          data_in,       // Data to write into rd

    // Read Port 1
    input  logic [$clog2(D)-1:0]   read_addr_1,   // rs1 [4:0]
    output logic [BW-1:0]          data_out_1,    // rs1_data

    // Read Port 2
    input  logic [$clog2(D)-1:0]   read_addr_2,   // rs2 [4:0]
    output logic [BW-1:0]          data_out_2     // rs2_data
);

    // 32 registers of 32 bits each
    logic [BW-1:0] rf [0:D-1];

    // 1. Asynchronous / Combinational Reads
    // Register x0 is hardwired to 0. Any read from address 0 returns 0.
    always_comb begin
        if (!chip_en) begin
            data_out_1 = '0;
            data_out_2 = '0;
        end else begin
            data_out_1 = (read_addr_1 == '0) ? '0 : rf[read_addr_1];
            data_out_2 = (read_addr_2 == '0) ? '0 : rf[read_addr_2];
        end
    end

    // 2. Synchronous Writes (Active-LOW write_en_n)
    // Writes occur on rising clock edge.
    // Writes to register x0 (write_addr == 0) are discarded.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < D; i++) begin
                rf[i] <= '0;
            end
        end else if (chip_en && !write_en_n) begin
            if (write_addr != '0) begin
                rf[write_addr] <= data_in;
            end
        end
    end

endmodule
