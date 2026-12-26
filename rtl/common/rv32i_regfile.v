`timescale 1ns/1ps
module rv32i_regfile (
    input wire clk, cold_rst, rst,
    input wire [4:0] rs1, rs2,
    input wire rd_we,
    input wire [4:0] rd,
    input wire [31:0] rd_data,
    output wire [31:0] rs1_data, rs2_data
);
    reg [31:0] words [1:31];
    integer i;
    wire write_ok = rd_we && rd != 5'd0 && !cold_rst && !rst;

    always @(posedge clk) begin
        if (cold_rst || rst) begin
            for (i = 1; i < 32; i = i + 1)
                words[i] <= 32'd0;
        end else if (write_ok)
            words[rd] <= rd_data;
    end

    assign rs1_data = rs1 == 0 ? 32'd0 :
                      write_ok && rs1 == rd ? rd_data : words[rs1];
    assign rs2_data = rs2 == 0 ? 32'd0 :
                      write_ok && rs2 == rd ? rd_data : words[rs2];
endmodule
