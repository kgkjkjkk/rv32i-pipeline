`timescale 1ns/1ps
`include "rv32i_defs.vh"

module rv32i_alu (
    input wire [31:0] a, b,
    input wire [3:0] alu_op,
    output reg [31:0] result
);
    always @* begin
        case (alu_op)
            `RV32I_ALU_ADD: result = a + b;
            `RV32I_ALU_SUB: result = a - b;
            `RV32I_ALU_AND: result = a & b;
            `RV32I_ALU_OR: result = a | b;
            `RV32I_ALU_XOR: result = a ^ b;
            `RV32I_ALU_SLL: result = a << b[4:0];
            `RV32I_ALU_SRL: result = a >> b[4:0];
            `RV32I_ALU_SRA: result = $signed(a) >>> b[4:0];
            `RV32I_ALU_SLT: result = {31'b0, $signed(a) < $signed(b)};
            `RV32I_ALU_SLTU: result = {31'b0, a < b};
            `RV32I_ALU_PASS_B: result = b;
            default: result = 32'd0; // Defensive value for disabled controls.
        endcase
    end
endmodule
