`timescale 1ns/1ps
`include "rv32i_defs.vh"
module rv32i_branch_compare(input wire [31:0] rs1_value, rs2_value,
    input wire [2:0] branch_kind, output reg taken);
    always @* case (branch_kind)
        `RV32I_BR_EQ:  taken = rs1_value == rs2_value;
        `RV32I_BR_NE:  taken = rs1_value != rs2_value;
        `RV32I_BR_LT:  taken = $signed(rs1_value) < $signed(rs2_value);
        `RV32I_BR_GE:  taken = $signed(rs1_value) >= $signed(rs2_value);
        `RV32I_BR_LTU: taken = rs1_value < rs2_value;
        `RV32I_BR_GEU: taken = rs1_value >= rs2_value;
        default: taken = 1'b0;
    endcase
endmodule
