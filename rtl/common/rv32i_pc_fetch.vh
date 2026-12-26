// Include once inside a core. Event inputs are qualified by its lifecycle controller.
// fetch_enable includes reference-core sequencing / pipeline fault and halt gates.
// fetch_kill invalidates younger F work (older fault); redirect is an accepted E event.
// d_old_busy includes BOTH an offered and an accepted old D transaction during restart.
reg [31:0] arch_pc, fetch_pc, request_pc;
reg offered, sent, discard, restart_pending;
reg f_valid, f_fault_valid;
reg [31:0] f_pc, f_instr, f_fault_tval;
reg [3:0] f_fault_cause;

wire [31:0] link_value = e_pc + 32'd4;
wire [31:0] target_pc = jump_kind == `RV32I_JUMP_JALR ?
    ((e_rs1 + e_imm) & 32'hfffffffe) : e_pc + e_imm;
wire target_selected = taken || jump_kind != `RV32I_JUMP_NONE;
wire target_misaligned = target_selected && (target_pc[1:0] != 0);
wire [31:0] next_pc = target_selected ? target_pc : link_value;
// redirect already includes age/advance qualification; reject a misaligned target.
wire redirect_fire = redirect && target_selected && !target_misaligned;
wire invalidate_f = rst || trap_valid || fetch_kill || redirect_fire;
wire new_offer = fetch_enable && !cold_rst && !invalidate_f && !f_valid &&
                 !offered && !sent && !(restart_pending && d_old_busy);

assign imem_req_valid = offered || new_offer;
assign imem_req_addr = offered ? request_pc : fetch_pc;
assign imem_rsp_ready = sent; // F reserved at first offer; drain even while stalled.
wire fetch_q = imem_req_valid && imem_req_ready;
wire fetch_r = imem_rsp_valid && imem_rsp_ready;

always @(posedge clk) begin
    if (cold_rst) begin
        arch_pc <= 0; fetch_pc <= 0; request_pc <= 0;
        offered <= 0; sent <= 0; discard <= 0; restart_pending <= 0;
        f_valid <= 0; f_pc <= 0; f_instr <= 0;
        f_fault_valid <= 0; f_fault_cause <= 0; f_fault_tval <= 0;
    end else begin
        if (rst) restart_pending <= 1;
        else if (!offered && !sent && !d_old_busy) restart_pending <= 0;

        if (rst) arch_pc <= 0;
        else if (trap_valid) arch_pc <= trap_pc;
        else if (commit_valid) arch_pc <= commit_next_pc;

        if (rst) fetch_pc <= 0;
        else if (trap_valid) fetch_pc <= trap_pc;
        else if (redirect_fire) fetch_pc <= target_pc;
        else if (fetch_q && !discard && !invalidate_f) fetch_pc <= imem_req_addr + 32'd4;

        if (new_offer) begin
            request_pc <= fetch_pc;
            offered <= !fetch_q;
        end
        if (fetch_q) begin
            offered <= 0;
            sent <= 1;
        end
        if (invalidate_f && (offered || sent)) discard <= 1;
        if (invalidate_f || f_take) f_valid <= 0;
        if (fetch_r) begin
            sent <= 0;
            discard <= 0;
            if (!invalidate_f && !discard) begin
                f_valid <= 1;
                f_pc <= request_pc;
                f_instr <= imem_rsp_error ? 32'd0 : imem_rsp_rdata;
                f_fault_valid <= imem_rsp_error;
                f_fault_cause <= imem_rsp_error ? `RV32I_TRAP_INSTR_ACCESS : 4'd0;
                f_fault_tval <= imem_rsp_error ? request_pc : 32'd0;
            end
        end
    end
end
