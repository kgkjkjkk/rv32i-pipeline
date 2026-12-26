`timescale 1ns/1ps
`include "rv32i_defs.vh"

module lsu_load_extract(
    input wire [31:0] addr,
    input wire [1:0] mem_size,
    input wire load_unsigned,
    input wire [31:0] rsp_rdata,
    output reg [3:0] rmask,
    output reg [31:0] load_value
);
    wire [7:0] lane_byte = rsp_rdata[8*addr[1:0] +: 8];
    wire [15:0] lane_half = addr[1] ? rsp_rdata[31:16] : rsp_rdata[15:0];

    always @* begin
        rmask = 0;
        load_value = 0;
        case (mem_size)
            `RV32I_SIZE_BYTE: begin
                rmask = 4'b0001 << addr[1:0];
                load_value = {{24{lane_byte[7] && !load_unsigned}},lane_byte};
            end
            `RV32I_SIZE_HALF: if (!addr[0]) begin
                rmask = addr[1] ? 4'b1100 : 4'b0011;
                load_value = {{16{lane_half[15] && !load_unsigned}},lane_half};
            end
            `RV32I_SIZE_WORD: if (addr[1:0] == 0) begin
                rmask = 4'hf;
                load_value = rsp_rdata;
            end
            default: begin rmask = 0; load_value = 0; end
        endcase
    end
endmodule
