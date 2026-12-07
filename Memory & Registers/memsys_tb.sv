`timescale 1ns / 1ps

module memsys_tb;

    // =========================================================================
    // Signals
    // =========================================================================
    logic        clk;
    logic        rst_n;
    logic [13:0] addr;
    logic [31:0] data_in;
    logic        read_en;
    logic [3:0]  write_en;
    logic [31:0] data_out;
    logic        mem_ready;

    int pass_count = 0;
    int fail_count = 0;

    // =========================================================================
    // Device Under Test (DUT)
    // =========================================================================
    memsys dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .addr      (addr),
        .data_in   (data_in),
        .read_en   (read_en),
        .write_en  (write_en),
        .data_out  (data_out),
        .mem_ready (mem_ready)
    );

    // =========================================================================
    // Clock Generation (100 MHz -> 10 ns period)
    // =========================================================================
    initial clk = 0;
    always #5 clk = ~clk;

    // =========================================================================
    // Helper Tasks for Handshake Bus Operations
    // =========================================================================

    // Task: Write a word or sub-word using byte-enables
    task automatic mem_write(
        input logic [13:0] target_addr,
        input logic [31:0] write_data,
        input logic [3:0]  byte_en
    );
        begin
            @(posedge clk);
            addr     <= target_addr;
            data_in  <= write_data;
            write_en <= byte_en;
            read_en  <= 1'b0;

            // Wait for handshake
            @(posedge clk);
            while (!mem_ready) begin
                @(posedge clk);
            end

            // Release bus on the clock edge mem_ready is observed
            addr     <= '0;
            data_in  <= '0;
            write_en <= 4'b0000;
        end
    endtask

    // Task: Read a word and verify expected data
    task automatic mem_read_check(
        input logic [13:0] target_addr,
        input logic [31:0] expected_data
    );
        int pulse_width;
        begin
            @(posedge clk);
            addr     <= target_addr;
            read_en  <= 1'b1;
            write_en <= 4'b0000;

            // Wait until mem_ready asserts
            @(posedge clk);
            while (!mem_ready) begin
                @(posedge clk);
            end

            // Sample data at the assertion of mem_ready
            if (data_out === expected_data) begin
                $display("[PASS] Read Addr=0x%04h | Got: 0x%08h | Expected: 0x%08h", target_addr, data_out, expected_data);
                pass_count++;
            end else begin
                $display("[FAIL] Read Addr=0x%04h | Got: 0x%08h | Expected: 0x%08h", target_addr, data_out, expected_data);
                fail_count++;
            end

            // Verify that mem_ready stays high for only 1 clock cycle
            pulse_width = 1;
            read_en <= 1'b0;
            addr    <= '0;

            @(posedge clk);
            if (mem_ready) begin
                $display("[FAIL] mem_ready did not clear after 1 cycle!");
                fail_count++;
            end else begin
                pass_count++;
            end
        end
    endtask

    // =========================================================================
    // Test Sequence
    // =========================================================================
    initial begin
        // 1. Initialize Inputs
        rst_n    = 1'b0;
        addr     = '0;
        data_in  = '0;
        read_en  = 1'b0;
        write_en = 4'b0000;

        // Apply Reset for 3 clock cycles
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        $display("=================================================");
        $display("   STARTING MEMSYS TESTBENCH VERIFICATION        ");
        $display("=================================================");

        // ---------------------------------------------------------------------
        // Test 1: Full Word Write and Readback
        // ---------------------------------------------------------------------
        $display("\n--- Test 1: Full Word Write and Readback ---");
        mem_write(14'h0010, 32'hDEADBEEF, 4'b1111);
        mem_read_check(14'h0010, 32'hDEADBEEF);

        mem_write(14'h0024, 32'h12345678, 4'b1111);
        mem_read_check(14'h0024, 32'h12345678);

        // ---------------------------------------------------------------------
        // Test 2: Sub-Word Byte Lane Writes (Byte Enables)
        // ---------------------------------------------------------------------
        $display("\n--- Test 2: Sub-Word Byte Lane Writes ---");
        // Start with known base pattern
        mem_write(14'h0050, 32'hAAAA_AAAA, 4'b1111);
        mem_read_check(14'h0050, 32'hAAAA_AAAA);

        // Modify only Byte 0 (bits [7:0]) with 0x55
        mem_write(14'h0050, 32'h0000_0055, 4'b0001);
        mem_read_check(14'h0050, 32'hAAAA_AA55);

        // Modify only Byte 2 (bits [23:16]) with 0x33
        mem_write(14'h0050, 32'h0033_0000, 4'b0100);
        mem_read_check(14'h0050, 32'hAA33_AA55);

        // Modify upper halfword (Bytes 3 & 2) with 0xC0DE
        mem_write(14'h0050, 32'hC0DE_0000, 4'b1100);
        mem_read_check(14'h0050, 32'hC0DE_AA55);

        // ---------------------------------------------------------------------
        // Test 3: Multiple Consecutive Addresses
        // ---------------------------------------------------------------------
        $display("\n--- Test 3: Sequential Address Read/Write ---");
        for (int i = 0; i < 4; i++) begin
            mem_write(14'h0100 + i, 32'h1000_0000 + (i * 32'h1111_1111), 4'b1111);
        end

        for (int i = 0; i < 4; i++) begin
            mem_read_check(14'h0100 + i, 32'h1000_0000 + (i * 32'h1111_1111));
        end

        // ---------------------------------------------------------------------
        // Test 4: Idle Stability (Ensure no unexpected pulses)
        // ---------------------------------------------------------------------
        $display("\n--- Test 4: Bus Idle Check ---");
        repeat (5) @(posedge clk);
        if (mem_ready !== 1'b0) begin
            $display("[FAIL] mem_ready asserted unexpectedly during IDLE!");
            fail_count++;
        end else begin
            $display("[PASS] mem_ready stayed low during IDLE.");
            pass_count++;
        end

        // ---------------------------------------------------------------------
        // Final Summary
        // ---------------------------------------------------------------------
        $display("\n=================================================");
        $display("   TEST SUMMARY: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("=================================================");

        if (fail_count == 0)
            $display(">>> ALL MEMSYS TESTS PASSED SUCCESSFULLY! <<<\n");
        else
            $display(">>> SOME TESTS FAILED. CHECK LOG ABOVE. <<<\n");

        $finish;
    end

endmodule
