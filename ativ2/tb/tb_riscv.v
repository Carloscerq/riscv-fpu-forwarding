`timescale 1ns / 1ps
// =============================================================================
// tb_riscv - Testbench do pipeline com FPU e forwarding (Atividade 2)
//
// Macros (passadas pelo Makefile com -D):
//   PROG       arquivo .hex de instrucoes             (padrao: prog_ativ2.hex)
//   VCD        arquivo de formas de onda
//   RF_BYPASS  1 = Opcao A (bypass no register file)  0 = Opcao B
//
// Ciclo 1 = primeiro ciclo depois do reset, com a 1a instrucao em IF.
// Assim a instrucao k (sem desvios) esta em WB no ciclo k + 4.
// =============================================================================
`ifndef PROG
  `define PROG "prog/prog_ativ2.hex"
`endif
`ifndef VCD
  `define VCD "build/ativ2.vcd"
`endif
`ifndef RF_BYPASS
  `define RF_BYPASS 1
`endif

module tb_riscv;

  localparam PERIODO = 10;
  localparam CICLOS  = 60;

  reg clk, rst;
  integer ciclo, errors, ciclo_sw;

  riscv #(.IMEM_FILE(`PROG), .DMEM_FILE("prog/data.hex"), .RF_BYPASS(`RF_BYPASS)) dut (.clk(clk), .rst(rst));

  initial clk = 1'b0;
  always #(PERIODO/2) clk = ~clk;

  // ------------------------------------- registradores visiveis na forma de onda
  // O $dumpvars nao grava arrays; estes fios expoem os registradores e as
  // posicoes de memoria usados pelo programa (usados por tools/wave_pipe.py).
  wire [31:0] x5  = dut.u_rfX.mem[5],  x6 = dut.u_rfX.mem[6];
  wire [31:0] x7  = dut.u_rfX.mem[7],  x8 = dut.u_rfX.mem[8];
  wire [31:0] x9  = dut.u_rfX.mem[9],  x10 = dut.u_rfX.mem[10];
  wire [31:0] f1  = dut.u_rfF.mem[1],  f2 = dut.u_rfF.mem[2];
  wire [31:0] f3  = dut.u_rfF.mem[3],  f4 = dut.u_rfF.mem[4];
  wire [31:0] f5  = dut.u_rfF.mem[5],  f6 = dut.u_rfF.mem[6];
  wire [31:0] f7  = dut.u_rfF.mem[7],  f9 = dut.u_rfF.mem[9];
  wire [31:0] mem16 = {dut.u_dmem.mem[19], dut.u_dmem.mem[18], dut.u_dmem.mem[17], dut.u_dmem.mem[16]};
  wire [31:0] mem20 = {dut.u_dmem.mem[23], dut.u_dmem.mem[22], dut.u_dmem.mem[21], dut.u_dmem.mem[20]};

  // ------------------------------------------------------- contador de ciclos
  always @ (posedge clk)
    if (!rst) ciclo <= ciclo + 1;

  // --------------------------- log de escrita nos bancos (estagio WB)
  // Amostrado na borda de descida: e o valor que sera gravado na proxima
  // borda de subida, que fecha o ciclo.
  always @ (negedge clk)
    if (!rst)
      begin
        if (dut.xWE_WB && dut.rd_WB != 0)
          $display("ciclo %2d  WB  x%-2d <= %h   (%0d)", ciclo, dut.rd_WB,
                   dut.wbData, $signed(dut.wbData));
        if (dut.fWE_WB)
          $display("ciclo %2d  WB  f%-2d <= %h", ciclo, dut.rd_WB, dut.wbData);
        if (dut.memWrite_EXMEM)
          $display("ciclo %2d  MEM Mem[%0d] <= %h", ciclo, dut.result_EXMEM,
                   dut.storeData_EXMEM);
        if (dut.instr_MEMWB == 32'h00902A23 && ciclo_sw == 0)
          ciclo_sw = ciclo;
      end

  // --------------------------- log do forwarding (estagio EX)
  // 10 = EX/MEM   01 = MEM/WB. So imprime quando algum operando foi encaminhado
  // E e de fato usado pela instrucao em EX.
  wire usaA  = (dut.aluSrcA_IDEX == 2'b00) && (dut.resultSel_IDEX != 2'b01);
  wire usaB  = (!dut.aluSrc_IDEX && dut.resultSel_IDEX != 2'b01) ||
               (dut.memWrite_IDEX && !dut.storeSrc_IDEX);
  wire usaFA = (dut.resultSel_IDEX == 2'b01);
  wire usaFB = (dut.resultSel_IDEX == 2'b01 && dut.fpuOp_IDEX <= 3'b001) ||
               (dut.memWrite_IDEX && dut.storeSrc_IDEX);
  always @ (negedge clk)
    if (!rst && ((usaA && dut.fwdA != 0) || (usaB && dut.fwdB != 0) ||
                 (usaFA && dut.fwdFA != 0) || (usaFB && dut.fwdFB != 0)))
      $display("ciclo %2d  EX  %h  fwdA=%b fwdB=%b fwdFA=%b fwdFB=%b", ciclo,
               dut.instr_IDEX, usaA ? dut.fwdA : 2'b00, usaB ? dut.fwdB : 2'b00,
               usaFA ? dut.fwdFA : 2'b00, usaFB ? dut.fwdFB : 2'b00);

  // ------------------------------------------------------------- checagens
  function [31:0] word;
    input integer addr;
    word = {dut.u_dmem.mem[addr+3], dut.u_dmem.mem[addr+2],
            dut.u_dmem.mem[addr+1], dut.u_dmem.mem[addr]};
  endfunction

  task check;
    input [8*12-1:0] nome;
    input [31:0]     got, expected;
    begin
      if (got !== expected)
        begin
          errors = errors + 1;
          $display("  [FALHA] %0s = %h, esperado %h", nome, got, expected);
        end
      else
        $display("  [ok]    %0s = %h", nome, got);
    end
  endtask

  // ----------------------------------------- Etapa 3: f1..f4 apos fcvt.s.w
  // Captura o primeiro valor escrito em cada f1..f4.
  reg [31:0] f_first [1:4];
  reg        f_seen  [1:4];
  integer k;
  always @ (negedge clk)
    if (!rst && dut.fWE_WB && dut.rd_WB >= 1 && dut.rd_WB <= 4 && !f_seen[dut.rd_WB])
      begin
        f_first[dut.rd_WB] = dut.wbData;
        f_seen[dut.rd_WB]  = 1'b1;
      end

  initial
  begin
    $dumpfile(`VCD);
    $dumpvars(0, tb_riscv);

    errors = 0; ciclo = 1; ciclo_sw = 0;
    for (k = 1; k <= 4; k = k + 1) f_seen[k] = 1'b0;

    $display("programa: %0s   RF_BYPASS = %0d", `PROG, `RF_BYPASS);
    // reset solto numa borda de DESCIDA (20 ns), longe da borda de subida,
    // para nao depender da ordem de eventos do simulador
    rst = 1'b1;
    #(2*PERIODO);
    rst = 1'b0;

    #(CICLOS*PERIODO);

    $display("");
    $display("---------------------------------------------- f1..f4 apos fcvt.s.w");
    check("f1 (cvt)", f_first[1], 32'h478CCD00);
    check("f2 (cvt)", f_first[2], 32'h48200000);
    check("f3 (cvt)", f_first[3], 32'hC8700000);
    check("f4 (cvt)", f_first[4], 32'h48840000);

    $display("---------------------------------------------- valores finais (6.1)");
    check("x5",  dut.u_rfX.mem[5],  32'h0001199A);
    check("x6",  dut.u_rfX.mem[6],  32'h00028000);
    check("x7",  dut.u_rfX.mem[7],  32'hFFFC4000);
    check("x8",  dut.u_rfX.mem[8],  32'h00042000);
    check("x10", dut.u_rfX.mem[10], 32'h37800074);
    check("f9",  dut.u_rfF.mem[9],  32'h37800074);
    check("f1",  dut.u_rfF.mem[1],  32'h3F8CCD80);
    check("f2",  dut.u_rfF.mem[2],  32'h40200091);
    check("f3",  dut.u_rfF.mem[3],  32'hC07000DA);
    check("f4",  dut.u_rfF.mem[4],  32'h40840078);
    check("f5",  dut.u_rfF.mem[5],  32'h40666751);
    check("f6",  dut.u_rfF.mem[6],  32'hBE199890);
    check("f7",  dut.u_rfF.mem[7],  32'h407E6767);
    check("x9",  dut.u_rfX.mem[9],  32'h00000003);
    check("Mem[16]", word(16), 32'h407E6767);
    check("Mem[20]", word(20), 32'h00000003);
    check("x0",  dut.u_rfX.mem[0],  32'h00000000);

    $display("");
    $display("f7 = %h  x9 = %0d", dut.u_rfF.mem[7], $signed(dut.u_rfX.mem[9]));
    $display("Mem[16] = %h  Mem[20] = %0d", word(16), $signed(word(20)));
    $display("sw x9, 20(x0) terminou (WB) no ciclo %0d", ciclo_sw);

    $display("");
    if (errors == 0) $display(">>> TODOS OS TESTES PASSARAM");
    else             $display(">>> %0d FALHA(S)", errors);
    $finish;
  end

endmodule
