"""Gera figuras SVG de formas de onda a partir do riscv.vcd.

Uso:  python3 tools/wave.py riscv.vcd rtl/imem.lst docs/

Nao depende de bibliotecas externas: le o VCD, monta a linha do tempo de
cada sinal e desenha o SVG diretamente.
"""
import os
import re
import sys

# ---------------------------------------------------------------- VCD parser


def parse_vcd(path):
    """Devolve (sinais, fim) onde sinais = {caminho: [(tempo, valor), ...]}."""
    ids = {}            # id curto -> lista de caminhos completos
    scope = []
    timeline = {}       # id curto -> [(t, valor)]
    t = 0
    in_defs = True

    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line:
                continue

            if in_defs:
                if line.startswith('$scope'):
                    scope.append(line.split()[2])
                elif line.startswith('$upscope'):
                    scope.pop()
                elif line.startswith('$var'):
                    p = line.split()
                    sid, name = p[3], p[4]
                    full = '.'.join(scope + [name])
                    ids.setdefault(sid, []).append(full)
                    timeline.setdefault(sid, [])
                elif line.startswith('$enddefinitions'):
                    in_defs = False
                continue

            if line[0] == '#':
                t = int(line[1:])
            elif line[0] in 'bB':
                val, sid = line[1:].split()
                timeline[sid].append((t, val))
            elif line[0] in 'rR':
                continue
            elif line[0] in '01xXzZ':
                timeline[line[0]] if False else None
                sid = line[1:]
                timeline.setdefault(sid, []).append((t, line[0]))

    end = t
    sig = {}
    for sid, paths in ids.items():
        for p in paths:
            sig[p] = timeline.get(sid, [])
    return sig, end


def value_at(series, t):
    """Valor de um sinal no instante t (ultimo valor <= t)."""
    out = None
    for tt, v in series:
        if tt <= t:
            out = v
        else:
            break
    return out


def to_int(v):
    if v is None:
        return None
    v = v.lstrip('b')
    if any(c in 'xzXZ' for c in v):
        return None
    return int(v, 2)


def canon(v):
    """Forma canonica de um valor do VCD.

    Simuladores diferentes escrevem o mesmo valor com larguras diferentes
    ('b100' x 'b00000100') e alguns repetem o registro mesmo sem mudanca.
    Comparar a forma canonica, e nao a string crua, faz o desenho ficar
    igual para o VCD do iverilog e o do Xcelium.
    """
    if v is None:
        return None
    s = v.lstrip('b')
    if any(c in 'xzXZ' for c in s):
        if set(s) <= set('xX'):
            return 'x'
        if set(s) <= set('zZ'):
            return 'z'
        return s.lstrip('0') or '0'
    return str(int(s, 2))


# ------------------------------------------------------------- formatadores

def fmt_hex(v, width=32):
    n = to_int(v)
    return 'x' if n is None else '%0*X' % (max(1, width // 4), n)


def fmt_dec(v, width=32):
    n = to_int(v)
    return 'x' if n is None else str(n)


def fmt_sdec(v, width=32):
    n = to_int(v)
    if n is None:
        return 'x'
    if n >= (1 << (width - 1)):
        n -= (1 << width)
    return str(n)


def fmt_map(table, fallback=fmt_dec):
    def f(v, width=32):
        n = to_int(v)
        if n is None:
            return 'x'
        return table.get(n, fallback(v, width))
    return f


ALU_OPS = {0: 'ADD', 1: 'SUB', 2: 'AND', 3: 'OR', 4: 'XOR', 5: 'SLL', 6: 'SRL',
           7: 'SRA', 8: 'EQ', 9: 'ULT', 10: 'UGTE', 11: 'SLT', 12: 'SGTE'}
PCSEL = {0: '0 PC+4', 1: '1 ALU', 2: '2 PC+imm'}
REGSEL = {0: '0 RAM', 1: '1 ALU', 2: '2 imm', 3: '3 PC+4'}
MEMMODE = {0: '0 word', 1: '1 hw u', 2: '2 hw s', 3: '3 b u', 4: '4 byte s'}


# ------------------------------------------------------------- desenho SVG

ROW_H = 30
ROW_GAP = 8
LABEL_W = 132
TOP = 70
BOT = 34
FONT = 'ui-monospace, "DejaVu Sans Mono", Menlo, Consolas, monospace'

C_BG = '#ffffff'
C_GRID = '#e6e6e6'
C_EDGE = '#c8c8c8'
C_TXT = '#111111'
C_SIG = '#1a1a1a'
C_BUS = '#f2f6fb'
C_BUSE = '#2f6fb0'
C_CLK = '#444444'
C_HL = '#fff3cd'
C_HLE = '#e0a800'

# Transitorios mais curtos que isto (em ps) nao sao desenhados: num RTL sem
# atraso eles tem largura zero e so aparecem no VCD de alguns simuladores.
GLITCH_PS = 100


def esc(s):
    return (s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;'))


def render(vcd, rows, t0, t1, out, title, subtitle='', marks=None, highlights=None,
           px_per_ns=11.0, clk='tb_riscv.clk'):
    """rows: lista de dicts {label, sig, kind, fmt, width, color}"""
    sig, _ = vcd
    ns = 1000.0                                    # 1 ns em ps (timescale 1ps)
    span_ns = (t1 - t0) / ns
    plot_w = span_ns * px_per_ns
    W = LABEL_W + plot_w + 24
    H = TOP + len(rows) * (ROW_H + ROW_GAP) + BOT

    def x(t):
        return LABEL_W + (t - t0) / ns * px_per_ns

    s = []
    s.append('<svg xmlns="http://www.w3.org/2000/svg" width="%.0f" height="%.0f" '
             'viewBox="0 0 %.0f %.0f" font-family=\'%s\'>' % (W, H, W, H, FONT))
    s.append('<rect width="100%%" height="100%%" fill="%s"/>' % C_BG)
    s.append('<text x="12" y="22" font-size="14" font-weight="700" fill="%s">%s</text>'
             % (C_TXT, esc(title)))
    if subtitle:
        s.append('<text x="12" y="39" font-size="11" fill="#555555">%s</text>'
                 % esc(subtitle))

    # ---------------------------------------------------- faixas destacadas
    for h in (highlights or []):
        hx0, hx1 = x(h[0]), x(h[1])
        s.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" '
                 'stroke="%s" stroke-dasharray="3 2" opacity="0.55"/>'
                 % (hx0, TOP - 10, hx1 - hx0, H - TOP - BOT + 16, C_HL, C_HLE))
        if len(h) > 2:
            s.append('<text x="%.1f" y="%.1f" font-size="10" font-weight="700" '
                     'fill="#8a6d00" text-anchor="middle">%s</text>'
                     % ((hx0 + hx1) / 2, TOP - 15, esc(h[2])))

    # ------------------------------------------------- grade por borda de clock
    edges = [t for t, v in sig[clk] if v == '1' and t0 <= t <= t1]
    for t in edges:
        s.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" '
                 'stroke-width="1"/>' % (x(t), TOP - 10, x(t), H - BOT + 6, C_GRID))

    # ------------------------------------------------------------ eixo e ciclos
    for i, t in enumerate(edges):
        s.append('<text x="%.1f" y="%.1f" font-size="9" fill="#888888" '
                 'text-anchor="middle">%d</text>' % (x(t), H - BOT + 20, int(t / ns)))
    s.append('<text x="%.1f" y="%.1f" font-size="9" fill="#888888">ns</text>'
             % (LABEL_W - 22, H - BOT + 20))

    for mt, lbl in (marks or []):
        s.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#c0392b" '
                 'stroke-width="1" stroke-dasharray="4 3"/>'
                 % (x(mt), TOP - 10, x(mt), H - BOT + 6))
        s.append('<text x="%.1f" y="%.1f" font-size="10" fill="#c0392b" '
                 'text-anchor="middle">%s</text>' % (x(mt), TOP - 15, esc(lbl)))

    # ------------------------------------------------------------------ linhas
    y = TOP
    for r in rows:
        kind = r.get('kind', 'bus')
        label = r['label']
        s.append('<text x="%.0f" y="%.1f" font-size="11" fill="%s" '
                 'text-anchor="end">%s</text>'
                 % (LABEL_W - 10, y + ROW_H / 2 + 4, C_TXT, esc(label)))
        s.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" '
                 'stroke-width="1"/>' % (LABEL_W, y + ROW_H + 4, LABEL_W + plot_w,
                                         y + ROW_H + 4, '#f0f0f0'))

        series = sig.get(r['sig'], [])
        top, bottom = y + 3, y + ROW_H - 3

        if kind == 'wave':                                   # sinal de 1 bit
            col = r.get('color', C_SIG)
            # trilho do nivel 0, para distinguir um sinal preso em 1
            s.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#d8d8d8" '
                     'stroke-width="1" stroke-dasharray="2 3"/>'
                     % (LABEL_W, bottom, LABEL_W + plot_w, bottom))
            raw = []
            cur = '1' if value_at(series, t0) == '1' else '0'
            start = t0
            for tt, v in series:
                if tt <= t0 or tt > t1:
                    continue
                nv = '1' if v == '1' else '0'
                if nv != cur:
                    raw.append((start, tt, cur))
                    start, cur = tt, nv
            raw.append((start, t1, cur))

            # mesma filtragem dos barramentos: pulsos de largura zero da
            # borda de clock nao sao desenhados (ver GLITCH_PS)
            segs = []
            for seg in raw:
                if segs and (seg[1] - seg[0] < GLITCH_PS
                             or seg[2] == segs[-1][2]):
                    segs[-1] = (segs[-1][0], seg[1], segs[-1][2])
                else:
                    segs.append(seg)

            pts = []
            for (a, bb, v) in segs:
                lvl = top if v == '1' else bottom
                pts.append((x(a), lvl))
                pts.append((x(bb), lvl))
            d = ' '.join('%.1f,%.1f' % p for p in pts)
            area = (' '.join('%.1f,%.1f' % p for p in
                             [(x(t0), bottom)] + pts + [(x(t1), bottom)]))
            s.append('<polygon points="%s" fill="%s" opacity="0.13"/>' % (area, col))
            s.append('<polyline points="%s" fill="none" stroke="%s" '
                     'stroke-width="1.6"/>' % (d, col))

        else:                                                # barramento
            fmt = r.get('fmt', fmt_hex)
            width = r.get('width', 32)
            raw = []
            cur = value_at(series, t0)
            start = t0
            for tt, v in series:
                if tt <= t0 or tt > t1:
                    continue
                if canon(v) != canon(cur):
                    raw.append((start, tt, cur))
                    start, cur = tt, v
            raw.append((start, t1, cur))

            # O Xcelium registra os transitorios combinacionais de largura
            # zero da borda de clock; o iverilog nao. Descartar o que dura
            # menos que GLITCH_PS e juntar vizinhos iguais faz as duas
            # ferramentas produzirem exatamente a mesma figura.
            segs = []
            for seg in raw:
                if segs and (seg[1] - seg[0] < GLITCH_PS
                             or canon(seg[2]) == canon(segs[-1][2])):
                    segs[-1] = (segs[-1][0], seg[1], segs[-1][2])
                else:
                    segs.append(seg)

            k = 4.0                                          # largura do chanfro
            for (a, bb, v) in segs:
                xa, xb = x(a), x(bb)
                if xb - xa < 1.2:
                    continue
                kk = min(k, (xb - xa) / 2)
                d = ('M %.1f %.1f L %.1f %.1f L %.1f %.1f L %.1f %.1f '
                     'L %.1f %.1f L %.1f %.1f Z'
                     % (xa, (top + bottom) / 2, xa + kk, top, xb - kk, top,
                        xb, (top + bottom) / 2, xb - kk, bottom, xa + kk, bottom))
                s.append('<path d="%s" fill="%s" stroke="%s" stroke-width="1.2"/>'
                         % (d, r.get('fill', C_BUS), r.get('color', C_BUSE)))
                txt = r['text'](v, a) if 'text' in r else fmt(v, width)
                avail = xb - xa - 6
                if txt and avail > 14:
                    fs = 10.5
                    if len(txt) * fs * 0.6 > avail:
                        fs = max(6.5, avail / (len(txt) * 0.62))
                    s.append('<text x="%.1f" y="%.1f" font-size="%.1f" fill="%s" '
                             'text-anchor="middle">%s</text>'
                             % ((xa + xb) / 2, (top + bottom) / 2 + fs * 0.36, fs,
                                r.get('tcolor', '#16416b'), esc(txt)))

        y += ROW_H + ROW_GAP

    s.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="none" '
             'stroke="%s"/>' % (LABEL_W, TOP - 10, plot_w, H - TOP - BOT + 16, C_EDGE))
    s.append('</svg>')

    with open(out, 'w') as f:
        f.write('\n'.join(s))
    print('%s  (%d x %d)' % (out, W, H))


# ------------------------------------------------------------------- figuras

def main():
    vcd_path, lst_path, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
    os.makedirs(outdir, exist_ok=True)

    vcd = parse_vcd(vcd_path)
    sig = vcd[0]

    disasm = {}
    for ln in open(lst_path):
        pc, word, txt = ln.rstrip('\n').split('\t')
        disasm[int(pc)] = txt

    def pc_text(v, t):
        n = to_int(v)
        return disasm.get(n, '')

    D = 'tb_riscv.dut.'

    def row(label, name, **kw):
        d = {'label': label, 'sig': D + name}
        d.update(kw)
        return d

    r_clk = {'label': 'clk', 'sig': 'tb_riscv.clk', 'kind': 'wave', 'color': C_CLK}
    r_rst = {'label': 'rst', 'sig': 'tb_riscv.rst', 'kind': 'wave', 'color': '#c0392b'}
    r_pc = row('pc_out', 'pc_out', fmt=fmt_dec)
    r_instr = row('instr', 'instr')
    r_dis = row('instrucao', 'pc_out', text=pc_text, fill='#eef7ee',
                color='#4a8a4a', tcolor='#1d5c1d')

    ns = 1000

    # ---- figura 1: reset, busca e escrita no banco de registradores ---------
    render(vcd,
           [r_clk, r_rst, r_pc, r_instr, r_dis,
            row('AluOp', 'AluOp', width=4, fmt=fmt_map(ALU_OPS)),
            row('alu_a', 'alu_a', fmt=fmt_dec),
            row('alu_b', 'alu_b', fmt=fmt_dec),
            row('alu_result', 'alu_result', fmt=fmt_dec),
            row('regWE', 'regWE', kind='wave', color='#8e44ad'),
            row('RegSel', 'RegSel', width=2, fmt=fmt_map(REGSEL)),
            row('wr_data', 'wr_data', fmt=fmt_dec)],
           0, 85 * ns, os.path.join(outdir, 'fig1_reset_busca.svg'),
           'Figura 1 - Reset, busca e escrita no banco de registradores',
           'rst solta em 20 ns; a partir dai uma instrucao por ciclo de clock. '
           'PC avanca de 4 em 4 e regWE confirma a escrita.',
           marks=[(20 * ns, 'rst = 0')],
           px_per_ns=13.5)

    # ---- figura 2: ALU e imediatos -----------------------------------------
    render(vcd,
           [r_clk, r_pc, r_dis,
            row('AluOp', 'AluOp', width=4, fmt=fmt_map(ALU_OPS)),
            row('rs1Sel', 'rs1Sel', kind='wave', color='#8e44ad'),
            row('rs2Sel', 'rs2Sel', kind='wave', color='#8e44ad'),
            row('ext_imm', 'ext_imm', fmt=fmt_sdec),
            row('alu_a', 'alu_a', fmt=fmt_sdec),
            row('alu_b', 'alu_b', fmt=fmt_sdec),
            row('alu_result (hex)', 'alu_result'),
            row('wr_data (dec)', 'wr_data', fmt=fmt_sdec)],
           125 * ns, 255 * ns, os.path.join(outdir, 'fig2_alu_imediatos.svg'),
           'Figura 2 - Operacoes da ALU, extensao de sinal, LUI e AUIPC',
           'sra/slt/sltu com operando negativo, LUI (0x12345000) e AUIPC '
           '(rs1Sel=1 seleciona o PC).',
           px_per_ns=11.0)

    # ---- figura 3: memoria de dados ----------------------------------------
    render(vcd,
           [r_clk, r_pc, r_dis,
            row('alu_result (end.)', 'alu_result', fmt=fmt_dec),
            row('memWE', 'memWE', kind='wave', color='#c0392b'),
            row('memMode', 'memMode', width=3, fmt=fmt_map(MEMMODE)),
            row('rdout2 (wd)', 'rdout2'),
            row('mem_rdata (rd)', 'mem_rdata'),
            row('RegSel', 'RegSel', width=2, fmt=fmt_map(REGSEL)),
            row('regWE', 'regWE', kind='wave', color='#8e44ad'),
            row('wr_data', 'wr_data')],
           252 * ns, 316 * ns, os.path.join(outdir, 'fig3_memoria.svg'),
           'Figura 3 - Acessos a memoria de dados (sw/lw, sh/lhu, sb/lb)',
           'memMode muda com a largura do acesso; lb devolve FFFFFFF8, '
           'ou seja, -8 com extensao de sinal.',
           highlights=[(295 * ns, 305 * ns, 'sb: escreve 1 byte'),
                       (305 * ns, 315 * ns, 'lb: estende o sinal')],
           px_per_ns=17.0)

    # ---- figura 4: desvios condicionais ------------------------------------
    render(vcd,
           [r_clk, r_pc, r_dis,
            row('AluOp', 'AluOp', width=4, fmt=fmt_map(ALU_OPS)),
            row('alu_a', 'alu_a', fmt=fmt_sdec),
            row('alu_b', 'alu_b', fmt=fmt_sdec),
            row('jump', 'jump', kind='wave', color='#c0392b'),
            row('PCSel', 'PCSel', width=2, fmt=fmt_map(PCSEL)),
            row('ext_imm', 'ext_imm', fmt=fmt_sdec),
            row('pc_plus_imm', 'pc_plus_imm', fmt=fmt_dec),
            row('pc_next', 'pc_next', fmt=fmt_dec),
            row('regWE', 'regWE', kind='wave', color='#8e44ad')],
           312 * ns, 398 * ns, os.path.join(outdir, 'fig4_desvios.svg'),
           'Figura 4 - Desvios condicionais (beq, bne, blt tomados; bgeu nao tomado)',
           'jump vem do bit 0 do resultado da ALU. PCSel=2 desvia para PC+imm; '
           'PCSel=0 segue para PC+4.',
           highlights=[(315 * ns, 325 * ns, 'beq tomado'),
                       (375 * ns, 385 * ns, 'bgeu NAO tomado')],
           px_per_ns=15.0)

    # ---- figura 5: jal / jalr ----------------------------------------------
    render(vcd,
           [r_clk, r_pc, r_dis,
            row('PCSel', 'PCSel', width=2, fmt=fmt_map(PCSEL)),
            row('RegSel', 'RegSel', width=2, fmt=fmt_map(REGSEL)),
            row('pc_plus4', 'pc_plus4', fmt=fmt_dec),
            row('pc_plus_imm', 'pc_plus_imm', fmt=fmt_dec),
            row('alu_result', 'alu_result', fmt=fmt_dec),
            row('pc_next', 'pc_next', fmt=fmt_dec),
            row('regWE', 'regWE', kind='wave', color='#8e44ad'),
            row('wr_data (link)', 'wr_data', fmt=fmt_dec)],
           392 * ns, 450 * ns, os.path.join(outdir, 'fig5_jal_jalr.svg'),
           'Figura 5 - Saltos incondicionais jal e jalr',
           'RegSel=3 grava o endereco de retorno (PC+4); jal usa PCSel=2 '
           '(PC+imm) e jalr usa PCSel=1 (resultado da ALU).',
           highlights=[(395 * ns, 405 * ns, 'jal: link=168, PC->176'),
                       (415 * ns, 425 * ns, 'jalr: link=184, PC->188')],
           px_per_ns=19.0)


if __name__ == '__main__':
    main()
