`timescale 1ns / 1ps
// =============================================================================
// regfileF - Register File F (32 x 32 bits, registradores de ponto flutuante)
// Mesma interface do regfile (banco X), com uma diferenca: f0 e um
// registrador comum, entao nao ha o tratamento especial do x0.
//   - leituras de rs1/rs2 combinacionais (estagio ID);
//   - escrita sincrona na borda de subida, com we == 1 (fWE vindo de WB).
//   - BYPASS = 1 (Opcao A da Etapa 6): leitura do registrador que esta sendo
//     escrito devolve o dado novo. Como f0 e comum, o bypass vale para f0.
// =============================================================================
module regfileF (clk, rst, we, rs1, rs2, rd, wr_rd, rs1_o, rs2_o);
  parameter BYPASS = 1;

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
    else if (we)
      mem[rd] <= wr_rd;
  end

  assign rs1_o = (BYPASS && we && (rd == rs1)) ? wr_rd : mem[rs1];
  assign rs2_o = (BYPASS && we && (rd == rs2)) ? wr_rd : mem[rs2];

endmodule
