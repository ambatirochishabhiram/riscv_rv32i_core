#!/usr/bin/env python3
"""
Minimal RV32I assembler -> hex (word-per-line) for $readmemh.
Supports the subset needed by the CPU self-test programs.

Usage: python3 asm.py prog.s out.hex
Labels, comments (#), and these instructions are supported:
  R: add sub sll slt sltu xor srl sra or and
  I: addi slti sltiu xori ori andi slli srli srai jalr lb lh lw lbu lhu
  S: sb sh sw
  B: beq bne blt bge bltu bgeu
  U: lui auipc
  J: jal
  pseudo: nop, li (limited: addi if fits / lui+addi), mv, j, ret
"""
import sys, re

REG = {f"x{i}": i for i in range(32)}
ABI = {"zero":0,"ra":1,"sp":2,"gp":3,"tp":4,"t0":5,"t1":6,"t2":7,
       "s0":8,"fp":8,"s1":9,"a0":10,"a1":11,"a2":12,"a3":13,"a4":14,
       "a5":15,"a6":16,"a7":17,"s2":18,"s3":19,"s4":20,"s5":21,"s6":22,
       "s7":23,"s8":24,"s9":25,"s10":26,"s11":27,"t3":28,"t4":29,"t5":30,"t6":31}
REG.update(ABI)

def reg(t):
    t=t.strip()
    if t not in REG: raise ValueError(f"bad reg {t}")
    return REG[t]

R_FUNCT = {
 "add":(0x33,0x0,0x00),"sub":(0x33,0x0,0x20),"sll":(0x33,0x1,0x00),
 "slt":(0x33,0x2,0x00),"sltu":(0x33,0x3,0x00),"xor":(0x33,0x4,0x00),
 "srl":(0x33,0x5,0x00),"sra":(0x33,0x5,0x20),"or":(0x33,0x6,0x00),
 "and":(0x33,0x7,0x00),
}
I_FUNCT = {
 "addi":(0x13,0x0),"slti":(0x13,0x2),"sltiu":(0x13,0x3),"xori":(0x13,0x4),
 "ori":(0x13,0x6),"andi":(0x13,0x7),
}
ISH_FUNCT = {"slli":(0x13,0x1,0x00),"srli":(0x13,0x5,0x00),"srai":(0x13,0x5,0x20)}
LOAD_FUNCT = {"lb":(0x03,0x0),"lh":(0x03,0x1),"lw":(0x03,0x2),"lbu":(0x03,0x4),"lhu":(0x03,0x5)}
STORE_FUNCT= {"sb":(0x23,0x0),"sh":(0x23,0x1),"sw":(0x23,0x2)}
B_FUNCT = {"beq":0x0,"bne":0x1,"blt":0x4,"bge":0x5,"bltu":0x6,"bgeu":0x7}

def imm_bits(v,hi,lo):
    return (v>>lo)&((1<<(hi-lo+1))-1)

def enc_R(op,f3,f7,rd,rs1,rs2):
    return (f7<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(rd<<7)|op
def enc_I(op,f3,rd,rs1,imm):
    imm&=0xfff
    return (imm<<20)|(rs1<<15)|(f3<<12)|(rd<<7)|op
def enc_S(op,f3,rs1,rs2,imm):
    imm&=0xfff
    return (imm_bits(imm,11,5)<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(imm_bits(imm,4,0)<<7)|op
def enc_B(op,f3,rs1,rs2,imm):
    b12=imm_bits(imm,12,12); b11=imm_bits(imm,11,11)
    b10_5=imm_bits(imm,10,5); b4_1=imm_bits(imm,4,1)
    return (b12<<31)|(b10_5<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(b4_1<<8)|(b11<<7)|op
def enc_U(op,rd,imm):
    return ((imm&0xfffff)<<12)|(rd<<7)|op
def enc_J(op,rd,imm):
    b20=imm_bits(imm,20,20); b19_12=imm_bits(imm,19,12)
    b11=imm_bits(imm,11,11); b10_1=imm_bits(imm,10,1)
    return (b20<<31)|(b10_1<<21)|(b11<<20)|(b19_12<<12)|(rd<<7)|op

def parse_imm(s,labels=None,cur=None,rel=False):
    s=s.strip()
    if labels is not None and s in labels:
        return labels[s]-cur if rel else labels[s]
    return int(s,0)

def parse_mem(operand):
    m=re.match(r'\s*(-?\w+)\s*\(\s*(\w+)\s*\)\s*',operand)
    if not m: raise ValueError(f"bad mem operand {operand}")
    return int(m.group(1),0), reg(m.group(2))

def assemble(lines):
    # pass 1: labels
    labels={}; pc=0; clean=[]
    for raw in lines:
        line=raw.split('#')[0].strip()
        if not line: continue
        while ':' in line:
            lbl,_,rest=line.partition(':')
            labels[lbl.strip()]=pc
            line=rest.strip()
            if not line: break
        if not line: continue
        # expand pseudo that map to >1 instr for pc counting
        mn=line.split()[0]
        if mn=="li":
            parts=line.replace(',',' ').split()
            val=int(parts[2],0)
            n = 1 if (-2048<=val<2048) else 2
            pc+=4*n
        elif mn in("nop","ret","j","mv","call"):
            pc+=4
        else:
            pc+=4
        clean.append((pc-4,line))  # note: for li with 2 words pc base is start
    # recompute clean with proper base addresses
    labels={}; pc=0; items=[]
    for raw in lines:
        line=raw.split('#')[0].strip()
        if not line: continue
        while ':' in line:
            lbl,_,rest=line.partition(':')
            labels[lbl.strip()]=pc; line=rest.strip()
            if not line: break
        if not line: continue
        mn=line.split()[0]
        if mn=="li":
            val=int(line.replace(',',' ').split()[2],0)
            words = 1 if (-2048<=val<2048) else 2
            items.append((pc,line)); pc+=4*words
        else:
            items.append((pc,line)); pc+=4
    # pass 2: encode
    out=[]
    for pc,line in items:
        toks=line.replace(',',' ').split()
        mn=toks[0]
        def L(name): return labels[name]
        if mn=="nop":
            out.append(enc_I(0x13,0,0,0,0))
        elif mn=="ret":
            out.append(enc_I(0x67,0,0,1,0))
        elif mn=="mv":
            out.append(enc_I(0x13,0,reg(toks[1]),reg(toks[2]),0))
        elif mn=="j":
            tgt=L(toks[1]) if toks[1] in labels else int(toks[1],0)
            out.append(enc_J(0x6f,0,tgt-pc))
        elif mn=="li":
            rd=reg(toks[1]); val=int(toks[2],0)&0xffffffff
            sval=int(toks[2],0)
            if -2048<=sval<2048:
                out.append(enc_I(0x13,0,rd,0,sval&0xfff))
            else:
                lo=val&0xfff
                hi=(val>>12)&0xfffff
                if lo&0x800: hi=(hi+1)&0xfffff  # compensate sign-extension
                out.append(enc_U(0x37,rd,hi))         # lui
                out.append(enc_I(0x13,0,rd,rd,lo&0xfff)) # addi
        elif mn in R_FUNCT:
            op,f3,f7=R_FUNCT[mn]
            out.append(enc_R(op,f3,f7,reg(toks[1]),reg(toks[2]),reg(toks[3])))
        elif mn in I_FUNCT:
            op,f3=I_FUNCT[mn]
            out.append(enc_I(op,f3,reg(toks[1]),reg(toks[2]),int(toks[3],0)))
        elif mn in ISH_FUNCT:
            op,f3,f7=ISH_FUNCT[mn]
            sh=int(toks[3],0)&0x1f
            out.append(enc_I(op,f3,reg(toks[1]),reg(toks[2]),(f7<<5)|sh))
        elif mn in LOAD_FUNCT:
            op,f3=LOAD_FUNCT[mn]
            imm,rs1=parse_mem(toks[2])
            out.append(enc_I(op,f3,reg(toks[1]),rs1,imm))
        elif mn in STORE_FUNCT:
            op,f3=STORE_FUNCT[mn]
            imm,rs1=parse_mem(toks[2])
            out.append(enc_S(op,f3,rs1,reg(toks[1]),imm))
        elif mn in B_FUNCT:
            f3=B_FUNCT[mn]
            tgt=L(toks[3]) if toks[3] in labels else int(toks[3],0)
            out.append(enc_B(0x63,f3,reg(toks[1]),reg(toks[2]),tgt-pc))
        elif mn=="lui":
            out.append(enc_U(0x37,reg(toks[1]),int(toks[2],0)&0xfffff))
        elif mn=="auipc":
            out.append(enc_U(0x17,reg(toks[1]),int(toks[2],0)&0xfffff))
        elif mn=="jal":
            if len(toks)==2:
                rd=1; tgt=toks[1]
            else:
                rd=reg(toks[1]); tgt=toks[2]
            t=L(tgt) if tgt in labels else int(tgt,0)
            out.append(enc_J(0x6f,rd,t-pc))
        elif mn=="jalr":
            # jalr rd, imm(rs1)  OR  jalr rd, rs1, imm
            if '(' in line:
                rd=reg(toks[1]); imm,rs1=parse_mem(toks[2])
            else:
                rd=reg(toks[1]); rs1=reg(toks[2]); imm=int(toks[3],0)
            out.append(enc_I(0x67,0,rd,rs1,imm))
        elif mn=="ecall":
            out.append(0x00000073)
        elif mn=="ebreak":
            out.append(0x00100073)
        else:
            raise ValueError(f"unknown instr: {line}")
    return out

def main():
    src=open(sys.argv[1]).read().splitlines()
    words=assemble(src)
    with open(sys.argv[2],"w") as f:
        for w in words:
            f.write(f"{w&0xffffffff:08x}\n")
    sys.stderr.write(f"assembled {len(words)} words -> {sys.argv[2]}\n")

if __name__=="__main__":
    main()
