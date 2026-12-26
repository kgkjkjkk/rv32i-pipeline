// Combinational dependency decisions, per MODULE_INTERFACE section 4.
module rv32i_hazard_unit (
    input d_uses_rs1, d_uses_rs2,
    input [4:0] d_rs1, d_rs2,
    input e_valid, e_mem_read,
    input [4:0] e_rd,
    input e_uses_rs1, e_uses_rs2,
    input [4:0] e_rs1, e_rs2,
    input m_valid, m_reg_write, m_fault_valid,
    input [4:0] m_rd,
    input m_value_ready,
    input w_valid, w_reg_write, w_fault_valid,
    input [4:0] w_rd,
    output d_load_use,
    output [1:0] e_src1_sel, e_src2_sel,
    output e_operands_ready
);
    assign d_load_use = e_valid && e_mem_read && (e_rd != 0) &&
                        ((d_uses_rs1 && d_rs1 == e_rd) ||
                         (d_uses_rs2 && d_rs2 == e_rd));

    wire m_writer = m_valid && m_reg_write && !m_fault_valid;
    wire w_writer = w_valid && w_reg_write && !w_fault_valid;

    // {ready, selector}. A pending M result masks older W data and
    // selects hold so a stalled E cannot capture unavailable data.
    function [2:0] resolve_source;
        input used;
        input [4:0] src;
        input m_match, m_ready, w_match;
        begin
            if (!used)           resolve_source = 3'b100;
            else if (src == 0)   resolve_source = 3'b111;
            else if (m_match)    resolve_source = m_ready ? 3'b101 : 3'b000;
            else if (w_match)    resolve_source = 3'b110;
            else                 resolve_source = 3'b100;
        end
    endfunction

    wire ready1, ready2;
    assign {ready1, e_src1_sel} = resolve_source(e_valid && e_uses_rs1, e_rs1,
        m_writer && m_rd == e_rs1, m_value_ready, w_writer && w_rd == e_rs1);
    assign {ready2, e_src2_sel} = resolve_source(e_valid && e_uses_rs2, e_rs2,
        m_writer && m_rd == e_rs2, m_value_ready, w_writer && w_rd == e_rs2);
    assign e_operands_ready = ready1 && ready2;
endmodule
