`timescale 1ns/1ps
`include "rv32i_defs.vh"

module rv32i_pipeline_core (
    input wire clk, cold_rst, rst, imem_req_ready, imem_rsp_valid, imem_rsp_error, dmem_req_ready, dmem_rsp_valid, dmem_rsp_error,
    input wire [31:0] imem_rsp_rdata, dmem_rsp_rdata,
    output wire imem_req_valid, imem_rsp_ready, dmem_req_valid, dmem_req_write, dmem_rsp_ready, commit_valid, commit_rd_we, commit_mem_valid, commit_mem_write, trap_valid, halted,
    output wire [1:0] dmem_req_size, commit_mem_size,
    output wire [3:0] dmem_req_wstrb, commit_mem_rmask, commit_mem_wmask, trap_cause,
    output wire [4:0] commit_rd,
    output wire [31:0] imem_req_addr, dmem_req_addr, dmem_req_wdata, trace_epoch, commit_pc, commit_next_pc, commit_instr, commit_rd_data, commit_mem_addr, commit_mem_rdata, commit_mem_wdata, trap_pc, trap_instr, trap_tval,
    output wire [63:0] commit_order, trap_order
);
    // The slot bank already decodes D and captures its immediate and operands.
    wire [31:0] d_instr, e_pc, e_rs1, e_rs2, e_imm, m_result;
    wire [31:0] w_pc, w_instr, w_next, w_value, w_tval;
    wire [4:0] w_rd;
    wire [3:0] w_cause, alu_op;
    wire [1:0] src_a;
    wire src_b, d_valid, f_take, fetch_kill;
    wire [31:0] read1, read2, result;
    wire taken, redirect, e_to_m;
    wire [2:0] branch_kind;
    wire [31:0] held_rs1, m_link;
    wire [1:0] jump_kind;
    wire d_old_busy;
    reg stopped;
    wire fetch_enable = !stopped;
    `include "rv32i_pc_fetch.vh"

    rv32i_regfile rf(.clk(clk), .cold_rst(cold_rst), .rst(rst),
        .rs1(d_instr[19:15]), .rs2(d_instr[24:20]),
        .rd_we(commit_rd_we), .rd(commit_rd), .rd_data(commit_rd_data),
        .rs1_data(read1), .rs2_data(read2));
    wire e_valid, e_fault, e_load, e_use1, e_use2, d_use1, d_use2;
    wire m_valid, m_write, m_fault, w_valid, w_write, w_fault;
    wire [4:0] e_rd, rs1, rs2, m_rd;
    wire [1:0] sel1, sel2, m_wb_sel;
    wire load_use, operands_ready;
    // A Load first becomes forwardable in W after its successful response.
    wire m_ready = m_wb_sel == `RV32I_WB_ALU || m_wb_sel == `RV32I_WB_LINK;
    wire [31:0] m_forward = m_wb_sel == `RV32I_WB_LINK ? m_link : m_result;
    wire m_to_w;
    wire pending_m = !m_to_w && m_valid && m_write && !m_fault && !m_ready && m_rd != 0 &&
        ((d_use1 && d_instr[19:15] == m_rd) || (d_use2 && d_instr[24:20] == m_rd));
    rv32i_hazard_unit hazard(
        .d_uses_rs1(d_valid && d_use1), .d_uses_rs2(d_valid && d_use2),
        .d_rs1(d_instr[19:15]), .d_rs2(d_instr[24:20]),
        .e_valid(e_valid && !e_fault), .e_mem_read(e_load), .e_rd(e_rd),
        .e_uses_rs1(e_use1), .e_uses_rs2(e_use2), .e_rs1(rs1), .e_rs2(rs2),
        .m_valid(m_valid), .m_reg_write(m_write), .m_fault_valid(m_fault),
        .m_rd(m_rd), .m_value_ready(m_ready), .w_valid(w_valid),
        .w_reg_write(w_write), .w_fault_valid(w_fault), .w_rd(w_rd),
        .d_load_use(load_use), .e_src1_sel(sel1), .e_src2_sel(sel2),
        .e_operands_ready(operands_ready));
    function [31:0] forwarded;
        input [1:0] selection;
        input [31:0] held, mem_value, wb_value;
        begin
            case (selection)
                1: forwarded = mem_value;
                2: forwarded = wb_value;
                3: forwarded = 0;
                default: forwarded = held;
            endcase
        end
    endfunction
    wire [31:0] operand1 = forwarded(sel1,held_rs1,m_forward,w_value);
    wire [31:0] operand2 = forwarded(sel2,e_rs2,m_forward,w_value);
    assign e_rs1 = operand1; // PC/fetch uses the forwarded JALR base.
    rv32i_branch_compare compare(.rs1_value(operand1), .rs2_value(operand2),
        .branch_kind(branch_kind), .taken(taken));
    assign redirect = e_to_m && !e_fault && target_selected && !target_misaligned;
    wire target_fault = e_valid && !e_fault && operands_ready && target_misaligned;
    rv32i_alu alu(.a(src_a == `RV32I_SRC_A_PC ? e_pc :
                     src_a == `RV32I_SRC_A_ZERO ? 32'd0 : operand1),
        .b(src_b ? e_imm : operand2), .alu_op(alu_op), .result(result));

    wire ex_issue_ready = operands_ready && !rst && !cold_rst;
    wire e_store, misaligned;
    wire [1:0] e_size, m_mem_size;
    wire [3:0] e_mask, m_wstrb, m_fault_cause;
    wire [31:0] e_data, m_addr, m_wdata, m_fault_tval;
    wire m_mem_read, m_mem_write, m_load_unsigned;
    lsu_req_format format_req(.addr(result), .mem_size(e_size), .mem_write(e_store),
        .store_value(operand2), .size_invalid(), .misaligned(misaligned),
        .wstrb(e_mask), .wdata(e_data));
    wire alignment_fault = e_valid && !e_fault && operands_ready &&
                           (e_load || e_store) && misaligned;
    wire m_fault_valid = m_fault;
    wire m_legal = m_mem_read ^ m_mem_write;
    wire older_kill = w_valid && w_fault;
    wire restart_block = restart_pending;
    wire w_accept = !rst && !cold_rst && !halted && !older_kill;
    `include "rv32i_dmem_transaction.vh"
    assign d_old_busy = d_busy;
    wire m_access = m_mem_read || m_mem_write;
    // A legal fence leaves M only after the data manager drains. The slot
    // bank additionally requires an empty W and holds younger E on that edge.
    wire m_fence;
    wire m_complete = (m_fault || m_fence) ? !d_busy : !m_access || d_to_w;
    wire d_issue_ready = !load_use && !pending_m;
    wire w_mem_valid, w_mem_write;
    wire [31:0] w_mem_addr, w_mem_rdata, w_mem_wdata;
    wire [1:0] w_mem_size;
    wire [3:0] w_mem_rmask, w_mem_wmask;
    rv32i_pipeline_registers slots(.clk(clk), .cold_rst(cold_rst), .rst(rst),
        .halted(stopped), .f_valid(f_valid), .f_pc(f_pc), .f_instr(f_instr),
        .f_fault_valid(f_fault_valid), .f_fault_cause(f_fault_cause), .f_fault_tval(f_fault_tval),
        .f_take(f_take), .f_flush(fetch_kill), .kill_f(1'b0), .kill_d(redirect_fire), .kill_e(1'b0),
        .d_valid(d_valid), .d_instr(d_instr), .d_issue_ready(d_issue_ready),
        .d_rs1_value(read1), .d_rs2_value(read2), .e_operands_ready(ex_issue_ready),
        .e_capture_rs1(sel1==1 || sel1==2), .e_capture_rs2(sel2==1 || sel2==2),
        .e_forward_rs1_value(operand1), .e_forward_rs2_value(operand2),
        .d_uses_rs1(d_use1), .d_uses_rs2(d_use2),
        .e_valid(e_valid), .e_mem_read(e_load), .e_fault_valid(e_fault),
        .e_rd(e_rd), .e_rs1(rs1), .e_rs2(rs2), .e_uses_rs1(e_use1), .e_uses_rs2(e_use2),
        .m_valid(m_valid), .m_reg_write(m_write), .m_fault_valid(m_fault), .m_fence(m_fence),
        .m_rd(m_rd), .m_wb_sel(m_wb_sel), .w_valid(w_valid),
        .w_reg_write(w_write), .w_fault_valid(w_fault),
        .e_branch_kind(branch_kind), .e_jump_kind(jump_kind), .e_to_m(e_to_m),
        .e_rs1_value(held_rs1), .e_rs2_value(e_rs2), .e_pc(e_pc), .e_imm(e_imm),
        .e_alu_src_a(src_a), .e_alu_src_b(src_b), .e_alu_op(alu_op),
        .e_alu_result(result), .e_next_pc(next_pc), .e_link_value(link_value),
        .e_mem_write(e_store), .e_mem_size(e_size),
        .e_effective_addr(result), .e_store_value(operand2), .e_wdata(e_data), .e_wstrb(e_mask),
        .e_new_fault(alignment_fault || target_fault),
        .e_new_cause(target_fault ? `RV32I_TRAP_INSTR_MISALIGNED : e_store ? `RV32I_TRAP_STORE_MISALIGNED : `RV32I_TRAP_LOAD_MISALIGNED),
        .e_new_tval(target_fault ? target_pc : result),
        .m_to_w(m_to_w), .m_complete(m_complete && w_accept), .m_alu_result(m_result), .m_link_value(m_link), .m_selected_wb(m_mem_read ? d_wb_value : m_forward),
        .m_mem_read(m_mem_read), .m_mem_write(m_mem_write), .m_mem_size(m_mem_size),
        .m_wstrb(m_wstrb), .m_wdata(m_wdata), .m_effective_addr(m_addr),
        .m_load_unsigned(m_load_unsigned), .m_fault_cause(m_fault_cause), .m_fault_tval(m_fault_tval),
        .m_new_fault(d_r && !d_discard && dmem_rsp_error), .m_new_cause(d_cause), .m_new_tval(d_tval),
        .m_load_rmask(d_read_mask), .m_load_raw(d_raw_read), .w_commit(commit_valid),
        .w_rd_we(commit_rd_we), .w_trap(trap_valid), .w_pc(w_pc), .w_instr(w_instr),
        .w_rd(w_rd), .w_wb_value(w_value), .w_next_pc(w_next),
        .w_mem_valid(w_mem_valid), .w_mem_write(w_mem_write), .w_mem_addr(w_mem_addr),
        .w_mem_size(w_mem_size), .w_mem_rmask(w_mem_rmask), .w_mem_wmask(w_mem_wmask),
        .w_mem_rdata(w_mem_rdata), .w_mem_wdata(w_mem_wdata),
        .w_fault_cause(w_cause), .w_fault_tval(w_tval));

    reg [63:0] order_count;
    reg [31:0] epoch_count, saved_pc, saved_instr, saved_tval;
    reg [3:0] saved_cause;
    always @(posedge clk) begin
        if (cold_rst) begin
            epoch_count <= 0;
            order_count <= 0;
        end else if (!rst && restart_pending && !offered && !sent && !d_busy) begin
            epoch_count <= epoch_count + 1'b1;
            order_count <= 0;
        end else if (commit_valid)
            order_count <= order_count + 1'b1;
        if (cold_rst || rst)
            stopped <= 0;
        else if (trap_valid) begin
            stopped <= 1;
            saved_pc <= w_pc;
            saved_instr <= w_instr;
            saved_tval <= w_tval;
            saved_cause <= w_cause;
        end
    end
    assign halted = stopped;
    assign commit_order = order_count;
    assign trap_order = order_count;
    assign trace_epoch = epoch_count;
    assign commit_pc = w_pc;
    assign commit_next_pc = w_next;
    assign commit_instr = w_instr;
    assign commit_rd = commit_rd_we ? w_rd : 5'd0;
    assign commit_rd_data = commit_rd_we ? w_value : 32'd0;
    assign trap_pc = stopped ? saved_pc : w_pc;
    assign trap_instr = stopped ? saved_instr : w_instr;
    assign trap_cause = stopped ? saved_cause : w_cause;
    assign trap_tval = stopped ? saved_tval : w_tval;
    assign {commit_mem_valid,commit_mem_write,commit_mem_addr,commit_mem_size,
            commit_mem_rmask,commit_mem_wmask,commit_mem_rdata,commit_mem_wdata} =
        commit_valid ? {w_mem_valid,w_mem_write,w_mem_addr,w_mem_size,
                        w_mem_rmask,w_mem_wmask,w_mem_rdata,w_mem_wdata} : 108'd0;
endmodule
