# gerado por tools/bolhas.py a partir de prog_ativ2_fonte.s (forwarding=True, bypass=False)
        lw       x5, 0(x0)          # val1 =  72090  (1.1   em Q16.16)
        lw       x6, 4(x0)          # val2 = 163840  (2.5)
        lw       x7, 8(x0)          # val3 = -245760 (-3.75)
        lw       x8, 12(x0)         # val4 = 270336  (4.125)
        fcvt.s.w f1, x5             # converte o VALOR inteiro para float
        fcvt.s.w f2, x6             
        fcvt.s.w f3, x7             
        fcvt.s.w f4, x8             
        lui      x10, 0x37800       # li x10, 0x37800074  (parte alta)
        addi     x10, x10, 0x074    # (parte baixa)
        fmv.w.x  f9, x10            # f9 = 2^-16 (copia os BITS)
        fmul.s   f1, f1, f9         # corrige Q16.16
        fmul.s   f2, f2, f9         
        nop                         # bolha (hazard de dados)
        fmul.s   f3, f3, f9         
        fmul.s   f4, f4, f9         
        fadd.s   f5, f1, f2         
        nop                         # bolha (hazard de dados)
        fadd.s   f6, f5, f3         
        fadd.s   f7, f6, f4         # resultado final FP
        fsw      f7, 16(x0)         # result_fp
        fcvt.w.s x9, f7, rtz        # float -> inteiro, truncando
        sw       x9, 20(x0)         # result_int
end:    beq      x0, x0, end        # laco infinito
        nop                         # apos o desvio (sem flush)
        nop                         # apos o desvio (sem flush)
        nop                         # apos o desvio (sem flush)
