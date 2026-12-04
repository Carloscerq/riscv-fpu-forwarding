`timescale 1ns / 1ps
// =============================================================================
// dmem - Memoria de Dados (RAM)
// Cabecalho conforme o slide 15 do material SD212_A510; o corpo foi
// implementado a partir da descricao dos slides 13 e 14.
//
// Memoria enderecavel por byte, little-endian, com 1024 bytes (10 bits de
// endereco efetivos, como indica o slide 13). Leitura combinacional e
// escrita sincrona na borda de subida do clock.
//
// Modos de operacao (entrada mode), conforme o slide 14:
//   3'b000 : 4 bytes            (LW / SW)
//   3'b001 : unsigned 2 bytes   (LHU / SH)
//   3'b010 : signed   2 bytes   (LH)
//   3'b011 : unsigned 1 byte    (LBU / SB)
//   3'b100 : signed   1 byte    (LB)
// =============================================================================
module dmem (clk, reset, a, rd, wd, we, mode);
  parameter ADDR_WIDTH = 32;
  parameter DATA_WIDTH = 32;
  parameter DEPTH      = 1024;   // bytes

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

  // Apenas os bits baixos do endereco sao usados (1024 bytes).
  wire [9:0] addr = a[9:0];

  integer i;

  // ---------------------------------------------------------------- escrita
  always @ (posedge clk or posedge reset)
  begin
    if (reset)
      begin
        for (i = 0; i < DEPTH; i = i + 1)
          mem[i] <= 8'd0;
      end
    else if (we)
      begin
        case (mode)
          MODE_B, MODE_BU:
            begin
              mem[addr] <= wd[7:0];
            end
          MODE_H, MODE_HU:
            begin
              mem[addr    ] <= wd[7:0];
              mem[addr + 1] <= wd[15:8];
            end
          default: // MODE_W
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
