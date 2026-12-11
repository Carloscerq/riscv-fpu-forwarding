`timescale 1ns / 1ps
// =============================================================================
// pc - Registrador do Contador de Programa
// Codigo conforme o slide 35 do material SD212_A510.
//
// Reset assincrono em nivel alto: zera o PC.
// =============================================================================
module pc (clk, rst, a, o);
  input         clk, rst;
  input  [31:0] a;
  output reg [31:0] o;

  always @ (posedge clk or posedge rst)
    begin
      if (rst)
        o <= 32'd0;
      else
        o <= a;
    end

endmodule
