`timescale 1ns / 1ps
// =============================================================================
// extendImm - Unidade de Extensao de Sinal
// Cabecalho e o primeiro ramo do case conforme o slide 26 do material
// SD212_A510; os demais ramos seguem a tabela de formatos do slide 24.
//
//   31      25 24   20 19   15 14   12 11       7 6      0
//  | funct7   |  rs2  |  rs1  | funct3|    rd    | opcode |  R-type
//  |     imm[11:0]    |  rs1  | funct3|    rd    | opcode |  I-type
//  | imm[11:5]|  rs2  |  rs1  | funct3| imm[4:0] | opcode |  S-type
//  |imm[12|10:5]| rs2 |  rs1  | funct3|imm[4:1|11]|opcode |  B-type
//  |            imm[31:12]            |    rd    | opcode |  U-type
//  |      imm[20|10:1|11|19:12]       |    rd    | opcode |  J-type
// =============================================================================
module extendImm (Instr, ExtImm);
  input      [31:0] Instr;
  output reg [31:0] ExtImm;

  wire [6:0] opcode;
  assign opcode = Instr[6:0];

  always @ (*)
  begin
    case (opcode)
      // ------------------------------------------------------------- I-type
      // 000_0011 = LOAD   001_0011 = OP-IMM   110_0111 = JALR   000_0111 = FLW
      7'b000_0011, 7'b001_0011, 7'b110_0111, 7'b000_0111 :
        ExtImm = {{20{Instr[31]}}, {Instr[31:20]}};

      // ------------------------------------------------------------- S-type
      // 010_0011 = STORE  010_0111 = FSW
      7'b010_0011, 7'b010_0111 :
        ExtImm = {{20{Instr[31]}}, {Instr[31:25]}, {Instr[11:7]}};

      // ------------------------------------------------------------- B-type
      // 110_0011 = BRANCH  (imediato em multiplos de 2 bytes)
      7'b110_0011 :
        ExtImm = {{20{Instr[31]}}, Instr[7], Instr[30:25], Instr[11:8], 1'b0};

      // ------------------------------------------------------------- U-type
      // 011_0111 = LUI     001_0111 = AUIPC
      7'b011_0111, 7'b001_0111 :
        ExtImm = {Instr[31:12], 12'b0};

      // ------------------------------------------------------------- J-type
      // 110_1111 = JAL     (imediato em multiplos de 2 bytes)
      7'b110_1111 :
        ExtImm = {{12{Instr[31]}}, Instr[19:12], Instr[20], Instr[30:21], 1'b0};

      // ------------------------- R-type e opcodes nao suportados: sem imediato
      default :
        ExtImm = 32'd0;
    endcase
  end

endmodule
