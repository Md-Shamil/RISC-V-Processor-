`timescale 1ns / 1ps

module adder #(
    parameter int WIDTH = 32
) (
    input  logic [WIDTH-1:0] in_a,
    input  logic [WIDTH-1:0] in_b,
    output logic [WIDTH-1:0] sum
);

    assign sum = in_a + in_b;

endmodule