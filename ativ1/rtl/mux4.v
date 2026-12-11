`timescale 1ns / 1ps
// =============================================================================
// mux4 - Multiplexador 4:1
// Codigo conforme o slide 33 do material SD212_A510.
//
// s == 2'b00 -> a   (entrada "0" do diagrama)
// s == 2'b01 -> b   (entrada "1" do diagrama)
// s == 2'b10 -> c   (entrada "2" do diagrama)
// s == 2'b11 -> d   (entrada "3" do diagrama)
// =============================================================================
module mux4 (
  input      [1:0] s,
  input     [31:0] a,
  input     [31:0] b,
  input     [31:0] c,
  input     [31:0] d,
  output reg [31:0] o
);

  always @ (*)
  begin
    if (s == 2'b00)
      o = a;
    else if (s == 2'b01)
      o = b;
    else if (s == 2'b10)
      o = c;
    else // s == 2'b11
      o = d;
  end

endmodule
