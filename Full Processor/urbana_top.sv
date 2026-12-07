
`timescale 1ns / 1ps

module memsys (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [13:0] addr,
    input  logic [31:0] data_in,
    input  logic        read_en,
    input  logic [3:0]  write_en,
    output logic [31:0] data_out,
    output logic        memready
);

    logic active;
    logic bram_en;
    logic [3:0] bram_we;

    // Access BRAM only while a transaction is active
    // and completion has not yet been signalled.
    assign bram_en = active && !memready;
    assign bram_we = bram_en ? write_en : 4'b0000;

    data_sram u_sram (
        .clka  (clk),
        .ena   (bram_en),
        .wea   (bram_we),
        .addra (addr),
        .dina  (data_in),
        .douta (data_out)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active   <= 1'b0;
            memready <= 1'b0;
        end else begin
            // Default: memready is a one-cycle pulse.
            memready <= 1'b0;

            if (!active && (read_en || (|write_en))) begin
                // Accept the request.
                active <= 1'b1;
            end
            else if (active && !memready) begin
                // BRAM performs the operation on this clock edge.
                // For synchronous BRAM, its output becomes valid
                // after the edge, alongside memready.
                memready <= 1'b1;
            end
            else if (memready) begin
                // Transaction complete.
                active <= 1'b0;
            end
        end
    end

endmodule