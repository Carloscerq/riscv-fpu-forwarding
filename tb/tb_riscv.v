// =============================================================================
// tb_riscv - Testbench auto-verificavel do RV32I single cycle
//
// Executa o programa de rtl/imem.hex e confere o banco de registradores e a
// memoria de dados pelos sinais internos, como sugere o slide 38 do material.
//
// Execute a simulacao a partir da raiz do projeto, pois o imem.v usa o
// caminho relativo "./rtl/imem.hex".
// =============================================================================
`timescale 1ns / 1ps

module tb_riscv;

  reg clk;
  reg rst;

  integer errors;
  integer i;

  riscv dut (.clk(clk), .rst(rst));

  // ----------------------------------------------------------------- clock
  initial clk = 1'b0;
  always #5 clk = ~clk;

  // -------------------------------------------------------- tarefas de check
  task check_reg;
    input [4:0]  idx;
    input [31:0] expected;
    begin
      if (dut.u_regfile.mem[idx] !== expected)
        begin
          errors = errors + 1;
          $display("  [FALHA] x%0d = 0x%08h, esperado 0x%08h",
                   idx, dut.u_regfile.mem[idx], expected);
        end
      else
        $display("  [ok]    x%0d = 0x%08h", idx, expected);
    end
  endtask

  task check_word;
    input integer addr;
    input [31:0]  expected;
    reg   [31:0]  got;
    begin
      got = {dut.u_dmem.mem[addr+3], dut.u_dmem.mem[addr+2],
             dut.u_dmem.mem[addr+1], dut.u_dmem.mem[addr]};
      if (got !== expected)
        begin
          errors = errors + 1;
          $display("  [FALHA] mem[%0d] = 0x%08h, esperado 0x%08h", addr, got, expected);
        end
      else
        $display("  [ok]    mem[%0d] = 0x%08h", addr, expected);
    end
  endtask

  // ------------------------------------------------------------- estimulos
  initial
    begin
      errors = 0;

      $dumpfile("riscv.vcd");
      $dumpvars(0, tb_riscv);

      rst = 1'b1;
      @(posedge clk);
      @(posedge clk);
      @(negedge clk);
      rst = 1'b0;

      // tempo suficiente para o programa chegar ao laco de halt
      repeat (80) @(posedge clk);

      $display("");
      $display("=========================================================");
      $display(" Banco de registradores");
      $display("=========================================================");
      check_reg( 1, 32'd2);
      check_reg( 2, 32'd4);
      check_reg( 3, 32'd6);              // add
      check_reg( 4, 32'd2);              // sub
      check_reg( 5, 32'd4);              // and
      check_reg( 6, 32'd6);              // or
      check_reg( 7, 32'd4);              // xor
      check_reg( 8, 32'd8);              // sll
      check_reg( 9, 32'd1);              // srl
      check_reg(10, -32'sd8);            // addi negativo
      check_reg(11, -32'sd2);            // sra
      check_reg(12, 32'd1);              // slt
      check_reg(13, 32'd0);              // sltu
      check_reg(14, 32'h12345000);       // lui
      check_reg(15, 32'd56);             // auipc
      check_reg(16, 32'd255);            // ori
      check_reg(17, 32'd248);            // andi
      check_reg(18, 32'd0);              // xori
      check_reg(19, 32'd32);             // slli
      check_reg(20, 32'd2);              // srli
      check_reg(21, -32'sd4);            // srai
      check_reg(22, 32'd1);              // slti
      check_reg(23, 32'd0);              // sltiu
      check_reg(25, 32'h12345000);       // lw
      check_reg(26, 32'd255);            // lhu
      check_reg(27, -32'sd8);            // lb  (extensao de sinal)
      check_reg(28, 32'd1);              // beq  tomado
      check_reg(29, 32'd1);              // bne  tomado
      check_reg(30, 32'd1);              // blt  tomado
      check_reg(31, 32'd1);              // bgeu nao tomado
      check_reg(24, 32'd184);            // link do jalr

      $display("");
      $display("=========================================================");
      $display(" Memoria de dados");
      $display("=========================================================");
      check_word(64, 32'h12345000);      // sw
      check_word(72, 32'h000000ff);      // sh  (so dois bytes escritos)
      check_word(80, 32'h000000f8);      // sb  (so um byte escrito)
      check_word(24, 32'd168);           // link do jal
      check_word(28, 32'd184);           // link do jalr

      // x0 deve permanecer sempre zero
      if (dut.u_regfile.mem[0] !== 32'd0)
        begin
          errors = errors + 1;
          $display("  [FALHA] x0 = 0x%08h, esperado 0x00000000", dut.u_regfile.mem[0]);
        end

      $display("");
      if (errors == 0)
        $display(">>> TODOS OS TESTES PASSARAM");
      else
        $display(">>> %0d FALHA(S)", errors);
      $display("");

      $finish;
    end

endmodule
