`timescale 1ns / 1ps
// =============================================================================
// mux2 - Multiplexador 2:1
// Codigo conforme o slide 32 do material SD212_A510.
//
// ATENCAO: s == 1 seleciona a entrada 'a' e s == 0 seleciona a entrada 'b'.
// Ou seja, no diagrama de microarquitetura a entrada rotulada "1" e a porta
// 'a' e a entrada rotulada "0" e a porta 'b'.
// =============================================================================
module mux2 (
  input         s,
  input  [31:0] a,
  input  [31:0] b,
  output [31:0] o
);

  assign o = (s) ? a : b;

endmodule
