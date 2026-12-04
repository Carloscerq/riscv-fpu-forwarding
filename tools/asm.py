"""Montador minimo de RV32I: le um .s simples e gera o imem.hex."""
import re
import sys

R = {'add': ('0110011', '000', '0000000'), 'sub': ('0110011', '000', '0100000'),
     'sll': ('0110011', '001', '0000000'), 'slt': ('0110011', '010', '0000000'),
     'sltu': ('0110011', '011', '0000000'), 'xor': ('0110011', '100', '0000000'),
     'srl': ('0110011', '101', '0000000'), 'sra': ('0110011', '101', '0100000'),
     'or': ('0110011', '110', '0000000'), 'and': ('0110011', '111', '0000000')}

I = {'addi': ('0010011', '000'), 'slti': ('0010011', '010'), 'sltiu': ('0010011', '011'),
     'xori': ('0010011', '100'), 'ori': ('0010011', '110'), 'andi': ('0010011', '111')}

ISH = {'slli': ('0010011', '001', '0000000'), 'srli': ('0010011', '101', '0000000'),
       'srai': ('0010011', '101', '0100000')}

LD = {'lb': '000', 'lh': '001', 'lw': '010', 'lbu': '100', 'lhu': '101'}
ST = {'sb': '000', 'sh': '001', 'sw': '010'}
BR = {'beq': '000', 'bne': '001', 'blt': '100', 'bge': '101', 'bltu': '110', 'bgeu': '111'}


def reg(t):
    t = t.strip()
    assert t[0] == 'x', 'registrador invalido: %s' % t
    n = int(t[1:])
    assert 0 <= n < 32
    return n


def imm(t):
    t = t.strip()
    return int(t, 0)


def b(v, n):
    return format(v & ((1 << n) - 1), '0%db' % n)


def assemble(lines):
    # passo 1: rotulos
    labels, pc, prog = {}, 0, []
    for ln in lines:
        ln = ln.split('#')[0].strip()
        if not ln:
            continue
        m = re.match(r'^(\w+):\s*(.*)$', ln)
        if m:
            labels[m.group(1)] = pc
            ln = m.group(2).strip()
            if not ln:
                continue
        prog.append((pc, ln))
        pc += 4

    out = []
    for pc, ln in prog:
        parts = re.split(r'[\s,]+', ln)
        op = parts[0].lower()
        a = parts[1:]

        def target(tok):
            return labels[tok] - pc if tok in labels else imm(tok)

        if op in R:
            oc, f3, f7 = R[op]
            w = f7 + b(reg(a[1]), 5)[::1] if False else None
            bits = f7 + b(reg(a[2]), 5) + b(reg(a[1]), 5) + f3 + b(reg(a[0]), 5) + oc
        elif op in I:
            oc, f3 = I[op]
            bits = b(imm(a[2]), 12) + b(reg(a[1]), 5) + f3 + b(reg(a[0]), 5) + oc
        elif op in ISH:
            oc, f3, f7 = ISH[op]
            bits = f7 + b(imm(a[2]), 5) + b(reg(a[1]), 5) + f3 + b(reg(a[0]), 5) + oc
        elif op in LD:
            m = re.match(r'(-?\w+)\((x\d+)\)', a[1])
            bits = b(imm(m.group(1)), 12) + b(reg(m.group(2)), 5) + LD[op] + b(reg(a[0]), 5) + '0000011'
        elif op in ST:
            m = re.match(r'(-?\w+)\((x\d+)\)', a[1])
            v = imm(m.group(1))
            bits = b(v >> 5, 7) + b(reg(a[0]), 5) + b(reg(m.group(2)), 5) + ST[op] + b(v, 5) + '0100011'
        elif op in BR:
            v = target(a[2])
            vb = b(v, 13)  # vb[0] = bit12 ... vb[12] = bit0
            def bit(k):
                return vb[12 - k]
            bits = (bit(12) + vb[12 - 10:12 - 5 + 1] + b(reg(a[1]), 5) + b(reg(a[0]), 5)
                    + BR[op] + vb[12 - 4:12 - 1 + 1] + bit(11) + '1100011')
        elif op == 'jal':
            v = target(a[1])
            vb = b(v, 21)
            def bit(k):
                return vb[20 - k]
            bits = (bit(20) + vb[20 - 10:20 - 1 + 1] + bit(11) + vb[20 - 19:20 - 12 + 1]
                    + b(reg(a[0]), 5) + '1101111')
        elif op == 'jalr':
            bits = b(imm(a[2]), 12) + b(reg(a[1]), 5) + '000' + b(reg(a[0]), 5) + '1100111'
        elif op == 'lui':
            bits = b(imm(a[1]), 20) + b(reg(a[0]), 5) + '0110111'
        elif op == 'auipc':
            bits = b(imm(a[1]), 20) + b(reg(a[0]), 5) + '0010111'
        else:
            raise SystemExit('instrucao desconhecida: %s' % ln)

        assert len(bits) == 32, (ln, len(bits))
        out.append((pc, int(bits, 2), ln))
    return out


src = open(sys.argv[1]).read().splitlines()
res = assemble(src)

with open(sys.argv[2], 'w') as f:
    for pc, word, ln in res:
        f.write('%08x\n' % word)

# listagem pc -> instrucao, usada por tools/wave.py para rotular as figuras
lst = sys.argv[2].rsplit('.', 1)[0] + '.lst'
with open(lst, 'w') as f:
    for pc, word, ln in res:
        f.write('%d\t%08x\t%s\n' % (pc, word, re.sub(r'\s+', ' ', ln)))

for pc, word, ln in res:
    print('%3d  %08x  %s' % (pc // 4, word, ln))
