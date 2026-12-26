"""Generate a directed trace with explicit expectations for both cores."""
import sys
words, events, kinds = [], [], set()
def emit(name, word, rd=0, value=0, skip=False):
    pc = 4 * len(words)
    words.append(word)
    events.append(f"{pc:08x}{word:08x}{rd:02x}{value & 0xffffffff:08x}")
    kinds.add(name)
    if skip:
        words.append(0x00100073)  # wrong-path EBREAK must be flushed

emit("ADDI", 0xffd00093, 1, -3)
emit("ADDI", 0x00200113, 2, 2)
for name, fun, value in [
    ("ADD",0,-1),("SUB",0x40000,-5),("SLL",1,-12),("SLT",2,1),
    ("SLTU",3,0),("XOR",4,-1),("SRL",5,0x3fffffff),("SRA",0x40005,-1),
    ("OR",6,-1),("AND",7,0)]:
    emit(name,(fun<<12)|0x002081b3,3,value)
for name, fun, value in [
    ("SLLI",1,-12),("SLTI",2,1),("SLTIU",3,0),("XORI",4,-1),
    ("SRLI",5,0x3fffffff),("SRAI",0x40005,-1),("ORI",6,-1),("ANDI",7,0)]:
    emit(name,(fun<<12)|0x00208193,3,value)
emit("LUI",0x00001237,4,4096)
emit("AUIPC",0x00001297,5,4096+4*len(words))
for fun,name in enumerate(("SB","SH","SW")):
    emit(name,0x00120023|(fun<<12))
for fun,name,val in [(0,"LB",-3),(1,"LH",-3),(2,"LW",-3),(4,"LBU",253),(5,"LHU",65533)]:
    emit(name,0x00020303|(fun<<12),6,val)
    emit("ADD",0x002303b3,7,val+2)
for fun,name,a,b in [(0,"BEQ",1,1),(1,"BNE",1,2),(4,"BLT",1,2),
                     (5,"BGE",2,1),(6,"BLTU",2,1),(7,"BGEU",1,2)]:
    emit(name,0x463|(fun<<12)|(a<<15)|(b<<20),skip=True)
emit("JAL",0x0080046f,8,4*len(words)+4,True)
emit("JALR",0x00c404e7,9,4*len(words)+4,True)
emit("FENCE",0x0ff0000f)
assert len(kinds)==38
words.append(0x73 if "ecall" in sys.argv else 0x100073)
print(f"{len(events)} retirements, {len(kinds)} instruction kinds")
for path,lines in [("rom.hex",[f"{w:08x}" for w in words]),("expected.hex",events)]:
    with open(path,"w") as out:
        print(*lines,sep="\n",file=out)
with open("params.vh","w") as out:
    print(f"`define N {len(events)}\n`define LAST {len(words)-1}",file=out)
