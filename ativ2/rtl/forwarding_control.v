`timescale 1ns / 1ps
// =============================================================================
// forwarding_control - Unidade de forwarding (Atividade 2, slide 11)
//
// Para cada operando que entra em EX decide de onde vem o valor:
//   2'b00  valor lido do register file em ID (vindo de ID/EX)
//   2'b10  resultado em EX/MEM   (produtora a distancia 1)
//   2'b01  valor de escrita em MEM/WB (produtora a distancia 2)
// Se as duas condicoes valem, EX/MEM ganha: e o valor mais recente.
// A distancia 3 nao passa por aqui: e coberta pelo bypass interno dos
// register files (Opcao A da Etapa 6).
//
// Operandos (os quatro forwarding_mux do slide 11):
//   fwdA   operando A da ALU  -> rs1, banco X sempre
//   fwdB   operando B da ALU  -> rs2, banco X (antes do mux do imediato;
//                                tambem e o dado do sw)
//   fwdFA  operando A da FPU  -> rs1, depois do mux fA: o banco e X ou F
//                                conforme srcA_isF (= fpuSrcA do Control)
//   fwdFB  operando B da FPU  -> rs2, banco F sempre (tambem e o dado do fsw)
//
// Cuidado com os dois bancos: f5 e x5 tem o mesmo numero mas sao registradores
// diferentes. Por isso a comparacao usa xWE/fWE do estagio, e nao um unico
// RegWrite. No banco X o x0 nunca e encaminhado; no banco F o f0 e comum.
// =============================================================================
module forwarding_control (rs1_IDEX, rs2_IDEX, srcA_isF,
                           rd_EXMEM, xWE_EXMEM, fWE_EXMEM,
                           rd_MEMWB, xWE_MEMWB, fWE_MEMWB,
                           fwdA, fwdB, fwdFA, fwdFB);
  input  [4:0] rs1_IDEX, rs2_IDEX;
  input        srcA_isF;
  input  [4:0] rd_EXMEM, rd_MEMWB;
  input        xWE_EXMEM, fWE_EXMEM, xWE_MEMWB, fWE_MEMWB;
  output [1:0] fwdA, fwdB, fwdFA, fwdFB;

  // "este estagio escreve um registrador valido do banco X / F"
  wire wrX_EXMEM = xWE_EXMEM && (rd_EXMEM != 5'd0);
  wire wrX_MEMWB = xWE_MEMWB && (rd_MEMWB != 5'd0);
  wire wrF_EXMEM = fWE_EXMEM;
  wire wrF_MEMWB = fWE_MEMWB;

  // seletor comum: prioridade para EX/MEM.
  // Todas as entradas vao como argumento: uma atribuicao continua que chama
  // uma funcao so e reavaliada quando os ARGUMENTOS mudam, entao a funcao nao
  // pode ler rd_EXMEM/rd_MEMWB diretamente do modulo.
  function [1:0] sel;
    input       wrEXMEM, wrMEMWB;
    input [4:0] rdEXMEM, rdMEMWB, rs;
    begin
      if (wrEXMEM && (rdEXMEM == rs))      sel = 2'b10;   // EX/MEM
      else if (wrMEMWB && (rdMEMWB == rs)) sel = 2'b01;   // MEM/WB
      else                                 sel = 2'b00;   // register file
    end
  endfunction

  // ALU: banco X
  assign fwdA  = sel(wrX_EXMEM, wrX_MEMWB, rd_EXMEM, rd_MEMWB, rs1_IDEX);
  assign fwdB  = sel(wrX_EXMEM, wrX_MEMWB, rd_EXMEM, rd_MEMWB, rs2_IDEX);

  // FPU A: banco indicado por srcA_isF (como no exemplo do guia)
  assign fwdFA = srcA_isF ? sel(wrF_EXMEM, wrF_MEMWB, rd_EXMEM, rd_MEMWB, rs1_IDEX)
                          : sel(wrX_EXMEM, wrX_MEMWB, rd_EXMEM, rd_MEMWB, rs1_IDEX);

  // FPU B: banco F
  assign fwdFB = sel(wrF_EXMEM, wrF_MEMWB, rd_EXMEM, rd_MEMWB, rs2_IDEX);

endmodule
