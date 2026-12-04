# =============================================================================
# Programa de teste do RV32I single cycle (SD212_A510).
# Exercita todas as instrucoes suportadas pelo slide 29 do material.
# Montado por tools/asm.py; o resultado e o arquivo rtl/imem.hex.
# =============================================================================

# ------------------------------------------------- aritmetica registrador-reg.
    addi  x1,  x0, 2            # x1  = 2
    addi  x2,  x0, 4            # x2  = 4
    add   x3,  x1, x2           # x3  = 6
    sub   x4,  x2, x1           # x4  = 2
    and   x5,  x3, x2           # x5  = 4
    or    x6,  x1, x2           # x6  = 6
    xor   x7,  x3, x1           # x7  = 4
    sll   x8,  x1, x1           # x8  = 8
    srl   x9,  x2, x1           # x9  = 1
    addi  x10, x0, -8           # x10 = -8
    sra   x11, x10, x1          # x11 = -2
    slt   x12, x10, x1          # x12 = 1
    sltu  x13, x10, x1          # x13 = 0

# ------------------------------------------------------ U-type e imediatos
    lui   x14, 0x12345          # x14 = 0x12345000
    auipc x15, 0x0              # x15 = 56  (PC desta instrucao)
    ori   x16, x0,  255         # x16 = 255
    andi  x17, x10, 255         # x17 = 248
    xori  x18, x16, 255         # x18 = 0
    slli  x19, x1,  4           # x19 = 32
    srli  x20, x2,  1           # x20 = 2
    srai  x21, x10, 1           # x21 = -4
    slti  x22, x10, 0           # x22 = 1
    sltiu x23, x10, 1           # x23 = 0

# -------------------------------------------------------- loads e stores
    addi  x24, x0, 64           # base da area de dados
    sw    x14, 0(x24)           # mem[64..67] = 0x12345000
    lw    x25, 0(x24)           # x25 = 0x12345000
    sh    x16, 8(x24)           # mem[72..73] = 0x00FF
    lhu   x26, 8(x24)           # x26 = 255
    sb    x10, 16(x24)          # mem[80] = 0xF8
    lb    x27, 16(x24)          # x27 = -8   (extensao de sinal)

# ------------------------------------------------------- desvios condicionais
    beq   x1, x1, taken_eq      # tomado
    addi  x28, x0, 99           # nao deve executar
taken_eq:
    addi  x28, x0, 1            # x28 = 1

    bne   x1, x2, taken_ne      # tomado
    addi  x29, x0, 99           # nao deve executar
taken_ne:
    addi  x29, x0, 1            # x29 = 1

    blt   x10, x1, taken_lt     # -8 < 2 -> tomado
    addi  x30, x0, 99           # nao deve executar
taken_lt:
    addi  x30, x0, 1            # x30 = 1

    bgeu  x1, x10, not_taken    # 2 >= 0xFFFFFFF8 (sem sinal) -> falso
    addi  x31, x0, 1            # x31 = 1 (prova que nao desviou)
not_taken:

# -------------------------------------------------------------- jal e jalr
    jal   x24, after_jal        # x24 = PC+4 = 168 ; desvia
    addi  x31, x0, 99           # nao deve executar
    addi  x31, x0, 98           # nao deve executar
after_jal:
    sw    x24, 24(x0)           # mem[24..27] = 168

    jalr  x24, x24, 20          # x24 = PC+4 = 184 ; PC = 168 + 20 = 188
    addi  x31, x0, 97           # nao deve executar
    sw    x24, 28(x0)           # mem[28..31] = 184

# ------------------------------------------------------------------ halt
halt:
    jal   x0, halt              # laco infinito
