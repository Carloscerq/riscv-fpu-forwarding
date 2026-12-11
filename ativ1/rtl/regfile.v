`timescale 1ns / 1ps
// =============================================================================
// regfile - Banco de Registradores (32 x 32 bits)
// Cabecalho conforme o slide 18 do material SD212_A510; o corpo foi
// implementado a partir da descricao dos slides 16 e 17.
//
//  - x0 sempre le 0 e escritas nele sao descartadas;
//  - leituras de rs1/rs2 sao combinacionais;
//  - a escrita em rd e sincrona, na borda de subida do clock, com we == 1.
// =============================================================================
module regfile (clk, rst, we, rs1, rs2, rd, wr_rd, rs1_o, rs2_o);
  input         clk, rst, we;
  input   [4:0] rs1, rs2, rd;
  input  [31:0] wr_rd;
  output [31:0] rs1_o, rs2_o;

  reg [31:0] mem [31:0];

  integer i;

  always @ (posedge clk or posedge rst)
  begin
    if (rst)
      begin
        for (i = 0; i < 32; i = i + 1)
          mem[i] <= 32'd0;
      end
    else if (we && (rd != 5'd0))
      mem[rd] <= wr_rd;
  end

  assign rs1_o = (rs1 == 5'd0) ? 32'd0 : mem[rs1];
  assign rs2_o = (rs2 == 5'd0) ? 32'd0 : mem[rs2];

endmodule
