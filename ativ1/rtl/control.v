`timescale 1ns / 1ps
// =============================================================================
// control - Unidade de Controle do pipeline RV32I + subconjunto RV32F
//
// Decodifica a instrucao no estagio ID. Todos os sinais seguem pelos
// registradores de pipeline ate o estagio que os usa (ver riscv.v).
// Nomes conforme a Etapa 2 do guia:
//
//   xWE / fWE   habilita escrita no banco X / no banco F          (WB)
//   aluOp       operacao da ALU (codigos do alu.v)                (EX)
//   aluSrcA     operando A da ALU: 00 rs1(X)  01 PC  10 zero      (EX)
//   aluSrc      operando B da ALU: 0 rs2(X)   1 imediato          (EX)
//   fpuOp       000 add  001 mul  010 cvt_s_w  011 cvt_w_s  100 mv_w_x
//   fpuSrcA     operando A da FPU: 0 rs1 do banco X  1 rs1 do banco F
//   fpuRm       modo de arredondamento (funct3 da instrucao)
//   resultSel   valor que segue para EX/MEM: 00 ALU  01 FPU  10 PC+4
//   storeSrc    dado gravado na memoria: 0 rs2 do banco X  1 rs2 do banco F
//   memWrite    escrita na memoria de dados                       (MEM)
//   memToReg    valor escrito no banco: 0 resultado de EX  1 dado lido (WB)
//   memMode     largura do acesso (modos do dmem.v)               (MEM)
//   branch      instrucao B-type; brInv = 1 inverte a condicao (BNE)  (EX)
//   jal         jmpFlag: salto resolvido em ID (PC = PC_ID + imm)
//   jalr        salto resolvido em EX (PC = rs1 + imm)
// =============================================================================
module control (instr, xWE, fWE, aluOp, aluSrcA, aluSrc, fpuOp, fpuSrcA, fpuRm,
                resultSel, storeSrc, memWrite, memToReg, memMode,
                branch, brInv, jal, jalr);
  input      [31:0] instr;
  output reg        xWE, fWE;
  output reg  [3:0] aluOp;
  output reg  [1:0] aluSrcA;
  output reg        aluSrc;
  output reg  [2:0] fpuOp;
  output reg        fpuSrcA;
  output      [2:0] fpuRm;
  output reg  [1:0] resultSel;
  output reg        storeSrc, memWrite, memToReg;
  output reg  [2:0] memMode;
  output reg        branch, brInv, jal, jalr;

  wire [6:0] opcode = instr[6:0];
  wire [2:0] funct3 = instr[14:12];
  wire [6:0] funct7 = instr[31:25];

  assign fpuRm = funct3;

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

  // ------------------------------------------------- operacoes da FPU (fpu.v)
  localparam FPU_ADD  = 3'b000;
  localparam FPU_MUL  = 3'b001;
  localparam FPU_CVSW = 3'b010;
  localparam FPU_CVWS = 3'b011;
  localparam FPU_MVWX = 3'b100;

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
  localparam OP_FLW    = 7'b000_0111;
  localparam OP_FSW    = 7'b010_0111;
  localparam OP_FP     = 7'b101_0011;

  // ----------------------------------------------- funct7 das instrucoes OP-FP
  localparam F7_FADD   = 7'b000_0000;
  localparam F7_FMUL   = 7'b000_1000;
  localparam F7_FCVTSW = 7'b110_1000;
  localparam F7_FCVTWS = 7'b110_0000;
  localparam F7_FMVWX  = 7'b111_1000;

  // ------------------------------------------------- modos da RAM (dmem.v)
  localparam MEM_W  = 3'b000;
  localparam MEM_HU = 3'b001;
  localparam MEM_H  = 3'b010;
  localparam MEM_BU = 3'b011;
  localparam MEM_B  = 3'b100;

  localparam RES_ALU = 2'b00, RES_FPU = 2'b01, RES_PC4 = 2'b10;

  always @ (*)
  begin
    // ------------------------------------------- valores default (bolha)
    xWE       = 1'b0;
    fWE       = 1'b0;
    aluOp     = ALU_ADD;
    aluSrcA   = 2'b00;
    aluSrc    = 1'b0;
    fpuOp     = FPU_ADD;
    fpuSrcA   = 1'b1;
    resultSel = RES_ALU;
    storeSrc  = 1'b0;
    memWrite  = 1'b0;
    memToReg  = 1'b0;
    memMode   = MEM_W;
    branch    = 1'b0;
    brInv     = 1'b0;
    jal       = 1'b0;
    jalr      = 1'b0;

    case (opcode)

      // ------------------------------------------- LUI: rd = 0 + imm
      // O campo rs1 da LUI faz parte do imediato, por isso o operando A
      // da ALU e forcado a zero em vez de ler o banco.
      OP_LUI:
        begin
          aluSrcA = 2'b10;
          aluSrc  = 1'b1;
          xWE     = 1'b1;
        end

      // ------------------------------------------- AUIPC: rd = PC + imm
      OP_AUIPC:
        begin
          aluSrcA = 2'b01;
          aluSrc  = 1'b1;
          xWE     = 1'b1;
        end

      // -------------------------------- JAL: rd = PC + 4 ; PC = PC + imm (ID)
      OP_JAL:
        begin
          jal       = 1'b1;
          resultSel = RES_PC4;
          xWE       = 1'b1;
        end

      // ------------------------------ JALR: rd = PC + 4 ; PC = rs1 + imm (EX)
      OP_JALR:
        begin
          jalr      = 1'b1;
          aluSrc    = 1'b1;
          resultSel = RES_PC4;
          xWE       = 1'b1;
        end

      // --------------------------------------------- desvios (B-type, EX)
      OP_BRANCH:
        begin
          branch = 1'b1;
          case (funct3)
            3'b000 : aluOp = ALU_EQ;                   // BEQ
            3'b001 : begin aluOp = ALU_EQ; brInv = 1'b1; end  // BNE
            3'b100 : aluOp = ALU_SLT;                  // BLT
            3'b101 : aluOp = ALU_SGTE;                 // BGE
            3'b110 : aluOp = ALU_ULT;                  // BLTU
            3'b111 : aluOp = ALU_UGTE;                 // BGEU
            default: aluOp = ALU_EQ;
          endcase
        end

      // ------------------------------------- loads: rd = mem[rs1 + imm]
      OP_LOAD:
        begin
          aluSrc   = 1'b1;
          memToReg = 1'b1;
          xWE      = 1'b1;
          case (funct3)
            3'b000 : memMode = MEM_B;   // LB
            3'b001 : memMode = MEM_H;   // LH
            3'b100 : memMode = MEM_BU;  // LBU
            3'b101 : memMode = MEM_HU;  // LHU
            default: memMode = MEM_W;   // LW
          endcase
        end

      // ------------------------------------- FLW: fd = mem[rs1 + imm]
      OP_FLW:
        begin
          aluSrc   = 1'b1;
          memToReg = 1'b1;
          fWE      = 1'b1;
        end

      // ------------------------------------ stores: mem[rs1 + imm] = rs2
      OP_STORE:
        begin
          aluSrc   = 1'b1;
          memWrite = 1'b1;
          storeSrc = 1'b0;              // dado do banco X
          case (funct3)
            3'b000 : memMode = MEM_BU;  // SB
            3'b001 : memMode = MEM_HU;  // SH
            default: memMode = MEM_W;   // SW
          endcase
        end

      // ------------------------------------ FSW: mem[rs1 + imm] = fs2
      OP_FSW:
        begin
          aluSrc   = 1'b1;              // endereco: base do banco X + imm
          memWrite = 1'b1;
          storeSrc = 1'b1;              // dado do banco F
        end

      // ------------------------------------ operacoes com imediato (I-type)
      OP_IMM:
        begin
          aluSrc = 1'b1;
          xWE    = 1'b1;
          case (funct3)
            3'b000 : aluOp = ALU_ADD;                          // ADDI
            3'b010 : aluOp = ALU_SLT;                          // SLTI
            3'b011 : aluOp = ALU_ULT;                          // SLTIU
            3'b100 : aluOp = ALU_XOR;                          // XORI
            3'b110 : aluOp = ALU_OR;                           // ORI
            3'b111 : aluOp = ALU_AND;                          // ANDI
            3'b001 : aluOp = ALU_SLL;                          // SLLI
            3'b101 : aluOp = funct7[5] ? ALU_SRA : ALU_SRL;    // SRAI / SRLI
          endcase
        end

      // ------------------------------------ operacoes registrador-registrador
      OP_REG:
        begin
          xWE = 1'b1;
          case (funct3)
            3'b000 : aluOp = funct7[5] ? ALU_SUB : ALU_ADD;    // SUB / ADD
            3'b001 : aluOp = ALU_SLL;
            3'b010 : aluOp = ALU_SLT;
            3'b011 : aluOp = ALU_ULT;
            3'b100 : aluOp = ALU_XOR;
            3'b101 : aluOp = funct7[5] ? ALU_SRA : ALU_SRL;
            3'b110 : aluOp = ALU_OR;
            3'b111 : aluOp = ALU_AND;
          endcase
        end

      // ------------------------------------ ponto flutuante (OP-FP)
      OP_FP:
        begin
          resultSel = RES_FPU;
          case (funct7)
            F7_FADD:   begin fpuOp = FPU_ADD;  fpuSrcA = 1'b1; fWE = 1'b1; end
            F7_FMUL:   begin fpuOp = FPU_MUL;  fpuSrcA = 1'b1; fWE = 1'b1; end
            F7_FCVTSW: begin fpuOp = FPU_CVSW; fpuSrcA = 1'b0; fWE = 1'b1; end  // X -> F
            F7_FCVTWS: begin fpuOp = FPU_CVWS; fpuSrcA = 1'b1; xWE = 1'b1; end  // F -> X
            F7_FMVWX:  begin fpuOp = FPU_MVWX; fpuSrcA = 1'b0; fWE = 1'b1; end  // X -> F
            default:   resultSel = RES_ALU;    // nao suportada: bolha
          endcase
        end

      // --------------------------------------- opcode nao suportado: bolha
      default: ;

    endcase
  end

endmodule
