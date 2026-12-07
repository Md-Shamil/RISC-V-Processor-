`timescale 1ns / 1ps

module urbana_top (
    input  logic        CLK_100MHZ, // 100 MHz onboard clock
    input  logic [15:0] SW,         // Slide switches
    output logic [15:0] LED,        // LEDs
    output logic [7:0]  D1_SEG,     // Left 7-segment display cathodes
    output logic [3:0]  D1_AN,      // Left 7-segment display anodes
    output logic [7:0]  D0_SEG,     // Right 7-segment display cathodes
    output logic [3:0]  D0_AN       // Right 7-segment display anodes
);

    // 1. Hardware Resets
    logic rst_n;
    assign rst_n = SW[0];

    // 2. Clock Divider (~100 Hz)
    logic cpu_clk;

    // Using your M1 clock_divider: 100MHz / (2 * 500,000) = 100 Hz
    clock_divider #(
        .DIVISOR(500000) 
    ) u_cpu_clk_div (
        .rst_n  (1'b1),        // Tie to 1 so the clock keeps pulsing visually
        .clk_in (CLK_100MHZ),
        .clk_out(cpu_clk)
    );

    // 3. Instantiate RISC-V System
    logic [31:0] pc;
    logic [31:0] mem_addr;
    logic [31:0] mem_data_out;
    logic [31:0] mem_data_in;
    logic [3:0]  write_en;
    logic        read_en;
    logic        memready;

    riscv_system u_system (
        .clk          (cpu_clk),
        .rst_n        (rst_n),
        .pc           (pc),
        .mem_addr     (mem_addr),
        .mem_data_out (mem_data_out),
        .mem_data_in  (mem_data_in),
        .write_en     (write_en),
        .read_en      (read_en),
        .memready     (memready)
    );

    // 4. Latch Last Written Memory Data
    logic [15:0] last_write_data;

    always_ff @(posedge cpu_clk or negedge rst_n) begin
        if (!rst_n) begin
            last_write_data <= 16'h0000;
        end else if ((|write_en) && memready) begin
            last_write_data <= mem_data_out[15:0];
        end
    end

    // 5. LED Assignments
    assign LED[0]  = cpu_clk;     // Will blink visibly at 100 Hz
    assign LED[1]  = rst_n;       
    assign LED[2]  = read_en;     
    assign LED[3]  = |write_en;   
    assign LED[4]  = memready;    
    assign LED[15:5] = 11'b0;

    // 6. Seven Segment Displays
    // Left Display (D1): Program Counter
    kw4281_driver driver_left (
        .rst_n        (1'b1), 
        .clk          (CLK_100MHZ), 
        .input_bcd    ({pc[15:12], pc[11:8], pc[7:4], pc[3:0]}), 
        .special      (4'b0000),     // Standard Hex output
        .special_type (8'b00000000), 
        .input_dots   (4'b1111),     // Decimal points OFF
        .an           (D1_AN), 
        .seg          (D1_SEG)
    );
    
    // Right Display (D0): Last Written Data
    kw4281_driver driver_right (
        .rst_n        (1'b1), 
        .clk          (CLK_100MHZ), 
        .input_bcd    ({last_write_data[15:12], last_write_data[11:8], last_write_data[7:4], last_write_data[3:0]}), 
        .special      (4'b0000),     // Standard Hex output
        .special_type (8'b00000000),
        .input_dots   (4'b1111),     // Decimal points OFF
        .an           (D0_AN), 
        .seg          (D0_SEG)
    );

endmodule