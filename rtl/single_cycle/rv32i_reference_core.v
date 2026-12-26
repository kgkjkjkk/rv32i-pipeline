`timescale 1ns/1ps
`include "rv32i_defs.vh"

module rv32i_reference_core (
    input wire clk, cold_rst, rst, imem_req_ready, imem_rsp_valid, imem_rsp_error, dmem_req_ready, dmem_rsp_valid, dmem_rsp_error,
    input wire [31:0] imem_rsp_rdata, dmem_rsp_rdata,
    output wire imem_req_valid, imem_rsp_ready, dmem_req_valid, dmem_req_write, dmem_rsp_ready, commit_valid, commit_rd_we, commit_mem_valid, commit_mem_write, trap_valid, halted,
    output wire [1:0] dmem_req_size, commit_mem_size,
    output wire [3:0] dmem_req_wstrb, commit_mem_rmask, commit_mem_wmask, trap_cause,
    output wire [4:0] commit_rd,
    output wire [31:0] imem_req_addr, dmem_req_addr, dmem_req_wdata, trace_epoch, commit_pc, commit_next_pc, commit_instr, commit_rd_data, commit_mem_addr, commit_mem_rdata, commit_mem_wdata, trap_pc, trap_instr, trap_tval,
    output wire [63:0] commit_order, trap_order
);
    localparam FETCH=3'd0, DECODE=3'd1, EXECUTE=3'd2, COMMIT=3'd3,
               REPORT_FAULT=3'd4, STOPPED=3'd5, MEMORY=3'd6;
    reg [2:0] state;
    reg [63:0] order_count;
    reg [31:0] epoch_count, token_pc, token_instr, fault_value;
    reg [3:0] fault_code;
    reg [31:0] operand_a, operand_b, wb_value;
    reg [3:0] operation;
    reg [4:0] token_rd;

    reg [2:0] token_branch;
    reg [31:0] e_imm;
    wire taken;
    wire d_old_busy;
    wire fetch_kill=1'b0;
    reg [1:0] jump_kind;
    wire [1:0] decoded_jump;
    wire redirect=state==EXECUTE && (taken || jump_kind!=`RV32I_JUMP_NONE) && !rst && !cold_rst;
    wire [31:0] e_pc=token_pc, e_rs1=operand_a;
    wire fetch_enable=state==FETCH, f_take=state==DECODE;
    `include "rv32i_pc_fetch.vh"

    wire legal, reg_write, src_b;
    wire decoded_read, decoded_write, decoded_unsigned, decoded_fence;
    wire [1:0] decoded_size;
    wire [1:0] src_a, wb_sel, sys;
    wire [2:0] imm_kind, branch_kind;
    rv32i_branch_compare cmp(.rs1_value(operand_a),.rs2_value(operand_b),
        .branch_kind(token_branch),.taken(taken));
    wire [3:0] alu_op;
    wire [4:0] rs1, rs2, rd;
    wire [31:0] rs1_data, rs2_data, imm, alu_result;
    rv32i_decoder decoder(.instr(f_instr),.legal(legal),.reg_write(reg_write),
        .rs1(rs1),.rs2(rs2),.rd(rd),.alu_src_a(src_a),.alu_src_b(src_b),
        .alu_op(alu_op),.imm_kind(imm_kind),.wb_sel(wb_sel),.system_kind(sys),
        .branch_kind(branch_kind),.jump_kind(decoded_jump),.mem_read(decoded_read),
        .mem_write(decoded_write),.mem_size(decoded_size),.load_unsigned(decoded_unsigned),
        .fence(decoded_fence));
    rv32i_immgen immgen(.instr(f_instr),.imm_kind(imm_kind),.imm(imm));
    rv32i_regfile rf(.clk(clk),.cold_rst(cold_rst),.rst(rst),.rs1(rs1),.rs2(rs2),
        .rd_we(commit_rd_we),.rd(commit_rd),.rd_data(commit_rd_data),
        .rs1_data(rs1_data),.rs2_data(rs2_data));
    rv32i_alu alu(.a(operand_a),.b(operand_b),.alu_op(operation),.result(alu_result));

    // In ISA_MATRIX, precisely the 21 basic datapath rows use WB_ALU.
    wire executable = legal && ((reg_write && wb_sel == `RV32I_WB_ALU) ||
                                branch_kind != `RV32I_BR_NONE || decoded_jump != `RV32I_JUMP_NONE ||
                                decoded_read || decoded_write || decoded_fence);
    assign commit_valid = state==COMMIT && !rst && !cold_rst;
    assign commit_rd_we = commit_valid && token_rd!=0;
    assign commit_rd = commit_rd_we ? token_rd : 5'd0;
    assign commit_rd_data = commit_rd_we ? wb_value : 32'd0;
    assign commit_pc = token_pc;
    assign commit_next_pc = next_pc;
    assign commit_instr = token_instr;
    assign commit_order = order_count;
    assign trace_epoch = epoch_count;
    assign trap_valid = state==REPORT_FAULT && !rst && !cold_rst;
    assign halted = state==STOPPED;
    assign trap_pc = token_pc;
    assign trap_instr = token_instr;
    assign trap_cause = fault_code;
    assign trap_tval = fault_value;
    assign trap_order = order_count;

    reg m_mem_read, m_mem_write, m_load_unsigned;
    reg [1:0] m_mem_size;
    reg [31:0] store_value;
    // One live instruction: EX operands/attributes remain locked throughout MEMORY.
    wire [31:0] m_addr=alu_result;
    wire [31:0] m_wdata;
    wire [3:0] m_wstrb;
    wire size_invalid, misaligned;
    lsu_req_format format_req(m_addr,m_mem_size,m_mem_write,store_value,
                              size_invalid,misaligned,m_wstrb,m_wdata);
    wire m_valid=state==MEMORY, m_legal=1'b1, older_kill=1'b0;
    wire restart_block=restart_pending, w_valid=state==COMMIT || state==REPORT_FAULT;
    wire w_accept=!rst && !cold_rst && !halted && !w_valid;
    // Misaligned EX goes straight to REPORT_FAULT; MEMORY only gets qualified tokens.
    wire m_fault_valid=1'b0;
    wire [3:0] m_fault_cause=0;
    wire [31:0] m_fault_tval=0;
    `include "rv32i_dmem_transaction.vh"
    assign d_old_busy=d_busy;
    reg [107:0] mem_trace;
    assign {commit_mem_valid,commit_mem_write,commit_mem_addr,commit_mem_size,
            commit_mem_rmask,commit_mem_wmask,commit_mem_rdata,commit_mem_wdata} =
            commit_valid ? mem_trace : 108'b0;

    always @(posedge clk) begin
        if (cold_rst) begin
            order_count <= 0;
            epoch_count <= 0;
        end else if (!rst && restart_pending && !offered && !sent && !d_busy) begin
            epoch_count <= epoch_count + 1'b1;
            order_count <= 0;
        end else if (commit_valid)
            order_count <= order_count + 1'b1;
    end

    always @(posedge clk) begin
        if (cold_rst || rst) begin
            state <= FETCH;
            token_branch <= `RV32I_BR_NONE; jump_kind <= `RV32I_JUMP_NONE; e_imm <= 0;
            token_pc <= 0; token_instr <= 0; token_rd <= 0;
            fault_code <= 0; fault_value <= 0;
            operand_a <= 0; operand_b <= 0; operation <= `RV32I_ALU_ADD;
            wb_value <= 0;
            m_mem_read <= 0; m_mem_write <= 0; m_load_unsigned <= 0;
            m_mem_size <= 0; store_value <= 0; mem_trace <= 0;
        end else case (state)
            FETCH: if (f_valid) state <= DECODE;
            DECODE: begin
                mem_trace <= 0;
                token_pc <= f_pc;
                token_instr <= f_instr;
                if (f_fault_valid) begin
                    fault_code <= f_fault_cause;
                    fault_value <= f_fault_tval;
                    state <= REPORT_FAULT;
                end else if (!executable) begin
                    // Illegal encodings and the two stopping SYSTEM instructions.
                    fault_code <= sys==`RV32I_SYS_ECALL ? `RV32I_TRAP_ECALL :
                                  sys==`RV32I_SYS_EBREAK ? `RV32I_TRAP_EBREAK : `RV32I_TRAP_ILLEGAL;
                    fault_value <= sys==`RV32I_SYS_NONE ? f_instr : 32'd0;
                    state <= REPORT_FAULT;
                end else begin
                    token_rd <= reg_write ? rd : 5'd0;
                    m_mem_read <= decoded_read; m_mem_write <= decoded_write;
                    m_mem_size <= decoded_size; m_load_unsigned <= decoded_unsigned;
                    store_value <= rs2_data;
                    token_branch <= branch_kind;
                    jump_kind <= decoded_jump;
                    e_imm <= imm;
                    operand_a <= src_a==`RV32I_SRC_A_PC ? f_pc :
                                 src_a==`RV32I_SRC_A_ZERO ? 32'd0 : rs1_data;
                    operand_b <= src_b==`RV32I_SRC_B_IMM ? imm : rs2_data;
                    operation <= alu_op;
                    state <= EXECUTE;
                end
            end
            EXECUTE: if (target_misaligned) begin
                fault_code <= `RV32I_TRAP_INSTR_MISALIGNED;
                fault_value <= target_pc;
                state <= REPORT_FAULT;
            end else if (m_mem_read || m_mem_write) begin
                if (misaligned) begin
                    fault_code <= m_mem_write ? `RV32I_TRAP_STORE_MISALIGNED : `RV32I_TRAP_LOAD_MISALIGNED;
                    fault_value <= m_addr;
                    state <= REPORT_FAULT;
                end else state <= MEMORY;
            end else begin
                // A FENCE reaches EX only after every older instruction retired.
                // The next fetch remains disabled until its own COMMIT edge.
                wb_value <= jump_kind!=`RV32I_JUMP_NONE ? link_value : alu_result;
                state <= COMMIT;
            end
            MEMORY: if (d_to_w) begin
                if (d_fault) begin
                    fault_code <= d_cause; fault_value <= d_tval; state <= REPORT_FAULT;
                end else begin
                    mem_trace <= {d_mem_ok,d_out_write,d_out_addr,d_out_size,d_read_mask,
                                  d_write_mask,d_raw_read,d_write_data};
                    wb_value <= d_wb_value; state <= COMMIT;
                end
            end
            COMMIT: state <= FETCH;
            REPORT_FAULT: state <= STOPPED;
            STOPPED: state <= STOPPED;
        endcase
    end
endmodule
