`timescale 1ns/1ps
`include "rv32i_defs.vh"

module rv32i_decoder (
    input wire [31:0] instr,
    output reg legal, uses_rs1, uses_rs2,
    output wire reg_write,
    output wire [4:0] rs1, rs2, rd,
    output reg [2:0] imm_kind,
    output reg [3:0] alu_op,
    output reg [1:0] alu_src_a,
    output reg alu_src_b,
    output reg [1:0] wb_sel,
    output reg [2:0] branch_kind,
    output reg [1:0] jump_kind,
    output reg mem_read, mem_write, load_unsigned, fence,
    output reg [1:0] mem_size, system_kind
);
    wire [6:0] opcode = instr[6:0];
    wire [2:0] f3 = instr[14:12];
    wire [6:0] f7 = instr[31:25];
    assign rs1 = instr[19:15];
    assign rs2 = instr[24:20];
    assign rd = instr[11:7];
    assign reg_write = wb_sel != `RV32I_WB_NONE;

    always @* begin
        legal = 0;
        uses_rs1 = 0;
        uses_rs2 = 0;
        imm_kind = `RV32I_IMM_NONE;
        alu_op = `RV32I_ALU_ADD;
        alu_src_a = `RV32I_SRC_A_RS1;
        alu_src_b = `RV32I_SRC_B_RS2;
        wb_sel = `RV32I_WB_NONE;
        branch_kind = `RV32I_BR_NONE;
        jump_kind = `RV32I_JUMP_NONE;
        mem_read = 0;
        mem_write = 0;
        load_unsigned = 0;
        fence = 0;
        mem_size = `RV32I_SIZE_BYTE;
        system_kind = `RV32I_SYS_NONE;

        case (opcode)
            `RV32I_OPCODE_LUI, `RV32I_OPCODE_AUIPC: begin
                legal = 1;
                imm_kind = `RV32I_IMM_U;
                alu_src_a = opcode == `RV32I_OPCODE_LUI ? `RV32I_SRC_A_ZERO : `RV32I_SRC_A_PC;
                alu_src_b = `RV32I_SRC_B_IMM;
                alu_op = opcode == `RV32I_OPCODE_LUI ? `RV32I_ALU_PASS_B : `RV32I_ALU_ADD;
                wb_sel = `RV32I_WB_ALU;
            end
            `RV32I_OPCODE_JAL, `RV32I_OPCODE_JALR: begin
                if (opcode == `RV32I_OPCODE_JAL || f3 == 0) begin
                    legal = 1;
                    uses_rs1 = opcode == `RV32I_OPCODE_JALR;
                    jump_kind = uses_rs1 ? `RV32I_JUMP_JALR : `RV32I_JUMP_JAL;
                    imm_kind = uses_rs1 ? `RV32I_IMM_I : `RV32I_IMM_J;
                    alu_src_a = uses_rs1 ? `RV32I_SRC_A_RS1 : `RV32I_SRC_A_PC;
                    alu_src_b = `RV32I_SRC_B_IMM;
                    wb_sel = `RV32I_WB_LINK;
                end
            end
            `RV32I_OPCODE_BRANCH: begin
                case (f3)
                    3'd0: branch_kind = `RV32I_BR_EQ;
                    3'd1: branch_kind = `RV32I_BR_NE;
                    3'd4: branch_kind = `RV32I_BR_LT;
                    3'd5: branch_kind = `RV32I_BR_GE;
                    3'd6: branch_kind = `RV32I_BR_LTU;
                    3'd7: branch_kind = `RV32I_BR_GEU;
                    default: branch_kind = `RV32I_BR_NONE;
                endcase
                if (branch_kind != `RV32I_BR_NONE) begin
                    legal = 1; uses_rs1 = 1; uses_rs2 = 1;
                    imm_kind = `RV32I_IMM_B;
                end
            end
            `RV32I_OPCODE_LOAD, `RV32I_OPCODE_STORE: begin
                case (f3)
                    0,1,2: legal = 1;
                    4,5: legal = opcode == `RV32I_OPCODE_LOAD;
                    default: legal = 0;
                endcase
                if (legal) begin
                    mem_read = opcode == `RV32I_OPCODE_LOAD;
                    mem_write = !mem_read;
                    uses_rs1 = 1;
                    uses_rs2 = mem_write;
                    imm_kind = mem_read ? `RV32I_IMM_I : `RV32I_IMM_S;
                    alu_src_b = `RV32I_SRC_B_IMM;
                    wb_sel = mem_read ? `RV32I_WB_LOAD : `RV32I_WB_NONE;
                    load_unsigned = f3[2];
                    mem_size = f3[1:0];
                end
            end
            `RV32I_OPCODE_OP, `RV32I_OPCODE_OP_IMM: begin
                // Non-shift immediates use bits 31:25 as data.
                if ((opcode == `RV32I_OPCODE_OP_IMM && f3 != 1 && f3 != 5) ||
                    f7 == 0 || (f7 == 7'h20 &&
                        (f3 == 5 || (opcode == `RV32I_OPCODE_OP && f3 == 0)))) begin
                    legal = 1;
                    uses_rs1 = 1;
                    uses_rs2 = opcode == `RV32I_OPCODE_OP;
                    if (!uses_rs2) begin
                        alu_src_b = `RV32I_SRC_B_IMM;
                        imm_kind = (f3 == 1 || f3 == 5) ? `RV32I_IMM_SHAMT : `RV32I_IMM_I;
                    end
                    wb_sel = `RV32I_WB_ALU;
                    case (f3)
                        0: alu_op = uses_rs2 && f7 == 7'h20 ? `RV32I_ALU_SUB : `RV32I_ALU_ADD;
                        1: alu_op = `RV32I_ALU_SLL;
                        2: alu_op = `RV32I_ALU_SLT;
                        3: alu_op = `RV32I_ALU_SLTU;
                        4: alu_op = `RV32I_ALU_XOR;
                        5: alu_op = f7 == 7'h20 ? `RV32I_ALU_SRA : `RV32I_ALU_SRL;
                        6: alu_op = `RV32I_ALU_OR;
                        7: alu_op = `RV32I_ALU_AND;
                    endcase
                end
            end
            `RV32I_OPCODE_MISC_MEM: if (f3 == 0) begin
                legal = 1;
                fence = 1;
            end
            `RV32I_OPCODE_SYSTEM: begin
                case (instr)
                    32'h00000073: begin legal = 1; system_kind = `RV32I_SYS_ECALL; end
                    32'h00100073: begin legal = 1; system_kind = `RV32I_SYS_EBREAK; end
                endcase
            end
        endcase
    end
endmodule
