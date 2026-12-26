`timescale 1ns/1ps
`include "rv32i_defs.vh"

// Internal stage bank. The fetch manager owns F. No memory or retirement-ready port.
// kill_X is an already qualified age cut: discard X and all younger work.
module rv32i_pipeline_registers (
    input wire clk,
    input wire cold_rst,
    input wire rst,
    input wire halted,
    input wire f_valid,
    input wire [31:0] f_pc,
    input wire [31:0] f_instr,
    input wire f_fault_valid,
    input wire [3:0] f_fault_cause,
    input wire [31:0] f_fault_tval,
    input wire kill_f,
    input wire kill_d,
    input wire kill_e,
    input wire d_issue_ready,
    input wire e_operands_ready,
    input wire m_complete,
    input wire e_capture_rs1,
    input wire e_capture_rs2,
    input wire [31:0] d_rs1_value,
    input wire [31:0] d_rs2_value,
    input wire [31:0] e_forward_rs1_value,
    input wire [31:0] e_forward_rs2_value,
    input wire [31:0] e_alu_result,
    input wire [31:0] e_link_value,
    input wire [31:0] e_next_pc,
    input wire [31:0] e_effective_addr,
    input wire [31:0] e_store_value,
    input wire [31:0] e_wdata,
    input wire [3:0] e_wstrb,
    input wire e_new_fault,
    input wire [3:0] e_new_cause,
    input wire [31:0] e_new_tval,
    input wire m_new_fault,
    input wire [3:0] m_new_cause,
    input wire [31:0] m_new_tval,
    input wire [31:0] m_selected_wb,
    input wire [3:0] m_load_rmask,
    input wire [31:0] m_load_raw,
    output wire f_take,
    output wire f_flush,
    output wire d_to_e,
    output wire e_to_m,
    output wire m_to_w,
    output wire w_commit,
    output wire w_trap,
    output wire w_rd_we,
    output wire d_uses_rs1, d_uses_rs2,
    output reg d_valid,
    output reg [31:0] d_pc,
    output reg [31:0] d_instr,
    output reg d_fault_valid,
    output reg [3:0] d_fault_cause,
    output reg [31:0] d_fault_tval,
    output reg e_valid,
    output reg [31:0] e_pc,
    output reg [31:0] e_instr,
    output reg e_fault_valid,
    output reg [3:0] e_fault_cause,
    output reg [31:0] e_fault_tval,
    output reg e_legal,
    output reg e_uses_rs1,
    output reg e_uses_rs2,
    output reg e_reg_write,
    output reg [4:0] e_rs1,
    output reg [4:0] e_rs2,
    output reg [4:0] e_rd,
    output reg [2:0] e_imm_kind,
    output reg [3:0] e_alu_op,
    output reg [1:0] e_alu_src_a,
    output reg e_alu_src_b,
    output reg [1:0] e_wb_sel,
    output reg [2:0] e_branch_kind,
    output reg [1:0] e_jump_kind,
    output reg e_mem_read,
    output reg e_mem_write,
    output reg e_load_unsigned,
    output reg e_fence,
    output reg [1:0] e_mem_size,
    output reg [1:0] e_system_kind,
    output reg [31:0] e_imm,
    output reg [31:0] e_rs1_value,
    output reg [31:0] e_rs2_value,
    output reg m_valid,
    output reg [31:0] m_pc,
    output reg [31:0] m_instr,
    output reg m_fault_valid,
    output reg [3:0] m_fault_cause,
    output reg [31:0] m_fault_tval,
    output reg [4:0] m_rd,
    output reg m_reg_write,
    output reg [1:0] m_wb_sel,
    output reg [31:0] m_alu_result,
    output reg [31:0] m_link_value,
    output reg [31:0] m_next_pc,
    output reg m_mem_read,
    output reg m_mem_write,
    output reg [1:0] m_mem_size,
    output reg m_load_unsigned,
    output reg m_fence,
    output reg [31:0] m_effective_addr,
    output reg [31:0] m_store_value,
    output reg [31:0] m_wdata,
    output reg [3:0] m_wstrb,
    output reg w_valid,
    output reg [31:0] w_pc,
    output reg [31:0] w_instr,
    output reg w_fault_valid,
    output reg [3:0] w_fault_cause,
    output reg [31:0] w_fault_tval,
    output reg [4:0] w_rd,
    output reg w_reg_write,
    output reg [31:0] w_wb_value,
    output reg [31:0] w_next_pc,
    output reg w_fence,
    output reg w_mem_valid,
    output reg w_mem_write,
    output reg [31:0] w_mem_addr,
    output reg [1:0] w_mem_size,
    output reg [3:0] w_mem_rmask,
    output reg [3:0] w_mem_wmask,
    output reg [31:0] w_mem_rdata,
    output reg [31:0] w_mem_wdata
);
    wire d_legal;
    wire d_reg_write;
    wire [4:0] d_rs1;
    wire [4:0] d_rs2;
    wire [4:0] d_rd;
    wire [2:0] d_imm_kind;
    wire [3:0] d_alu_op;
    wire [1:0] d_alu_src_a;
    wire d_alu_src_b;
    wire [1:0] d_wb_sel;
    wire [2:0] d_branch_kind;
    wire [1:0] d_jump_kind;
    wire d_mem_read;
    wire d_mem_write;
    wire d_load_unsigned;
    wire d_fence;
    wire [1:0] d_mem_size;
    wire [1:0] d_system_kind;
    wire [31:0] d_imm;

    rv32i_decoder decode(.instr(d_instr),
        .legal(d_legal),
        .uses_rs1(d_uses_rs1),
        .uses_rs2(d_uses_rs2),
        .reg_write(d_reg_write),
        .rs1(d_rs1),
        .rs2(d_rs2),
        .rd(d_rd),
        .imm_kind(d_imm_kind),
        .alu_op(d_alu_op),
        .alu_src_a(d_alu_src_a),
        .alu_src_b(d_alu_src_b),
        .wb_sel(d_wb_sel),
        .branch_kind(d_branch_kind),
        .jump_kind(d_jump_kind),
        .mem_read(d_mem_read),
        .mem_write(d_mem_write),
        .load_unsigned(d_load_unsigned),
        .fence(d_fence),
        .mem_size(d_mem_size),
        .system_kind(d_system_kind));
    rv32i_immgen immediates(.instr(d_instr), .imm_kind(d_imm_kind), .imm(d_imm));

    wire reset_slots = cold_rst || rst;
    wire active = !reset_slots && !halted;
    wire d_decode_fault = !d_legal || d_system_kind != `RV32I_SYS_NONE;
    wire [3:0] d_decode_cause = !d_legal ? `RV32I_TRAP_ILLEGAL :
        d_system_kind == `RV32I_SYS_ECALL ? `RV32I_TRAP_ECALL : `RV32I_TRAP_EBREAK;
    wire e_fault = e_fault_valid || e_new_fault;
    wire m_fault = m_fault_valid || m_new_fault;

    assign w_commit = active && w_valid && !w_fault_valid;
    assign w_trap   = active && w_valid && w_fault_valid;
    assign w_rd_we  = w_commit && w_reg_write && w_rd != 0;

    // Local kill/load interlocks; external redirect and new fault indications
    // must be qualified by the owner of that event. W has no external stall.
    // A cut applies strictly below its owner. In particular a late memory
    // error cuts E even on the cycle M completes. A fault in D cannot
    // prevent an older E redirect, M response or normal W retirement.
    wire fault_w = w_valid && w_fault_valid;
    wire fault_m = m_valid && m_fault;
    wire fault_e = e_valid && e_fault;
    wire fault_d = d_valid && (d_fault_valid || d_decode_fault);
    wire clear_m = !active || fault_w;
    wire clear_e = clear_m || fault_m || kill_e;
    wire clear_d = clear_e || fault_e || kill_d;
    assign f_flush = clear_d || fault_d || kill_f;

    // m_complete describes the *current* M token, including its transaction
    // ownership (R, no-request fault, or an idle manager for FENCE).
    assign m_to_w = !clear_m && m_valid && m_complete &&
                    (!m_fence || m_fault || !w_valid);
    wire m_space = !m_valid || m_to_w;
    wire m_barrier = m_valid && m_fence;
    assign e_to_m = !clear_e && e_valid && m_space && !m_barrier &&
                    (e_operands_ready || e_fault_valid);
    assign d_to_e = !clear_d && d_valid && m_space && (!e_valid || e_to_m) &&
                    (d_issue_ready || d_fault_valid || d_decode_fault);
    assign f_take = !f_flush && f_valid && m_space && (!d_valid || d_to_e);

    always @(posedge clk) begin
        if (clear_d) d_valid <= 0;
        else if (f_take) d_valid <= 1;
        else if (d_to_e) d_valid <= 0;
        if (f_take) begin
            d_pc <= f_pc;
            d_instr <= f_instr;
            d_fault_valid <= f_fault_valid;
            d_fault_cause <= f_fault_cause;
            d_fault_tval <= f_fault_tval;
        end
    end

    always @(posedge clk) begin
        if (clear_e) e_valid <= 0;
        else if (d_to_e) e_valid <= 1;
        else if (e_to_m) e_valid <= 0;
        if (d_to_e) begin
            e_pc <= d_pc;
            e_instr <= d_instr;
            e_fault_valid <= d_fault_valid || d_decode_fault;
            e_fault_cause <= d_fault_valid || !d_decode_fault ? d_fault_cause : d_decode_cause;
            e_fault_tval <= d_fault_valid || !d_decode_fault ? d_fault_tval :
                            (!d_legal ? d_instr : 32'b0);
            e_legal <= d_legal;
            e_uses_rs1 <= d_uses_rs1;
            e_uses_rs2 <= d_uses_rs2;
            e_reg_write <= d_reg_write;
            e_rs1 <= d_rs1;
            e_rs2 <= d_rs2;
            e_rd <= d_rd;
            e_imm_kind <= d_imm_kind;
            e_alu_op <= d_alu_op;
            e_alu_src_a <= d_alu_src_a;
            e_alu_src_b <= d_alu_src_b;
            e_wb_sel <= d_wb_sel;
            e_branch_kind <= d_branch_kind;
            e_jump_kind <= d_jump_kind;
            e_mem_read <= d_mem_read;
            e_mem_write <= d_mem_write;
            e_load_unsigned <= d_load_unsigned;
            e_fence <= d_fence;
            e_mem_size <= d_mem_size;
            e_system_kind <= d_system_kind;
            e_imm <= d_imm;
            e_rs1_value <= d_rs1_value;
            e_rs2_value <= d_rs2_value;
        end else if (!clear_e && e_valid && !e_to_m && !e_fault_valid) begin
            // Only the operand explicitly being refreshed may change on hold.
            if (e_capture_rs1) e_rs1_value <= e_forward_rs1_value;
            if (e_capture_rs2) e_rs2_value <= e_forward_rs2_value;
        end
    end

    always @(posedge clk) begin
        if (clear_m) m_valid <= 0;
        else if (e_to_m) m_valid <= 1;
        else if (m_to_w) m_valid <= 0;
        if (e_to_m) begin
            m_pc <= e_pc;
            m_instr <= e_instr;
            m_fault_valid <= e_fault;
            m_fault_cause <= e_new_fault && !e_fault_valid ? e_new_cause : e_fault_cause;
            m_fault_tval <= e_new_fault && !e_fault_valid ? e_new_tval : e_fault_tval;
            m_rd <= e_rd;
            m_reg_write <= e_reg_write;
            m_wb_sel <= e_wb_sel;
            m_alu_result <= e_alu_result;
            m_link_value <= e_link_value;
            m_next_pc <= e_next_pc;
            m_mem_read <= e_mem_read;
            m_mem_write <= e_mem_write;
            m_mem_size <= e_mem_size;
            m_load_unsigned <= e_load_unsigned;
            m_fence <= e_fence;
            m_effective_addr <= e_effective_addr;
            m_store_value <= e_store_value;
            m_wdata <= e_wdata;
            m_wstrb <= e_wstrb;
        end
    end

    wire successful_access = !m_fault && (m_mem_read || m_mem_write);
    always @(posedge clk) begin
        if (!active || w_trap) w_valid <= 0;
        else w_valid <= m_to_w;
        if (m_to_w) begin
            w_pc <= m_pc;
            w_instr <= m_instr;
            w_fault_valid <= m_fault;
            w_fault_cause <= m_new_fault && !m_fault_valid ? m_new_cause : m_fault_cause;
            w_fault_tval <= m_new_fault && !m_fault_valid ? m_new_tval : m_fault_tval;
            w_rd <= m_rd;
            w_reg_write <= m_reg_write;
            w_wb_value <= m_fault ? 0 : m_selected_wb;
            w_next_pc <= m_next_pc;
            w_fence <= m_fence;
            w_mem_valid <= successful_access;
            w_mem_write <= successful_access && m_mem_write;
            w_mem_addr <= successful_access ? m_effective_addr : 0;
            w_mem_size <= successful_access ? m_mem_size : 0;
            w_mem_rmask <= successful_access && m_mem_read ? m_load_rmask : 0;
            w_mem_rdata <= successful_access && m_mem_read ? m_load_raw : 0;
            w_mem_wmask <= successful_access && m_mem_write ? m_wstrb : 0;
            w_mem_wdata <= successful_access && m_mem_write ? m_wdata : 0;
        end
    end
endmodule

