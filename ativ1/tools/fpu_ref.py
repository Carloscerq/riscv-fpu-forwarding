"""Modelo de referencia da FPU (exato, com Fraction) e gerador de vetores.

Uso:  python3 tools/fpu_ref.py tb/fpu_vectors.hex
Cada linha do arquivo: op rm a b esperado   (hex, lidos pelo tb_fpu.v)
Segue as mesmas simplificacoes do rtl/fpu.v: flush-to-zero e NaN canonico.
"""
import random
import sys
from fractions import Fraction as F

QNAN = 0x7FC00000


def dec(x):
    s, e, f = x >> 31, (x >> 23) & 0xFF, x & 0x7FFFFF
    if e == 0xFF:
        return 'nan' if f else ('-inf' if s else 'inf')
    if e == 0:
        return F(0), s
    return (-1 if s else 1) * F((1 << 23) | f, 1 << 23) * F(2) ** (e - 127), s


def rnd_int(v, rm, sign):
    """Arredonda o racional v >= 0 para inteiro conforme rm."""
    q, r = divmod(v.numerator, v.denominator)
    frac = F(r, v.denominator)
    if rm == 1 or frac == 0:
        return q
    if rm == 2:
        return q + 1 if sign else q
    if rm == 3:
        return q if sign else q + 1
    if frac > F(1, 2):
        return q + 1
    if frac < F(1, 2):
        return q
    return q + 1 if rm == 4 else q + (q & 1)


def enc(v, rm, sign):
    if v == 0:
        return sign << 31
    mag = abs(v)
    e = 0
    while mag >= 2:
        mag /= 2; e += 1
    while mag < 1:
        mag *= 2; e -= 1
    m = rnd_int(mag * (1 << 23), rm, sign)
    if m == 1 << 24:
        m >>= 1; e += 1
    if e > 127:
        if rm == 1 or (rm == 2 and not sign) or (rm == 3 and sign):
            return (sign << 31) | 0x7F7FFFFF
        return (sign << 31) | 0x7F800000
    if e < -126:
        return sign << 31
    return (sign << 31) | ((e + 127) << 23) | (m & 0x7FFFFF)


def fpu(op, rm, a, b):
    rmode = 0 if rm > 4 else rm
    if op == 4:
        return a
    if op == 2:
        v = a - (1 << 32) if a >> 31 else a
        return enc(F(v), rmode, 1 if v < 0 else 0)
    da = dec(a)
    if op == 3:
        if da == 'nan' or da == 'inf':
            return 0x7FFFFFFF
        if da == '-inf':
            return 0x80000000
        v, s = da
        i = rnd_int(abs(v), rmode, s)
        i = -i if s else i
        i = max(min(i, 2**31 - 1), -2**31)
        return i & 0xFFFFFFFF
    db = dec(b)
    sa, sb = a >> 31, b >> 31
    if 'nan' in (da, db):
        return QNAN
    if op == 0:
        if isinstance(da, str) and isinstance(db, str):
            return QNAN if da != db else a
        if isinstance(da, str):
            return a
        if isinstance(db, str):
            return b
        va, vb = da[0], db[0]
        if va == 0 and vb == 0:
            return ((sa & sb) | ((sa | sb) & (rmode == 2))) << 31
        if va == 0:
            return b
        if vb == 0:
            return a
        r = va + vb
        if r == 0:
            return (rmode == 2) << 31
        return enc(r, rmode, 1 if r < 0 else 0)
    # fmul
    s = sa ^ sb
    za = not isinstance(da, str) and da[0] == 0
    zb = not isinstance(db, str) and db[0] == 0
    if (isinstance(da, str) and zb) or (isinstance(db, str) and za):
        return QNAN
    if isinstance(da, str) or isinstance(db, str):
        return (s << 31) | 0x7F800000
    if za or zb:
        return s << 31
    r = da[0] * db[0]
    return enc(r, rmode, s)


def rnd_float(r):
    k = r.random()
    if k < 0.1:
        return r.choice([0, 0x80000000, 0x7F800000, 0xFF800000, 0x7FC00000,
                         0x3F800000, 0xBF800000, 0x7F7FFFFF, 0x00800000])
    if k < 0.6:   # expoentes proximos: exercita cancelamento e alinhamento
        return (r.getrandbits(1) << 31) | (r.randint(110, 145) << 23) | r.getrandbits(23)
    return (r.getrandbits(1) << 31) | (r.randint(1, 254) << 23) | r.getrandbits(23)


if __name__ == '__main__':
    r = random.Random(212)
    vec = [  # testes do guia (Etapa 0) e os valores da secao 6.1
        (0, 7, 0x3FC00000, 0x40100000),   # 1.5 + 2.25 = 3.75 -> 0x40700000
        (2, 7, 5, 0),                     # 5 -> 0x40A00000
        (2, 7, 72090, 0), (2, 7, 163840, 0), (2, 7, 0xFFFC4000, 0), (2, 7, 270336, 0),
        (4, 0, 0x37800074, 0),
        (1, 7, 0x478CCD00, 0x37800074), (1, 7, 0x48200000, 0x37800074),
        (1, 7, 0xC8700000, 0x37800074), (1, 7, 0x48840000, 0x37800074),
        (0, 7, 0x3F8CCD80, 0x40200091), (0, 7, 0x40666751, 0xC07000DA),
        (0, 7, 0xBE199890, 0x40840078),
        (3, 1, 0x407E6767, 0), (3, 0, 0x407E6767, 0),   # rtz -> 3, rne -> 4
    ]
    for op in (0, 1):
        for _ in range(4000):
            vec.append((op, r.choice([0, 1, 2, 3, 4, 7]), rnd_float(r), rnd_float(r)))
    for _ in range(1500):
        vec.append((2, r.choice([0, 1, 2, 3, 4, 7]), r.getrandbits(32) >> r.randint(0, 31), 0))
        vec.append((2, r.choice([0, 1, 2, 3, 4, 7]), r.getrandbits(32), 0))
    for _ in range(3000):
        e = r.randint(100, 160)
        a = (r.getrandbits(1) << 31) | (e << 23) | r.getrandbits(23)
        vec.append((3, r.choice([0, 1, 2, 3, 4, 7]), a if r.random() > .05 else rnd_float(r), 0))
    for i in range(16):  # meios exatos: testam o empate em RNE e RMM
        a = (r.getrandbits(1) << 31) | ((127 + r.randint(-1, 5)) << 23) | (r.getrandbits(20) << 3 & 0x7FFFFF) | 0x400000 >> r.randint(0,6)
        for m in (0, 1, 2, 3, 4):
            vec.append((3, m, a, 0))
    with open(sys.argv[1], 'w') as f:
        for op, rm, a, b in vec:
            f.write('%x %x %08x %08x %08x\n' % (op, rm, a, b, fpu(op, rm, a, b)))
    for op, rm, a, b in vec[:16]:
        print('op=%d rm=%d a=%08x b=%08x -> %08x' % (op, rm, a, b, fpu(op, rm, a, b)))
    print(len(vec), 'vetores')
