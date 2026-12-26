// Include inside a core with rv32i_defs.vh. M holds its descriptor until
// d_to_w or a qualified kill/reset. Only the owning core clocks the W token.
localparam D_IDLE=2'd0, D_OFFER=2'd1, D_WAIT=2'd2;
reg [1:0] d_phase;
reg d_discard;
reg [31:0] d_saved_addr, d_saved_wdata;
reg [3:0] d_saved_wstrb;
reg [1:0] d_saved_size;
reg d_saved_write;
wire d_busy = d_phase != D_IDLE;
wire d_aligned = m_mem_size==`RV32I_SIZE_BYTE ||
                 (m_mem_size==`RV32I_SIZE_HALF && !m_addr[0]) ||
                 (m_mem_size==`RV32I_SIZE_WORD && m_addr[1:0]==0);
wire d_live = m_valid && !cold_rst && !rst && !halted && !older_kill;
wire d_first = !d_busy && d_live && !restart_block && !w_valid &&
               m_legal && (m_mem_read ^ m_mem_write) && !m_fault_valid && d_aligned;
assign dmem_req_valid = d_first || d_phase==D_OFFER;
assign dmem_req_addr  = d_busy ? d_saved_addr  : m_addr;
assign dmem_req_write = d_busy ? d_saved_write : m_mem_write;
assign dmem_req_size  = d_busy ? d_saved_size  : m_mem_size;
assign dmem_req_wstrb = d_busy ? d_saved_wstrb : m_wstrb;
assign dmem_req_wdata = d_busy ? d_saved_wdata : m_wdata;
wire d_q = dmem_req_valid && dmem_req_ready;
assign dmem_rsp_ready = d_phase==D_WAIT &&
                        (rst || d_discard || (d_live && w_accept));
wire d_r = dmem_rsp_valid && dmem_rsp_ready;
wire d_fault_no_q = !d_busy && m_fault_valid;
wire d_to_w = d_live && w_accept && (d_fault_no_q || (d_r && !d_discard));
wire d_fault = d_fault_no_q || (d_r && dmem_rsp_error);
wire [3:0] d_cause = d_fault_no_q ? m_fault_cause :
                     (d_saved_write ? `RV32I_TRAP_STORE_ACCESS : `RV32I_TRAP_LOAD_ACCESS);
wire [31:0] d_tval = d_fault_no_q ? m_fault_tval : d_saved_addr;
wire [31:0] d_load_value;
wire [3:0] d_rmask;
lsu_load_extract d_extract(.addr(m_addr),.mem_size(m_mem_size),
    .load_unsigned(m_load_unsigned),.rsp_rdata(dmem_rsp_rdata),
    .rmask(d_rmask),.load_value(d_load_value));
// W clocks these values along with M.pc/instr on d_to_w. No completion queue.
wire d_mem_ok = d_to_w && !d_fault;
wire d_out_write = d_mem_ok && d_saved_write;
wire [31:0] d_out_addr = d_mem_ok ? d_saved_addr : 0;
wire [1:0] d_out_size = d_mem_ok ? d_saved_size : 0;
wire [3:0] d_write_mask = d_out_write ? d_saved_wstrb : 0;
wire [31:0] d_write_data = d_out_write ? d_saved_wdata : 0;
wire [31:0] d_wb_value = d_mem_ok && !d_saved_write ? d_load_value : 0;
wire [31:0] d_raw_read = d_mem_ok && !d_saved_write ? dmem_rsp_rdata : 0;
wire [3:0] d_read_mask = d_mem_ok && !d_saved_write ? d_rmask : 0;

always @(posedge clk) begin
    if (cold_rst) begin // platform precondition: both ends quiescent
        d_phase <= D_IDLE;
        d_discard <= 0;
        d_saved_addr <= 0; d_saved_size <= 0; d_saved_write <= 0;
        d_saved_wstrb <= 0; d_saved_wdata <= 0;
    end else begin
        if (d_first) begin
            d_saved_addr <= m_addr; d_saved_size <= m_mem_size;
            d_saved_write <= m_mem_write;
            d_saved_wstrb <= m_wstrb; d_saved_wdata <= m_wdata;
            d_phase <= d_q ? D_WAIT : D_OFFER;
        end else if (d_q)
            d_phase <= D_WAIT;
        if (rst && d_busy) d_discard <= 1;
        if (d_r) begin d_phase <= D_IDLE; d_discard <= 0; end
    end
end
