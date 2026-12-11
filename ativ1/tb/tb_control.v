`timescale 1ns / 1ps
// =============================================================================
// tb_control - Testbench do Control (Etapa 2 do guia)
//
// Aplica cada uma das 22 instrucoes do programa (prog/prog_ativ1.hex) mais o
// nop, imprime a tabela de sinais e confere as colunas da tabela do guia
// (xWE, fWE, fpuOp, fpuSrcA, resultSel, memWrite, storeSrc, memToReg).
// =============================================================================
module tb_control;
  reg  [31:0] instr;
  wire        xWE, fWE, aluSrc, fpuSrcA, storeSrc, memWrite, memToReg;
  wire        branch, brInv, jal, jalr;
  wire  [3:0] aluOp;
  wire  [1:0] aluSrcA, resultSel;
  wire  [2:0] fpuOp, fpuRm, memMode;

  control dut (.instr(instr), .xWE(xWE), .fWE(fWE), .aluOp(aluOp), .aluSrcA(aluSrcA),
               .aluSrc(aluSrc), .fpuOp(fpuOp), .fpuSrcA(fpuSrcA), .fpuRm(fpuRm),
               .resultSel(resultSel), .storeSrc(storeSrc), .memWrite(memWrite),
               .memToReg(memToReg), .memMode(memMode), .branch(branch),
               .brInv(brInv), .jal(jal), .jalr(jalr));

  reg [31:0] prog [0:22];
  reg [8*24-1:0] nome [0:22];
  integer i, errors;

  function [8*7-1:0] fop;
    input [2:0] op;
    case (op)
      3'b000: fop = "add";     3'b001: fop = "mul";
      3'b010: fop = "cvt_s_w"; 3'b011: fop = "cvt_w_s";
      3'b100: fop = "mv_w_x";  default: fop = "?";
    endcase
  endfunction

  function [8*4-1:0] rsel;
    input [1:0] s;
    case (s) 2'b00: rsel = "ALU"; 2'b01: rsel = "FPU"; 2'b10: rsel = "PC+4"; default: rsel = "?"; endcase
  endfunction

  // esperado: {xWE, fWE, fpuOp[2:0], fpuSrcA, resultSel[1:0], memWrite, storeSrc, memToReg}
  // (fpuOp/fpuSrcA/storeSrc so sao conferidos onde importam; ver mascara)
  reg [10:0] esp  [0:22];
  reg [10:0] mask [0:22];

  task linha;
    input integer k;
    input [8*24-1:0] n;
    input [10:0] e, m;
    begin nome[k] = n; esp[k] = e; mask[k] = m; end
  endtask

  localparam M_INT = 11'b11_000_0_11_1_0_1;   // inteiras: ignora fpuOp/fpuSrcA/storeSrc
  localparam M_FP  = 11'b11_111_1_11_1_0_1;   // OP-FP: ignora storeSrc
  localparam M_ST  = 11'b11_000_0_11_1_1_1;   // stores: storeSrc importa

  initial
  begin
    $readmemh("prog/prog_ativ1.hex", prog, 0, 21);
    prog[22] = 32'h00000013;
    errors = 0;
    //                                 xf  fop  A  rs  m s r
    for (i = 0; i < 4; i = i + 1)
      linha(i, "lw", 11'b10_000_0_00_0_0_1, M_INT);
    for (i = 4; i < 8; i = i + 1)
      linha(i, "fcvt.s.w", 11'b01_010_0_01_0_0_0, M_FP);
    linha(8,  "lui",      11'b10_000_0_00_0_0_0, M_INT);
    linha(9,  "addi",     11'b10_000_0_00_0_0_0, M_INT);
    linha(10, "fmv.w.x",  11'b01_100_0_01_0_0_0, M_FP);
    for (i = 11; i < 15; i = i + 1)
      linha(i, "fmul.s",  11'b01_001_1_01_0_0_0, M_FP);
    for (i = 15; i < 18; i = i + 1)
      linha(i, "fadd.s",  11'b01_000_1_01_0_0_0, M_FP);
    linha(18, "fsw",      11'b00_000_0_00_1_1_0, M_ST);
    linha(19, "fcvt.w.s", 11'b10_011_1_01_0_0_0, M_FP);
    linha(20, "sw",       11'b00_000_0_00_1_0_0, M_ST);
    linha(21, "beq",      11'b00_000_0_00_0_0_0, M_INT);
    linha(22, "nop",      11'b10_000_0_00_0_0_0, M_INT);

    $display("instrucao   hex       xWE fWE fpuOp   fpuSrcA resultSel memWrite storeSrc memToReg | aluOp aluSrcA aluSrc rm  mode br inv");
    for (i = 0; i <= 22; i = i + 1)
      begin
        instr = prog[i]; #1;
        $display("%-10s  %h   %b   %b  %-7s %s       %-4s      %b        %s        %b        |  %h     %0d       %b    %b %b  %b  %b%s",
                 nome[i], instr, xWE, fWE,
                 (instr[6:0] == 7'b1010011) ? fop(fpuOp) : "-",
                 (instr[6:0] == 7'b1010011) ? (fpuSrcA ? "F" : "X") : "-",
                 rsel(resultSel), memWrite,
                 memWrite ? (storeSrc ? "F" : "X") : "-",
                 memToReg, aluOp, aluSrcA, aluSrc, fpuRm, memMode, branch, brInv,
                 ((({xWE, fWE, fpuOp, fpuSrcA, resultSel, memWrite, storeSrc, memToReg} ^ esp[i]) & mask[i]) != 0)
                   ? "   <-- FALHA" : "");
        if ((({xWE, fWE, fpuOp, fpuSrcA, resultSel, memWrite, storeSrc, memToReg} ^ esp[i]) & mask[i]) != 0)
          errors = errors + 1;
      end

    $display("");
    if (errors == 0) $display(">>> CONTROL OK (23 instrucoes)");
    else             $display(">>> CONTROL: %0d falha(s)", errors);
    $finish;
  end
endmodule
