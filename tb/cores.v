 `timescale 1ns/1ps
`include "params.vh"
module cores;
 reg clk=0,reset=1,iv=0,dv=0;
 reg [31:0] ir=0,dr=0,ram=0,rom[0:`LAST];
 reg [103:0] expected[0:`N-1];
 wire iq,ia,dq,da,dw,cv,we,tv;
 wire [3:0] mask,cause;
 wire [4:0] rd;
 wire [31:0] ip,addr,wd,pc,ins,data,tpc;
 integer n=0,cycles=0,j;
 `CORE dut(.clk(clk),.cold_rst(reset),.rst(1'b0),
  .imem_req_ready(1'b1),.imem_rsp_valid(iv),.imem_rsp_error(1'b0),
  .imem_rsp_rdata(ir),.imem_req_valid(iq),.imem_req_addr(ip),.imem_rsp_ready(ia),
  .dmem_req_ready(1'b1),.dmem_rsp_valid(dv),.dmem_rsp_error(1'b0),
  .dmem_rsp_rdata(dr),.dmem_req_valid(dq),.dmem_req_addr(addr),.dmem_rsp_ready(da),
  .dmem_req_write(dw),.dmem_req_wdata(wd),.dmem_req_wstrb(mask),
  .commit_valid(cv),.commit_rd_we(we),.commit_rd(rd),.commit_rd_data(data),
  .commit_pc(pc),.commit_instr(ins),.trap_valid(tv),.trap_cause(cause),.trap_pc(tpc));
 initial begin
  $readmemh("rom.hex",rom); $readmemh("expected.hex",expected);
  $dumpfile("trace.vcd"); $dumpvars(1,cores);
  repeat(4) @(negedge clk); reset=0;
 end
 always #5 clk=~clk;
 always @(posedge clk) if (!reset) begin
  cycles=cycles+1;
  if(cycles>3000) $fatal(1,"timeout");
  if(iv && ia) iv<=0;
  if(iq) begin iv<=1; ir<=ip/4<=`LAST ? rom[ip/4] : 32'h13; end
  if(dv && da) dv<=0;
  if(dq) begin
   if(addr!==4096) $fatal(1,"bad address");
   dv<=1; dr<=ram;
   if(dw) for(j=0;j<4;j=j+1) if(mask[j]) ram[8*j+:8]<=wd[8*j+:8];
  end
  if(cv) begin
   if(n>=`N || {pc,ins,we?{3'b0,rd}:8'b0,we?data:32'b0}!==expected[n])
    $fatal(1,"mismatch n=%d pc=%h ins=%h rd=%d val=%h expected=%h",n,pc,ins,rd,data,expected[n]);
   $display("RET %0d %08h %08h",cycles,pc,ins);
   n=n+1;
  end
  if(tv) begin
   if(n!=`N || cause!==`CAUSE || tpc!==4*`LAST || ram!==32'hfffffffd) $fatal(1,"trap n=%d pc=%h cause=%d",n,tpc,cause);
   $display("CORE_PASS cycles=%0d retired=%0d cause=%0d",cycles,n,cause);
   $finish;
  end
 end
endmodule
