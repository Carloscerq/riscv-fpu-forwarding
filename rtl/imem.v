`timescale 1ns / 1ps
// =============================================================================
// imem - Memoria de Instrucoes (ROM)
// Codigo conforme o slide 12 do material SD212_A510.
//
// Somente leitura. Recebe um endereco de byte (addr) e devolve a instrucao
// de 32 bits armazenada nesse endereco. Como as instrucoes sao alinhadas em
// palavras, o indice usado e addr[31:2].
// =============================================================================
module imem (addr, inst);
  input  [31:0] addr;
  output [31:0] inst;

  reg [31:0] mem [255:0];

  initial
    $readmemh("./rtl/imem.hex", mem);

  assign inst = mem[addr[31:2]];

endmodule
