`timescale 1ns/1ps

module tb_alu;

    // Configurable bitwidth parameter matching the ALU specification[cite: 8]
    localparam int BW = 4;
    localparam int NUM_RANDOM_TESTS_PER_OP = 50;

    // DUT Signals[cite: 8, 9]
    logic [BW-1:0] in_a;
    logic [BW-1:0] in_b;
    logic [3:0]    opcode;
    logic [BW-1:0] out;
    logic [2:0]    flags;

    // Expected Reference Signals (Golden Model)
    logic [BW-1:0] exp_out;
    logic [2:0]    exp_flags;
    logic          exp_ovf, exp_neg, exp_zero;
    logic [$clog2(BW)-1:0] shamt;

    // Test Counters
    int pass_count  = 0;
    int fail_count  = 0;
    int total_count = 0;

    // Instantiate the ALU (DUT)[cite: 1, 10]
    alu #(
        .BW(BW)
    ) dut (
        .in_a   (in_a),
        .in_b   (in_b),
        .opcode (opcode),
        .out    (out),
        .flags  (flags)
    );

    // =========================================================================
    // Golden Reference Model (Computes expected output and flags)
    // =========================================================================
    function automatic void compute_expected(
        input  logic [BW-1:0] a,
        input  logic [BW-1:0] b,
        input  logic [3:0]    op,
        output logic [BW-1:0] expected_out,
        output logic [2:0]    expected_flags
    );
        logic ovf;
        logic neg;
        logic zero;
        logic [$clog2(BW)-1:0] shift_amt;

        shift_amt    = b[$clog2(BW)-1:0]; //[cite: 1, 9]
        expected_out = '0;
        ovf          = 1'b0;

        case (op)
            4'b0000: begin // ADD[cite: 9]
                expected_out = $signed(a) + $signed(b);
                // Overflow if both inputs have the same sign, but result has a different sign[cite: 9]
                ovf = (a[BW-1] == b[BW-1]) && (expected_out[BW-1] != a[BW-1]);
            end

            4'b0001: begin // SUB[cite: 9]
                expected_out = $signed(a) - $signed(b);
                // Overflow if inputs have different signs, and result sign differs from in_a[cite: 9]
                ovf = (a[BW-1] != b[BW-1]) && (expected_out[BW-1] != a[BW-1]);
            end

            4'b0010: begin // SLL (Logical left shift)[cite: 9]
                expected_out = a << shift_amt;
            end

            4'b0100: begin // SLT (Set less than - signed)[cite: 9]
                expected_out = ($signed(a) < $signed(b)) ? {{(BW-1){1'b0}}, 1'b1} : '0;
            end

            4'b0110: begin // SLTU (Set less than - unsigned)[cite: 9]
                expected_out = (a < b) ? {{(BW-1){1'b0}}, 1'b1} : '0;
            end

            4'b1000: begin // XOR[cite: 9]
                expected_out = a ^ b;
            end

            4'b1010: begin // SRL (Logical right shift)[cite: 9]
                expected_out = a >> shift_amt;
            end

            4'b1011: begin // SRA (Arithmetic right shift)[cite: 9]
                expected_out = $signed(a) >>> shift_amt;
            end

            4'b1100: begin // OR[cite: 9]
                expected_out = a | b;
            end

            4'b1110: begin // AND[cite: 9]
                expected_out = a & b;
            end

            4'b1111: begin // PASS B[cite: 9]
                expected_out = b;
            end

            default: begin // Opcodes not listed in the table give out = 0[cite: 9]
                expected_out = '0;
                ovf          = 1'b0;
            end
        endcase

        neg  = expected_out[BW-1];       // Asserted if result is negative[cite: 1, 9]
        zero = (expected_out == '0);     // Asserted if result is zero[cite: 1, 10]

        expected_flags = {ovf, neg, zero}; // Combined 3-bit output
    endfunction

    // =========================================================================
    // Verification Task (Applies inputs, waits, and checks DUT vs. Expected)
    // =========================================================================
    task automatic run_test(
        input logic [3:0]    test_op,
        input logic [BW-1:0] test_a,
        input logic [BW-1:0] test_b
    );
        opcode = test_op;
        in_a   = test_a;
        in_b   = test_b;

        #5; // Wait for combinational logic to settle

        compute_expected(in_a, in_b, opcode, exp_out, exp_flags);
        total_count++;

        if ((out === exp_out) && (flags === exp_flags)) begin
            pass_count++;
        end else begin
            fail_count++;
            $display("[FAIL] Time=%0t | OP=%4b | in_a=%4b (%0d) | in_b=%4b (%0d) | DUT: out=%4b, flags=%3b | EXP: out=%4b, flags=%3b",
                     $time, opcode, in_a, $signed(in_a), in_b, $signed(in_b), out, flags, exp_out, exp_flags);
        end

        #5;
    endtask

    // =========================================================================
    // Main Stimulus Process
    // =========================================================================
    initial begin
        $dumpfile("tb_alu.vcd");
        $dumpvars(0, tb_alu);

        $display("==========================================================");
        $display("          STARTING SELF-CHECKING ALU TESTBENCH            ");
        $display("==========================================================");

        // ---------------------------------------------------------------------
        // Phase 1: Directed Corner-Case & Exhaustive Sweep (for 4-bit ALU)
        // Checks every possible combination of opcode, in_a, and in_b
        // ---------------------------------------------------------------------
        $display("[INFO] Running Phase 1: Exhaustive Sweep across all opcodes and operands...");
        for (int op = 0; op < 16; op++) begin
            for (int a = 0; a < (1 << BW); a++) begin
                for (int b = 0; b < (1 << BW); b++) begin
                    run_test(op[3:0], a[BW-1:0], b[BW-1:0]);
                end
            end
        end

        // ---------------------------------------------------------------------
        // Phase 2: Randomized Testing (Satisfies Milestone 1 Task 2 & 3)
        // Uses SystemVerilog randomization functions across all opcodes[cite: 10]
        // ---------------------------------------------------------------------
        $display("[INFO] Running Phase 2: Randomized Stimuli ($urandom)...");
        for (int op = 0; op < 16; op++) begin
            for (int i = 0; i < NUM_RANDOM_TESTS_PER_OP; i++) begin
                run_test(op[3:0], $urandom_range(0, (1 << BW) - 1), $urandom_range(0, (1 << BW) - 1));
            end
        end

        // ---------------------------------------------------------------------
        // Final Test Summary Report
        // ---------------------------------------------------------------------
        $display("==========================================================");
        $display("                   TESTBENCH SUMMARY                      ");
        $display("==========================================================");
        $display(" Total Tests Run : %0d", total_count);
        $display(" Tests Passed    : %0d", pass_count);
        $display(" Tests Failed    : %0d", fail_count);
        $display("----------------------------------------------------------");

        if (fail_count == 0) begin
            $display(" STATUS          : ALL TESTS PASSED SUCCESSFULLY!");
        end else begin
            $display(" STATUS          : TESTBENCH FAILED WITH %0d ERRORS!", fail_count);
        end
        $display("==========================================================");

        $finish;
    end

endmodule