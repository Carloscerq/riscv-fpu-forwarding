`timescale 1ns / 1ps
// =============================================================================
// dmem - Memoria de Dados (RAM)
// Mesma interface e modos do projeto base (slides 13-15). Duas mudancas para
// esta atividade:
//   - o conteudo inicial vem de um arquivo .hex de PALAVRAS (INIT_FILE,
//     data.hex do guia), gravado em little-endian na memoria de bytes;
//   - o reset NAO zera mais a memoria, senao apagaria val1..val4.
// Leitura combinacional, escrita sincrona na borda de subida.
//
//   mode 3'b000 : 4 bytes (LW/SW/FLW/FSW)   3'b001 : unsigned 2 bytes (LHU/SH)
//        3'b010 : signed 2 bytes (LH)       3'b011 : unsigned 1 byte (LBU/SB)
//        3'b100 : signed 1 byte (LB)
// =============================================================================
module dmem (clk, reset, a, rd, wd, we, mode);
  parameter ADDR_WIDTH = 32;
  parameter DATA_WIDTH = 32;
  parameter DEPTH      = 1024;   // bytes
  parameter INIT_FILE  = "prog/data.hex";

  input                   clk, reset, we;
  input             [2:0] mode;
  input  [DATA_WIDTH-1:0] wd;
  output reg [DATA_WIDTH-1:0] rd;
  input  [ADDR_WIDTH-1:0] a;

  localparam MODE_W   = 3'b000;
  localparam MODE_HU  = 3'b001;
  localparam MODE_H   = 3'b010;
  localparam MODE_BU  = 3'b011;
  localparam MODE_B   = 3'b100;

  reg [7:0] mem [0:DEPTH-1];
  wire [9:0] addr = a[9:0];

  // ------------------------------------------------------- conteudo inicial
  reg [31:0] words [0:DEPTH/4-1];
  integer i;
  initial
    begin
      for (i = 0; i < DEPTH/4; i = i + 1)
        words[i] = 32'd0;
      $readmemh(INIT_FILE, words);
      for (i = 0; i < DEPTH/4; i = i + 1)
        begin
          mem[4*i    ] = words[i][7:0];
          mem[4*i + 1] = words[i][15:8];
          mem[4*i + 2] = words[i][23:16];
          mem[4*i + 3] = words[i][31:24];
        end
    end

  // ---------------------------------------------------------------- escrita
  always @ (posedge clk)
  begin
    if (we && !reset)
      begin
        case (mode)
          MODE_B, MODE_BU:
            mem[addr] <= wd[7:0];
          MODE_H, MODE_HU:
            begin
              mem[addr    ] <= wd[7:0];
              mem[addr + 1] <= wd[15:8];
            end
          default:
            begin
              mem[addr    ] <= wd[7:0];
              mem[addr + 1] <= wd[15:8];
              mem[addr + 2] <= wd[23:16];
              mem[addr + 3] <= wd[31:24];
            end
        endcase
      end
  end

  // ---------------------------------------------------------------- leitura
  always @ (*)
  begin
    case (mode)
      MODE_BU: rd = {24'd0, mem[addr]};
      MODE_B : rd = {{24{mem[addr][7]}}, mem[addr]};
      MODE_HU: rd = {16'd0, mem[addr + 1], mem[addr]};
      MODE_H : rd = {{16{mem[addr + 1][7]}}, mem[addr + 1], mem[addr]};
      default: rd = {mem[addr + 3], mem[addr + 2], mem[addr + 1], mem[addr]};
    endcase
  end

endmodule
