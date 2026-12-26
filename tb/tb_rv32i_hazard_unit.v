module tb_rv32i_hazard_unit;
    reg d_uses_rs1, d_uses_rs2, e_valid, e_mem_read, e_uses_rs1, e_uses_rs2;
    reg [4:0] d_rs1, d_rs2, e_rd, e_rs1, e_rs2, m_rd, w_rd;
    reg m_valid, m_reg_write, m_fault_valid, m_value_ready;
    reg w_valid, w_reg_write, w_fault_valid;
    wire d_load_use, e_operands_ready;
    wire [1:0] e_src1_sel, e_src2_sel;
    rv32i_hazard_unit dut(d_uses_rs1, d_uses_rs2, d_rs1, d_rs2,
        e_valid, e_mem_read, e_rd, e_uses_rs1, e_uses_rs2, e_rs1, e_rs2,
        m_valid, m_reg_write, m_fault_valid, m_rd, m_value_ready,
        w_valid, w_reg_write, w_fault_valid, w_rd, d_load_use,
        e_src1_sel, e_src2_sel, e_operands_ready);

    // Register-indexed scoreboard: overlay producers in program order.
    reg [1:0] sel [0:31];
    reg blocked [0:31];
    integer r, bits, pair_idx, prod, src, decode_cases, forward_cases;
    reg [1:0] expect1, expect2;
    reg wait1, wait2, load_match;
    function [4:0] sample_reg;
        input integer index;
        begin
            case (index)
                0: sample_reg = 0;
                1: sample_reg = 1;
                2: sample_reg = 17;
                default: sample_reg = 31;
            endcase
        end
    endfunction

    integer seed, trial;
    initial begin
        decode_cases = 0;
        forward_cases = 0;
        for (r=0; r<32; r=r+1)
            for (pair_idx=0; pair_idx<4; pair_idx=pair_idx+1)
                for (bits=0; bits<16; bits=bits+1) begin
                    e_rd = r;
                    d_rs1 = pair_idx[0] ? e_rd : (e_rd ^ 5'h10);
                    d_rs2 = pair_idx[1] ? e_rd : (e_rd ^ 5'h01);
                    {e_valid,e_mem_read,d_uses_rs1,d_uses_rs2} = bits;
                    load_match = (e_valid && e_mem_read && r != 0) &&
                        (|(pair_idx[1:0] & {d_uses_rs2,d_uses_rs1}));
                    #1;
                    if (d_load_use !== load_match) begin
                        $display("FAIL load-use rd=%d pair=%d flags=%d",r,pair_idx,bits);
                        $finish;
                    end
                    decode_cases = decode_cases + 1;
                end

        for (prod=0; prod<16; prod=prod+1)
            for (bits=0; bits<128; bits=bits+1) begin
                w_rd = sample_reg(prod % 4);
                m_rd = sample_reg(prod / 4);
                {w_valid,w_reg_write,w_fault_valid,m_valid,m_reg_write,
                 m_fault_valid,m_value_ready} = bits;
                for (r=0; r<32; r=r+1) begin
                    sel[r] = 0;
                    blocked[r] = 0;
                end
                if ({w_valid,w_reg_write,w_fault_valid} == 3'b110)
                    sel[w_rd] = 2;
                if ({m_valid,m_reg_write,m_fault_valid} == 3'b110) begin
                    sel[m_rd] = m_value_ready ? 1 : 0;
                    blocked[m_rd] = !m_value_ready;
                end
                sel[0] = 3;
                blocked[0] = 0;
                for (src=0; src<128; src=src+1) begin
                    e_rs1 = sample_reg(src[1:0]);
                    e_rs2 = sample_reg(src[3:2]);
                    {e_valid,e_uses_rs1,e_uses_rs2} = src[6:4];
                    expect1 = (e_valid && e_uses_rs1) ? sel[e_rs1] : 0;
                    expect2 = (e_valid && e_uses_rs2) ? sel[e_rs2] : 0;
                    wait1 = e_valid && e_uses_rs1 && blocked[e_rs1];
                    wait2 = e_valid && e_uses_rs2 && blocked[e_rs2];
                    #1;
                    if ({e_src1_sel,e_src2_sel,e_operands_ready} !==
                        {expect1,expect2,!(wait1 || wait2)}) begin
                        $display("FAIL forwarding producers=%d flags=%d sources=%d",prod,bits,src);
                        $finish;
                    end
                    forward_cases = forward_cases + 1;
                end
            end
        seed=32'h43010001;
        for (trial=0;trial<8192;trial=trial+1) begin
            {d_rs1,d_rs2,e_rs1,e_rs2,e_rd,m_rd}=$random(seed);
            w_rd=$random(seed);
            {e_valid,e_mem_read,d_uses_rs1,d_uses_rs2,e_uses_rs1,e_uses_rs2,
             w_valid,w_reg_write,w_fault_valid,m_valid,m_reg_write,m_fault_valid,m_value_ready}=$random(seed);
            if (trial%2==0) e_rs1=m_rd;
            if (trial%3==0) e_rs2=w_rd;
            if (trial%5==0) w_rd=m_rd;
            for (r=0;r<32;r=r+1) begin sel[r]=0; blocked[r]=0; end
            if (w_valid && w_reg_write && !w_fault_valid) sel[w_rd]=2;
            if (m_valid && m_reg_write && !m_fault_valid) begin
                sel[m_rd]=m_value_ready ? 1 : 0;
                blocked[m_rd]=!m_value_ready;
            end
            sel[0]=3; blocked[0]=0;
            expect1=e_valid && e_uses_rs1 ? sel[e_rs1] : 0;
            expect2=e_valid && e_uses_rs2 ? sel[e_rs2] : 0;
            wait1=e_valid && e_uses_rs1 && blocked[e_rs1];
            wait2=e_valid && e_uses_rs2 && blocked[e_rs2];
            load_match=e_valid && e_mem_read && e_rd!=0 &&
                ((d_uses_rs1 && e_rd==d_rs1) || (d_uses_rs2 && e_rd==d_rs2));
            #1;
            if ({d_load_use,e_src1_sel,e_src2_sel,e_operands_ready} !==
                {load_match,expect1,expect2,!(wait1 || wait2)}) begin
                $display("HAZARD_RANDOM_FAIL trial=%0d",trial);
                $finish;
            end
        end
        $display("random=8192 seed=43010001");
        $display("decode_cases=%0d forward_cases=%0d",decode_cases,forward_cases);
        $display("HAZARD_UNIT_PASS");
        $finish;
    end
endmodule
