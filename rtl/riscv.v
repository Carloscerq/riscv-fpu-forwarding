`timescale 1ns / 1ps
// =============================================================================
// riscv - RV32I Single Cycle CPU
// Integracao dos modulos conforme o diagrama de microarquitetura dos
// slides 10 e 37 do material SD212_A510.
//
// Entradas: clk e rst. Nao ha saidas; a analise e feita pelos sinais
// internos, como indica o slide 38.
//
// Lembrete sobre o mux2 do material: o = (s) ? a : b, portanto a porta 'a'
// corresponde a entrada rotulada "1" e a porta 'b' a entrada rotulada "0".
// =============================================================================
module riscv (clk, rst);
  input clk, rst;

  // ------------------------------------------------------- sinais do datapath
  wire [31:0] pc_out;         // saida do registrador PC
  wire [31:0] pc_next;        // proximo valor do PC (saida do mux PCSel)
  wire [31:0] pc_plus4;       // PC + 4
  wire [31:0] pc_plus_imm;    // PC + ExtImm (alvo de JAL e dos desvios)
  wire [31:0] instr;          // instrucao buscada na ROM
  wire [31:0] rdout1, rdout2; // saidas do banco de registradores
  wire [31:0] ext_imm;        // imediato estendido
  wire [31:0] alu_a, alu_b;   // operandos da ALU
  wire [31:0] alu_result;     // resultado da ALU
  wire [31:0] mem_rdata;      // dado lido da RAM
  wire [31:0] wr_data;        // dado escrito no banco de registradores

  // ------------------------------------------------- sinais da unidade de controle
  wire [1:0] PCSel, RegSel;
  wire [3:0] AluOp;
  wire       regWE, memWE, rs1Sel, rs2Sel;
  wire [2:0] memMode;
  wire       jump;

  // O bit 0 do resultado da ALU realimenta o decodificador e resolve os
  // desvios condicionais.
  assign jump = alu_result[0];

  // ===========================================================================
  // Busca da instrucao
  // ===========================================================================
  pc u_pc (
    .clk (clk),
    .rst (rst),
    .a   (pc_next),
    .o   (pc_out)
  );

  adder u_add_pc4 (
    .a (pc_out),
    .b (32'd4),
    .o (pc_plus4)
  );

  adder u_add_pc_imm (
    .a (pc_out),
    .b (ext_imm),
    .o (pc_plus_imm)
  );

  imem u_imem (
    .addr (pc_out),
    .inst (instr)
  );

  // Mux do PC:  0 -> PC+4   1 -> ALU   2 -> PC+ExtImm
  mux4 u_mux_pc (
    .s (PCSel),
    .a (pc_plus4),
    .b (alu_result),
    .c (pc_plus_imm),
    .d (pc_plus4),      // 2'b11 nao e usado
    .o (pc_next)
  );

  // ===========================================================================
  // Decodificacao
  // ===========================================================================
  control u_control (
    .instr   (instr),
    .jump    (jump),
    .PCSel   (PCSel),
    .RegSel  (RegSel),
    .AluOp   (AluOp),
    .regWE   (regWE),
    .memWE   (memWE),
    .rs1Sel  (rs1Sel),
    .rs2Sel  (rs2Sel),
    .memMode (memMode)
  );

  extendImm u_extend (
    .Instr  (instr),
    .ExtImm (ext_imm)
  );

  regfile u_regfile (
    .clk   (clk),
    .rst   (rst),
    .we    (regWE),
    .rs1   (instr[19:15]),
    .rs2   (instr[24:20]),
    .rd    (instr[11:7]),
    .wr_rd (wr_data),
    .rs1_o (rdout1),
    .rs2_o (rdout2)
  );

  // ===========================================================================
  // Execucao
  // ===========================================================================
  // rs1Sel:  0 -> rdout1 (porta b)   1 -> PC (porta a)
  mux2 u_mux_rs1 (
    .s (rs1Sel),
    .a (pc_out),
    .b (rdout1),
    .o (alu_a)
  );

  // rs2Sel:  0 -> rdout2 (porta b)   1 -> ExtImm (porta a)
  mux2 u_mux_rs2 (
    .s (rs2Sel),
    .a (ext_imm),
    .b (rdout2),
    .o (alu_b)
  );

  ALU u_alu (
    .a          (alu_a),
    .b          (alu_b),
    .ALUControl (AluOp),
    .result     (alu_result)
  );

  // ===========================================================================
  // Acesso a memoria e escrita no banco de registradores
  // ===========================================================================
  dmem u_dmem (
    .clk   (clk),
    .reset (rst),
    .a     (alu_result),
    .rd    (mem_rdata),
    .wd    (rdout2),
    .we    (memWE),
    .mode  (memMode)
  );

  // Mux de escrita:  0 -> RAM   1 -> ALU   2 -> ExtImm   3 -> PC+4
  mux4 u_mux_wb (
    .s (RegSel),
    .a (mem_rdata),
    .b (alu_result),
    .c (ext_imm),
    .d (pc_plus4),
    .o (wr_data)
  );

endmodule
