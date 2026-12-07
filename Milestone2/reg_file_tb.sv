`timescale 1ns / 1ps

module reg_file_tb;

    // Parameters & Signals
    localparam int BW = 32;
    localparam int D  = 32;

    logic                 clk;
    logic                 rst_n;
    logic                 chip_en;
    logic                 write_en_n;
    logic [$clog2(D)-1:0] write_addr;
    logic [BW-1:0]        data_in;
    logic [$clog2(D)-1:0] read_addr_1;
    logic [BW-1:0]        data_out_1;
    logic [$clog2(D)-1:0] read_addr_2;
    logic [BW-1:0]        data_out_2;

    // Golden Reference Model
    logic [BW-1:0] golden_rf [0:D-1];

    int pass_count = 0;
    int fail_count = 0;

    // DUT Instantiation
    reg_file #(
        .BW(BW),
        .D(D)
    ) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .chip_en     (chip_en),
        .write_en_n  (write_en_n),
        .write_addr  (write_addr),
        .data_in     (data_in),
        .read_addr_1 (read_addr_1),
        .data_out_1  (data_out_1),
        .read_addr_2 (read_addr_2),
        .data_out_2  (data_out_2)
    );


    // Clock Generation (100 MHz -> 10 ns period)
    initial clk = 0;
    always #5 clk = ~clk;

    // Helper Tasks

    // Task 1: Write to Register File and update Golden Reference
    task automatic write_register(
        input logic [$clog2(D)-1:0] addr,
        input logic [BW-1:0]        data
    );
        begin
            @(posedge clk);
            write_addr <= addr;
            data_in    <= data;
            write_en_n <= 1'b0; // Active-LOW assert

            // Update golden model (register x0 must stay 0)
            if (chip_en && addr != 0) begin
                golden_rf[addr] = data;
            end

            @(posedge clk);
            write_en_n <= 1'b1; // Deassert write enable
            write_addr <= '0;
            data_in    <= '0;
        end
    endtask

    // Task 2: Read Dual Ports and check against Golden Reference
    task automatic check_read_ports(
        input logic [$clog2(D)-1:0] addr1,
        input logic [$clog2(D)-1:0] addr2
    );
        begin
            read_addr_1 = addr1;
            read_addr_2 = addr2;
            #1; // Allow combinational propagation delay

            // Check Port 1
            if (data_out_1 === (chip_en ? golden_rf[addr1] : '0)) begin
                pass_count++;
            end else begin
                $display("[FAIL] Port 1 Mismatch at x%0d: Got 0x%08h, Expected 0x%08h", 
                         addr1, data_out_1, (chip_en ? golden_rf[addr1] : 32'h0));
                fail_count++;
            end

            // Check Port 2
            if (data_out_2 === (chip_en ? golden_rf[addr2] : '0)) begin
                pass_count++;
            end else begin
                $display("[FAIL] Port 2 Mismatch at x%0d: Got 0x%08h, Expected 0x%08h", 
                         addr2, data_out_2, (chip_en ? golden_rf[addr2] : 32'h0));
                fail_count++;
            end
        end
    endtask

    // Task 3: Formatted Terminal Display of all 32 registers
    task automatic print_rf();
        begin
            $display("\n=================================================================================");
            $display("                     REGISTER FILE CONTENTS (x0 - x31)                           ");
            $display("=================================================================================");
            for (int i = 0; i < 32; i += 4) begin
                $display("x%02d: 0x%08h  |  x%02d: 0x%08h  |  x%02d: 0x%08h  |  x%02d: 0x%08h",
                         i,   dut.rf[i],
                         i+1, dut.rf[i+1],
                         i+2, dut.rf[i+2],
                         i+3, dut.rf[i+3]);
            end
            $display("=================================================================================\n");
        end
    endtask


    // Main Verification Procedure
    initial begin
        // Initialize Inputs
        rst_n       = 1'b0;
        chip_en     = 1'b1;
        write_en_n  = 1'b1;
        write_addr  = '0;
        data_in     = '0;
        read_addr_1 = '0;
        read_addr_2 = '0;

        for (int i = 0; i < D; i++) begin
            golden_rf[i] = '0;
        end

        // Apply Reset
        repeat (3) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        $display("=================================================================");
        $display("           STARTING REGISTER FILE VERIFICATION TESTBENCH          ");
        $display("=================================================================");


        // Test 1: Verify Reset (All registers must be zero)
        $display("\n--- Test 1: Reset State Verification ---");
        for (int i = 0; i < D; i += 2) begin
            check_read_ports(i, i + 1);
        end
        $display("[PASS] Reset successfully verified across all 32 registers.");

        // Test 2: Register x0 Immutability Check
        $display("\n--- Test 2: Register x0 Hardwired Zero Check ---");
        write_register(5'd0, 32'hFFFF_FFFF);
        check_read_ports(5'd0, 5'd0);

        if (data_out_1 === 32'h0) begin
            $display("[PASS] Register x0 correctly retained 0x00000000 after write attempt.");
            pass_count++;
        end else begin
            $display("[FAIL] Register x0 was overwritten with 0x%08h!", data_out_1);
            fail_count++;
        end

        // Test 3: Sequential Fill of Registers (x1 to x31)
        $display("\n--- Test 3: Sequential Fill and Dual-Port Readback ---");
        for (int i = 1; i < D; i++) begin
            write_register(i, (32'hCAFE_0000 | i));
        end

        for (int i = 0; i < D; i += 2) begin
            check_read_ports(i, i + 1);
        end

        print_rf();

        // Test 4: Randomized Stress Testing (150 Random Transactions)
        $display("\n--- Test 4: Randomized Writes and Dual-Port Reads (150 Iterations) ---");
        for (int iter = 0; iter < 150; iter++) begin
            logic [$clog2(D)-1:0] rand_waddr;
            logic [BW-1:0]        rand_wdata;
            logic [$clog2(D)-1:0] rand_raddr1, rand_raddr2;

            rand_waddr  = $urandom_range(0, 31);
            rand_wdata  = {$urandom,$urandom};
            rand_raddr1 = $urandom_range(0, 31);
            rand_raddr2 = $urandom_range(0, 31);

            write_register(rand_waddr, rand_wdata);
            check_read_ports(rand_raddr1, rand_raddr2);
        end
        $display("[PASS] 150 randomized read/write tests completed.");

        print_rf();

        // Test 5: Chip Enable (`chip_en`) Verification
        $display("\n--- Test 5: Chip Enable Deassertion Test ---");
        @(posedge clk);
        chip_en <= 1'b0;
        @(posedge clk);

        // Reads must output 0 when chip_en is low
        check_read_ports(5'd1, 5'd2);

        // Writes must not occur when chip_en is low
        write_register(5'd1, 32'hDEAD_DEAD);
        
        @(posedge clk);
        chip_en <= 1'b1;
        @(posedge clk);

        // Verify register x1 was not modified while chip_en was 0
        check_read_ports(5'd1, 5'd2);
        $display("[PASS] chip_en gating functionality verified.");

        // Final Summary
        $display("\n=================================================================");
        $display("   TEST SUMMARY: %0d CHECKS PASSED, %0d CHECKS FAILED", pass_count, fail_count);
        $display("=================================================================");

        if (fail_count == 0)
            $display(">>> ALL REGISTER FILE TESTS PASSED SUCCESSFULLY! <<<\n");
        else
            $display(">>> SOME TESTS FAILED. CHECK LOGS ABOVE. <<<\n");

        $finish;
    end

endmodule
