`timescale 1ns / 1ps
// =============================================================================
// tb_forwarding - Teste isolado da forwarding_control (Etapa 5 do guia)
//
// Os 4 casos pedidos no guia, mais tres casos de borda:
//   1) distancia 1            -> 10 (EX/MEM)
//   2) distancia 2            -> 01 (MEM/WB)
//   3) as duas ao mesmo tempo -> 10 (EX/MEM vence)
//   4) falso positivo entre bancos: fadd.s f5 seguido de quem le x5 -> 00
//   5) x0 nunca e encaminhado
//   6) f0 E encaminhado (no banco F, f0 e comum)
//   7) operando A da FPU vindo do banco X (fcvt.s.w f1, x5 depois de lw x5)
//   8-9) so o rd muda: a saida precisa ser reavaliada
// =============================================================================
module tb_forwarding;
  reg  [4:0] rs1, rs2, rdEM, rdMW;
  reg        isF, xEM, fEM, xMW, fMW;
  wire [1:0] fwdA, fwdB, fwdFA, fwdFB;
  integer errors;

  forwarding_control dut (
    .rs1_IDEX(rs1), .rs2_IDEX(rs2), .srcA_isF(isF),
    .rd_EXMEM(rdEM), .xWE_EXMEM(xEM), .fWE_EXMEM(fEM),
    .rd_MEMWB(rdMW), .xWE_MEMWB(xMW), .fWE_MEMWB(fMW),
    .fwdA(fwdA), .fwdB(fwdB), .fwdFA(fwdFA), .fwdFB(fwdFB));

  task caso;
    input [8*60-1:0] desc;
    input [4:0] r1, r2;  input f;
    input [4:0] dEM; input wxEM, wfEM;
    input [4:0] dMW; input wxMW, wfMW;
    input [7:0] esp;     // {fwdA, fwdB, fwdFA, fwdFB}
    begin
      rs1 = r1; rs2 = r2; isF = f;
      rdEM = dEM; xEM = wxEM; fEM = wfEM;
      rdMW = dMW; xMW = wxMW; fMW = wfMW;
      #1;
      $display("%-58s fwdA=%b fwdB=%b fwdFA=%b fwdFB=%b %s", desc, fwdA, fwdB, fwdFA, fwdFB,
               ({fwdA, fwdB, fwdFA, fwdFB} === esp) ? "[ok]" : "[FALHA]");
      if ({fwdA, fwdB, fwdFA, fwdFB} !== esp) errors = errors + 1;
    end
  endtask

  initial
  begin
    errors = 0;
    //       descricao                                                rs1 rs2 isF  rdEM xEM fEM  rdMW xMW fMW   A  B  FA FB
    caso("1) dist. 1: fadd.s f5,f1,f2 -> fadd.s f6,f5,f3",            5,  3, 1,    5, 0, 1,    0, 0, 0,  8'b00_00_10_00);
    caso("2) dist. 2: fmul.s f2,..    -> fadd.s f5,f1,f2",            1,  2, 1,    1, 0, 0,    2, 0, 1,  8'b00_00_00_01);
    caso("3) as duas: f5 em EX/MEM e em MEM/WB -> EX/MEM vence",      5,  5, 1,    5, 0, 1,    5, 0, 1,  8'b00_00_10_10);
    caso("4) falso positivo: fadd.s f5 -> addi x1, x5, 1",            5,  0, 0,    5, 0, 1,    5, 0, 1,  8'b00_00_00_00);
    caso("5) x0 nunca e encaminhado (xWE com rd = 0)",                0,  0, 0,    0, 1, 0,    0, 1, 0,  8'b00_00_00_00);
    caso("6) f0 e comum: fadd.s f0 -> fadd.s f1, f0, f0",             0,  0, 1,    0, 0, 1,    0, 0, 0,  8'b00_00_10_10);
    caso("7) lw x5 (dist. 2) -> fcvt.s.w f1, x5 (A da FPU do banco X)",5, 0, 0,    9, 1, 0,    5, 1, 0,  8'b01_00_01_00);
    caso("   sw x9 depois de fcvt.w.s x9 (dado do sw = fwdB)",        0,  9, 0,    9, 1, 0,    0, 0, 0,  8'b00_10_00_00);
    // regressao: so o rd muda (mesmos rs e WE) e a saida tem que acompanhar
    caso("   (prepara: f5 em EX/MEM, f0 em MEM/WB)",                  5,  3, 1,    5, 0, 1,    0, 0, 1,  8'b00_00_10_00);
    caso("8) so rd_EXMEM muda (5 -> 6): nao encaminha mais",          5,  3, 1,    6, 0, 1,    0, 0, 1,  8'b00_00_00_00);
    caso("9) so rd_MEMWB muda (0 -> 3): fwdFB = 01",                  5,  3, 1,    6, 0, 1,    3, 0, 1,  8'b00_00_00_01);

    $display("");
    if (errors == 0) $display(">>> FORWARDING_CONTROL OK");
    else             $display(">>> FORWARDING_CONTROL: %0d falha(s)", errors);
    $finish;
  end
endmodule
