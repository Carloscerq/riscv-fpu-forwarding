`timescale 1ns / 1ps
// =============================================================================
// ALU - Unidade Logica e Aritmetica
// Cabecalho e codificacao dos localparam conforme o slide 21 do material
// SD212_A510; o corpo (always) foi implementado a partir dessa especificacao.
//
// Os deslocamentos usam apenas b[4:0] (shamt de 5 bits do RV32I).
// As comparacoes devolvem 32'd1 ou 32'd0; o bit 0 do resultado alimenta a
// entrada 'jump' do decodificador para resolver os desvios condicionais.
// =============================================================================
module ALU (a, b, ALUControl, result);
  input  wire [31:0] a, b;
  input  wire  [3:0] ALUControl;
  output reg  [31:0] result;

  localparam ADD  = 4'b0000; // a + b
  localparam SUB  = 4'b0001; // a - b
  localparam AND  = 4'b0010; // a & b
  localparam OR   = 4'b0011; // a | b
  localparam XOR  = 4'b0100; // a ^ b
  localparam SLL  = 4'b0101; // a << b   logic shift left
  localparam SRL  = 4'b0110; // a >> b   logic shift right
  localparam SRA  = 4'b0111; // a >>> b  arithmetic shift right
  localparam EQ   = 4'b1000; // equal
  localparam ULT  = 4'b1001; // unsigned less than
  localparam UGTE = 4'b1010; // unsigned great than or equal
  localparam SLT  = 4'b1011; // signed less than
  localparam SGTE = 4'b1100; // signed great than or equal

  always @ (*)
  begin
    case (ALUControl)
      ADD    : result = a + b;
      SUB    : result = a - b;
      AND    : result = a & b;
      OR     : result = a | b;
      XOR    : result = a ^ b;
      SLL    : result = a << b[4:0];
      SRL    : result = a >> b[4:0];
      SRA    : result = $signed(a) >>> b[4:0];
      EQ     : result = (a == b)                     ? 32'd1 : 32'd0;
      ULT    : result = (a < b)                      ? 32'd1 : 32'd0;
      UGTE   : result = (a >= b)                     ? 32'd1 : 32'd0;
      SLT    : result = ($signed(a) <  $signed(b))   ? 32'd1 : 32'd0;
      SGTE   : result = ($signed(a) >= $signed(b))   ? 32'd1 : 32'd0;
      default: result = 32'd0;
    endcase
  end

endmodule
