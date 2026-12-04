`timescale 1ns / 1ps
// =============================================================================
// adder - Somador de 32 bits
// Codigo conforme o slide 34 do material SD212_A510.
// =============================================================================
module adder (a, b, o);
  input  [31:0] a, b;
  output [31:0] o;

  assign o = a + b;

endmodule
