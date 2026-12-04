`timescale 1ns / 1ps
// =============================================================================
// control - Decodificador / Unidade de Controle
// Cabecalho conforme o slide 31 do material SD212_A510; a tabela de decodi-
// ficacao segue o conjunto de instrucoes do slide 29 e o diagrama de
// microarquitetura do slide 10.
//
// Entrada 'jump': bit 0 do resultado da ALU. Para as instrucoes B-type a ALU
// e configurada com a comparacao correspondente, e este bit indica se o
// desvio deve ser tomado.
//
// Significado dos seletores (ver o diagrama do slide 10):
//
//   PCSel  0 -> PC + 4          1 -> resultado da ALU (JALR)
//          2 -> PC + ExtImm     (JAL e desvios tomados)
//
//   RegSel 0 -> dado lido da RAM (loads)     1 -> resultado da ALU
//          2 -> ExtImm (LUI)                 3 -> PC + 4 (JAL / JALR)
//
//   rs1Sel 0 -> rdout1          1 -> PC        (operando 'a' da ALU)
//   rs2Sel 0 -> rdout2          1 -> ExtImm    (operando 'b' da ALU)
// =============================================================================
module control (instr, jump, PCSel, RegSel, AluOp, regWE, memWE, rs1Sel, rs2Sel, memMode);
  input      [31:0] instr;
  input             jump;
  output reg  [1:0] PCSel, RegSel;
  output reg  [3:0] AluOp;
  output reg        regWE, memWE, rs1Sel, rs2Sel;
  output reg  [2:0] memMode;

  wire [6:0] opcode;
  wire [2:0] funct3;
  wire [6:0] funct7;

  assign opcode = instr[6:0];
  assign funct3 = instr[14:12];
  assign funct7 = instr[31:25];

  // ------------------------------------------------- operacoes da ALU (alu.v)
  localparam ALU_ADD  = 4'b0000;
  localparam ALU_SUB  = 4'b0001;
  localparam ALU_AND  = 4'b0010;
  localparam ALU_OR   = 4'b0011;
  localparam ALU_XOR  = 4'b0100;
  localparam ALU_SLL  = 4'b0101;
  localparam ALU_SRL  = 4'b0110;
  localparam ALU_SRA  = 4'b0111;
  localparam ALU_EQ   = 4'b1000;
  localparam ALU_ULT  = 4'b1001;
  localparam ALU_UGTE = 4'b1010;
  localparam ALU_SLT  = 4'b1011;
  localparam ALU_SGTE = 4'b1100;

  // --------------------------------------------------------------- opcodes
  localparam OP_LUI    = 7'b011_0111;
  localparam OP_AUIPC  = 7'b001_0111;
  localparam OP_JAL    = 7'b110_1111;
  localparam OP_JALR   = 7'b110_0111;
  localparam OP_BRANCH = 7'b110_0011;
  localparam OP_LOAD   = 7'b000_0011;
  localparam OP_STORE  = 7'b010_0011;
  localparam OP_IMM    = 7'b001_0011;
  localparam OP_REG    = 7'b011_0011;

  // ------------------------------------------------- modos da RAM (dmem.v)
  localparam MEM_W  = 3'b000;
  localparam MEM_HU = 3'b001;
  localparam MEM_H  = 3'b010;
  localparam MEM_BU = 3'b011;
  localparam MEM_B  = 3'b100;

  always @ (*)
  begin
    // ------------------------------------------- valores default (NOP seguro)
    PCSel   = 2'b00;      // PC + 4
    RegSel  = 2'b01;      // resultado da ALU
    AluOp   = ALU_ADD;
    regWE   = 1'b0;
    memWE   = 1'b0;
    rs1Sel  = 1'b0;       // rdout1
    rs2Sel  = 1'b0;       // rdout2
    memMode = MEM_W;

    case (opcode)

      // ------------------------------------------------------ LUI: rd = imm
      OP_LUI:
        begin
          RegSel = 2'b10;           // ExtImm
          regWE  = 1'b1;
        end

      // ------------------------------------------------ AUIPC: rd = PC + imm
      OP_AUIPC:
        begin
          rs1Sel = 1'b1;            // PC
          rs2Sel = 1'b1;            // ExtImm
          AluOp  = ALU_ADD;
          RegSel = 2'b01;           // resultado da ALU
          regWE  = 1'b1;
        end

      // -------------------------------- JAL: rd = PC + 4 ; PC = PC + imm
      OP_JAL:
        begin
          PCSel  = 2'b10;           // PC + ExtImm
          RegSel = 2'b11;           // PC + 4
          regWE  = 1'b1;
        end

      // ------------------------------ JALR: rd = PC + 4 ; PC = rs1 + imm
      OP_JALR:
        begin
          rs1Sel = 1'b0;            // rdout1
          rs2Sel = 1'b1;            // ExtImm
          AluOp  = ALU_ADD;
          PCSel  = 2'b01;           // resultado da ALU
          RegSel = 2'b11;           // PC + 4
          regWE  = 1'b1;
        end

      // ---------------------------------------------------- desvios (B-type)
      // A ALU compara rdout1 com rdout2; 'jump' traz o bit 0 do resultado.
      OP_BRANCH:
        begin
          rs1Sel = 1'b0;
          rs2Sel = 1'b0;
          regWE  = 1'b0;

          case (funct3)
            3'b000 : AluOp = ALU_EQ;    // BEQ
            3'b001 : AluOp = ALU_EQ;    // BNE  (condicao invertida abaixo)
            3'b100 : AluOp = ALU_SLT;   // BLT
            3'b101 : AluOp = ALU_SGTE;  // BGE
            3'b110 : AluOp = ALU_ULT;   // BLTU
            3'b111 : AluOp = ALU_UGTE;  // BGEU
            default: AluOp = ALU_EQ;
          endcase

          if (funct3 == 3'b001)       // BNE: desvia quando NAO sao iguais
            PCSel = (jump) ? 2'b00 : 2'b10;
          else
            PCSel = (jump) ? 2'b10 : 2'b00;
        end

      // ------------------------------------- loads: rd = mem[rs1 + imm]
      OP_LOAD:
        begin
          rs1Sel = 1'b0;            // rdout1
          rs2Sel = 1'b1;            // ExtImm
          AluOp  = ALU_ADD;
          RegSel = 2'b00;           // dado lido da RAM
          regWE  = 1'b1;

          case (funct3)
            3'b000 : memMode = MEM_B;   // LB
            3'b001 : memMode = MEM_H;   // LH
            3'b010 : memMode = MEM_W;   // LW
            3'b100 : memMode = MEM_BU;  // LBU
            3'b101 : memMode = MEM_HU;  // LHU
            default: memMode = MEM_W;
          endcase
        end

      // ------------------------------------ stores: mem[rs1 + imm] = rs2
      OP_STORE:
        begin
          rs1Sel = 1'b0;            // rdout1
          rs2Sel = 1'b1;            // ExtImm (calculo do endereco)
          AluOp  = ALU_ADD;
          regWE  = 1'b0;
          memWE  = 1'b1;

          case (funct3)
            3'b000 : memMode = MEM_BU;  // SB
            3'b001 : memMode = MEM_HU;  // SH
            3'b010 : memMode = MEM_W;   // SW
            default: memMode = MEM_W;
          endcase
        end

      // ------------------------------------ operacoes com imediato (I-type)
      OP_IMM:
        begin
          rs1Sel = 1'b0;            // rdout1
          rs2Sel = 1'b1;            // ExtImm
          RegSel = 2'b01;           // resultado da ALU
          regWE  = 1'b1;

          case (funct3)
            3'b000 : AluOp = ALU_ADD;                            // ADDI
            3'b010 : AluOp = ALU_SLT;                            // SLTI
            3'b011 : AluOp = ALU_ULT;                            // SLTIU
            3'b100 : AluOp = ALU_XOR;                            // XORI
            3'b110 : AluOp = ALU_OR;                             // ORI
            3'b111 : AluOp = ALU_AND;                            // ANDI
            3'b001 : AluOp = ALU_SLL;                            // SLLI
            3'b101 : AluOp = (funct7[5]) ? ALU_SRA : ALU_SRL;    // SRAI / SRLI
            default: AluOp = ALU_ADD;
          endcase
        end

      // ------------------------------------ operacoes registrador-registrador
      OP_REG:
        begin
          rs1Sel = 1'b0;            // rdout1
          rs2Sel = 1'b0;            // rdout2
          RegSel = 2'b01;           // resultado da ALU
          regWE  = 1'b1;

          case (funct3)
            3'b000 : AluOp = (funct7[5]) ? ALU_SUB : ALU_ADD;    // SUB / ADD
            3'b001 : AluOp = ALU_SLL;                            // SLL
            3'b010 : AluOp = ALU_SLT;                            // SLT
            3'b011 : AluOp = ALU_ULT;                            // SLTU
            3'b100 : AluOp = ALU_XOR;                            // XOR
            3'b101 : AluOp = (funct7[5]) ? ALU_SRA : ALU_SRL;    // SRA / SRL
            3'b110 : AluOp = ALU_OR;                             // OR
            3'b111 : AluOp = ALU_AND;                            // AND
            default: AluOp = ALU_ADD;
          endcase
        end

      // --------------------------------------- opcode nao suportado: NOP
      default: ;

    endcase
  end

endmodule
