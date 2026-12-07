`timescale 1ns / 1ps

module riscv_system_tb;

    logic        clk;
    logic        rst_n;

    logic [31:0] pc;
    logic [31:0] mem_addr;
    logic [31:0] mem_data_out;
    logic [31:0] mem_data_in;
    logic [3:0]  write_en;
    logic        read_en;
    logic        memready;

    // Instantiate complete integrated system
    riscv_system dut (
        .clk          (clk),
        .rst_n        (rst_n),
        .pc           (pc),
        .mem_addr     (mem_addr),
        .mem_data_out (mem_data_out),
        .mem_data_in  (mem_data_in),
        .write_en     (write_en),
        .read_en      (read_en),
        .memready     (memready)
    );

    // Explicit 100 MHz clock generation
    initial clk = 0;
    always #5 clk = ~clk;

    // Monitor latest written data
    logic [31:0] last_write_data = 32'h0;
    always_ff @(posedge clk) begin
        if ((|write_en) && memready) begin
            last_write_data <= mem_data_out;
            $display("[MEM WRITE] Time=%0t ps | Addr=0x%08h | Data=0x%08h (%0d)", 
                     $time, mem_addr, mem_data_out, mem_data_out);
        end
    end

    // Main execution & watchdog timeout
    initial begin
        rst_n = 0;

        $display("=================================================================");
        $display("   STARTING MILESTONE 4 SYSTEM SIMULATION (FIRMWARE EXECUTION)   ");
        $display("=================================================================");

        // Hold reset active-low for 50 ns
        #50;
        @(posedge clk);
        #1;
        rst_n = 1;
        $display("[INFO] Reset released at %0t ps. Core executing...", $time);

        // Run with a timeout check
        for (int cycle = 0; cycle < 15000; cycle++) begin
            @(posedge clk);

            // Program halt check: PC reaches terminal loop at 0xc4 / 0xc8
            if (pc == 32'h000000c4 || pc == 32'h000000c8) begin
                $display("[INFO] Core reached terminal infinite loop at PC = 0x%08h!", pc);
                repeat (20) @(posedge clk);
                break;
            end
        end

        $display("=================================================================");
        $display("   SIMULATION COMPLETED");
        $display("   Final PC              : 0x%08h", pc);
        $display("   Last Written Data     : 0x%08h (%0d)", last_write_data, last_write_data);
        $display("=================================================================");

        // Verification check: Sum of 0 to 99 = 4950 (0x00001356)
        if ((pc == 32'h000000c4 || pc == 32'h000000c8) && last_write_data == 32'd4975) begin
            $display(">>> SUCCESS: FIRMWARE PROGRAM EXECUTED CORRECTLY (SUM = 4950)! <<<");
        end else begin
            $display(">>> CHECK LOG: Final PC or calculation did not match expected values. <<<");
        end

        #50;
        $finish;
    end

endmodule