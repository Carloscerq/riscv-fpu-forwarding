`timescale 1ns / 1ps
// =============================================================================
// imem - Memoria de Instrucoes (ROM)
// Igual ao slide 12 do material, mas o arquivo carregado virou parametro
// (INIT_FILE), para o mesmo RTL rodar prog_ativ1.hex e prog_ativ1_bolhas.hex.
// Posicoes nao preenchidas pelo arquivo valem nop (addi x0, x0, 0).
// =============================================================================
module imem (addr, inst);
  parameter INIT_FILE = "prog/prog_ativ1_bolhas.hex";

  input  [31:0] addr;
  output [31:0] inst;

  reg [31:0] mem [0:255];

  integer i;
  initial
    begin
      for (i = 0; i < 256; i = i + 1)
        mem[i] = 32'h0000_0013;
      $readmemh(INIT_FILE, mem);
    end

  assign inst = mem[addr[9:2]];

endmodule
