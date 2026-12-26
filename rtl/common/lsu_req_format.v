`timescale 1ns/1ps
`include "rv32i_defs.vh"

module lsu_req_format(
    input wire [31:0] addr,
    input wire [1:0] mem_size,
    input wire mem_write,
    input wire [31:0] store_value,
    output reg size_invalid, misaligned,
    output reg [3:0] wstrb,
    output reg [31:0] wdata
);
    always @* begin
        size_invalid = 0;
        misaligned = 0;
        wstrb = 0;
        wdata = 0;
        case (mem_size)
            `RV32I_SIZE_BYTE: if (mem_write) begin
                wstrb = 4'b0001 << addr[1:0];
                wdata = {24'b0,store_value[7:0]} << {addr[1:0],3'b000};
            end
            `RV32I_SIZE_HALF: begin
                misaligned = addr[0];
                if (mem_write && !misaligned) begin
                    wstrb = addr[1] ? 4'b1100 : 4'b0011;
                    wdata = addr[1] ? {store_value[15:0],16'b0} : {16'b0,store_value[15:0]};
                end
            end
            `RV32I_SIZE_WORD: begin
                misaligned = |addr[1:0];
                if (mem_write && !misaligned) begin
                    wstrb = 4'hf;
                    wdata = store_value;
                end
            end
            default: size_invalid = 1;
        endcase
    end
endmodule
