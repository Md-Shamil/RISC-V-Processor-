`timescale 1ns / 1ps

module lsu_align (
    input  logic [2:0]  funct3,               // Instruction funct3[2:0]
    input  logic [1:0]  alu_out_offset,       // alu_out[1:0] (Byte offset in 32-bit word)
    input  logic        store_en,             // Asserted during Store EXECUTE 2
    input  logic [31:0] rs2_data,             // Data from Register File to store
    input  logic [31:0] mem_data_in,          // Raw 32-bit word read from Memory System

    output logic [3:0]  write_en,             // 4-bit byte-enable mask to Memory System
    output logic [31:0] mem_data_out,         // Formatted & shifted data sent to Memory
    output logic [31:0] load_data_formatted   // Extracted & extended data to RF Write Mux
);

    // 1. STORE PATH (Active only when store_en == 1)
    // Translates funct3 and alu_out_offset into a 4-bit byte enable mask
    // and places the store data onto the appropriate byte lanes.
    always_comb begin
        if (!store_en) begin
            // Safeguard: Never issue write pulses unless explicitly in Store EXECUTE 2
            write_en     = 4'b0000;
            mem_data_out = 32'b0;
        end else begin
            case (funct3[1:0])
                // SB: Store Byte (funct3 = 3'b000)
                2'b00: begin
                    case (alu_out_offset)
                        2'b00: begin
                            write_en     = 4'b0001;
                            mem_data_out = {24'b0, rs2_data[7:0]};
                        end
                        2'b01: begin
                            write_en     = 4'b0010;
                            mem_data_out = {16'b0, rs2_data[7:0], 8'b0};
                        end
                        2'b10: begin
                            write_en     = 4'b0100;
                            mem_data_out = {8'b0, rs2_data[7:0], 16'b0};
                        end
                        2'b11: begin
                            write_en     = 4'b1000;
                            mem_data_out = {rs2_data[7:0], 24'b0};
                        end
                    endcase
                end

                // SH: Store Halfword (funct3 = 3'b001)
                2'b01: begin
                    if (alu_out_offset[1] == 1'b0) begin
                        // Lower halfword (Bytes 1:0)
                        write_en     = 4'b0011;
                        mem_data_out = {16'b0, rs2_data[15:0]};
                    end else begin
                        // Upper halfword (Bytes 3:2)
                        write_en     = 4'b1100;
                        mem_data_out = {rs2_data[15:0], 16'b0};
                    end
                end

                // SW: Store Word (funct3 = 3'b010)
                2'b10: begin
                    write_en     = 4'b1111;
                    mem_data_out = rs2_data;
                end

                default: begin
                    write_en     = 4'b0000;
                    mem_data_out = 32'b0;
                end
            endcase
        end
    end

    // 2. LOAD PATH (Extracts byte/halfword and sign- or zero-extends)
    // Formats raw memory data into a clean 32-bit register value based on funct3.
    always_comb begin
        case (funct3)
            // LB: Load Byte (Signed, funct3 = 3'b000)
            3'b000: begin
                case (alu_out_offset)
                    2'b00: load_data_formatted = {{24{mem_data_in[7]}},  mem_data_in[7:0]};
                    2'b01: load_data_formatted = {{24{mem_data_in[15]}}, mem_data_in[15:8]};
                    2'b10: load_data_formatted = {{24{mem_data_in[23]}}, mem_data_in[23:16]};
                    2'b11: load_data_formatted = {{24{mem_data_in[31]}}, mem_data_in[31:24]};
                endcase
            end

            // LBU: Load Byte Unsigned (Zero-extended, funct3 = 3'b100)
            3'b100: begin
                case (alu_out_offset)
                    2'b00: load_data_formatted = {24'b0, mem_data_in[7:0]};
                    2'b01: load_data_formatted = {24'b0, mem_data_in[15:8]};
                    2'b10: load_data_formatted = {24'b0, mem_data_in[23:16]};
                    2'b11: load_data_formatted = {24'b0, mem_data_in[31:24]};
                endcase
            end

            // LH: Load Halfword (Signed, funct3 = 3'b001)
            3'b001: begin
                if (alu_out_offset[1] == 1'b0)
                    load_data_formatted = {{16{mem_data_in[15]}}, mem_data_in[15:0]};
                else
                    load_data_formatted = {{16{mem_data_in[31]}}, mem_data_in[31:16]};
            end

            // LHU: Load Halfword Unsigned (Zero-extended, funct3 = 3'b101)
            3'b101: begin
                if (alu_out_offset[1] == 1'b0)
                    load_data_formatted = {16'b0, mem_data_in[15:0]};
                else
                    load_data_formatted = {16'b0, mem_data_in[31:16]};
            end

            // LW: Load Word (Full 32-bit, funct3 = 3'b010)
            3'b010: begin
                load_data_formatted = mem_data_in;
            end

            default: begin
                load_data_formatted = 32'b0;
            end
        endcase
    end

endmodule