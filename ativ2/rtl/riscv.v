`timescale 1ns / 1ps
// =============================================================================
// riscv - Pipeline RISC-V de 5 estagios com FPU e FORWARDING
//          (Atividade 2, slide 11)
//
//   IF  -> IF/ID -> ID -> ID/EX -> EX -> EX/MEM -> MEM -> MEM/WB -> WB
//
// - Memorias e register files: escrita sincrona, leitura assincrona.
// - Os dois bancos (X e F) sao lidos em ID com os mesmos campos da instrucao
//   (bits [19:15] e [24:20]) e escritos em WB, cada um com seu WE (xWE/fWE).
// - Hazards de dados resolvidos em hardware, sem NOPs:
//     distancia 1 e 2 -> forwarding_control + 4 forwarding_mux em EX
//                        (EX/MEM tem prioridade sobre MEM/WB);
//     distancia 3     -> bypass interno dos register files (RF_BYPASS = 1,
//                        Opcao A da Etapa 6). Com RF_BYPASS = 0 (Opcao B)
//                        o programa precisa de NOPs nesses pontos.
//   NAO ha deteccao de load & use (lw seguido de quem usa o dado): esse caso
//   ainda exige 1 bolha no programa. O programa do guia nao tem esse caso.
// - Controle de fluxo (linhas verdes do slide 8), SEM flush:
//     jal            resolvido em ID  (jmpFlag / jmpAddress)
//     beq/bne/...    resolvido em EX  (branchFlag + zeroFlag + branchOffset)
//     jalr           resolvido em EX
//   Instrucoes buscadas depois de um desvio tomado NAO sao descartadas,
//   por isso o programa precisa de NOPs depois de cada desvio.
// - Enderecamento por BYTE: o PC soma 4 (o diagrama mostra "+1" porque la a
//   memoria e indexada por palavra). Assim os hexadecimais do guia, que usam
//   a codificacao padrao do RISC-V, funcionam sem alteracao.
// =============================================================================
module riscv (clk, rst);
  parameter IMEM_FILE = "prog/prog_ativ1_bolhas.hex";
  parameter DMEM_FILE = "prog/data.hex";
  parameter RF_BYPASS = 1;           // 1: Opcao A   0: Opcao B

  input clk, rst;

  localparam NOP = 32'h0000_0013;   // addi x0, x0, 0

  // ===========================================================================
  // IF - busca
  // ===========================================================================
  wire [31:0] pc_IF, pc_next, pc_plus4_IF, instr_IF;

  // redirecionamentos vindos de ID e de EX (definidos mais abaixo)
  wire        jmpFlag;              // jal em ID
  wire [31:0] jmpAddress;
  wire        exRedirect;           // desvio tomado ou jalr em EX
  wire [31:0] exTarget;

  pc u_pc (.clk(clk), .rst(rst), .a(pc_next), .o(pc_IF));

  assign pc_plus4_IF = pc_IF + 32'd4;

  // EX tem prioridade: e a instrucao mais antiga.
  assign pc_next = exRedirect ? exTarget   :
                   jmpFlag    ? jmpAddress :
                                pc_plus4_IF;

  imem #(.INIT_FILE(IMEM_FILE)) u_imem (.addr(pc_IF), .inst(instr_IF));

  // ---------------------------------------------------------------- IF/ID
  reg [31:0] instr_IFID, pc_IFID;

  always @ (posedge clk or posedge rst)
    if (rst)
      begin
        instr_IFID <= NOP;
        pc_IFID    <= 32'd0;
      end
    else
      begin
        instr_IFID <= instr_IF;
        pc_IFID    <= pc_IF;
      end

  // ===========================================================================
  // ID - decodificacao e leitura dos bancos
  // ===========================================================================
  wire  [4:0] rs1_ID = instr_IFID[19:15];
  wire  [4:0] rs2_ID = instr_IFID[24:20];
  wire  [4:0] rd_ID  = instr_IFID[11:7];

  wire        xWE_ID, fWE_ID, aluSrc_ID, fpuSrcA_ID, storeSrc_ID;
  wire        memWrite_ID, memToReg_ID, branch_ID, brInv_ID, jal_ID, jalr_ID;
  wire  [3:0] aluOp_ID;
  wire  [1:0] aluSrcA_ID, resultSel_ID;
  wire  [2:0] fpuOp_ID, fpuRm_ID, memMode_ID;

  control u_control (
    .instr     (instr_IFID),
    .xWE       (xWE_ID),      .fWE       (fWE_ID),
    .aluOp     (aluOp_ID),    .aluSrcA   (aluSrcA_ID),  .aluSrc (aluSrc_ID),
    .fpuOp     (fpuOp_ID),    .fpuSrcA   (fpuSrcA_ID),  .fpuRm  (fpuRm_ID),
    .resultSel (resultSel_ID),.storeSrc  (storeSrc_ID),
    .memWrite  (memWrite_ID), .memToReg  (memToReg_ID), .memMode(memMode_ID),
    .branch    (branch_ID),   .brInv     (brInv_ID),
    .jal       (jal_ID),      .jalr      (jalr_ID)
  );

  wire [31:0] imm_ID;
  extendImm u_extend (.Instr(instr_IFID), .ExtImm(imm_ID));

  // jal resolvido em ID
  assign jmpFlag    = jal_ID;
  assign jmpAddress = pc_IFID + imm_ID;

  // escrita vinda de WB
  wire        xWE_WB, fWE_WB;
  wire  [4:0] rd_WB;
  wire [31:0] wbData;

  wire [31:0] xrd1_ID, xrd2_ID, frd1_ID, frd2_ID;

  regfile #(.BYPASS(RF_BYPASS)) u_rfX (
    .clk(clk), .rst(rst), .we(xWE_WB),
    .rs1(rs1_ID), .rs2(rs2_ID), .rd(rd_WB), .wr_rd(wbData),
    .rs1_o(xrd1_ID), .rs2_o(xrd2_ID)
  );

  regfileF #(.BYPASS(RF_BYPASS)) u_rfF (
    .clk(clk), .rst(rst), .we(fWE_WB),
    .rs1(rs1_ID), .rs2(rs2_ID), .rd(rd_WB), .wr_rd(wbData),
    .rs1_o(frd1_ID), .rs2_o(frd2_ID)
  );

  // ---------------------------------------------------------------- ID/EX
  reg [31:0] instr_IDEX, pc_IDEX, imm_IDEX;
  reg [31:0] xrd1_IDEX, xrd2_IDEX, frd1_IDEX, frd2_IDEX;
  reg  [4:0] rs1_IDEX, rs2_IDEX, rd_IDEX;
  reg        xWE_IDEX, fWE_IDEX, aluSrc_IDEX, fpuSrcA_IDEX, storeSrc_IDEX;
  reg        memWrite_IDEX, memToReg_IDEX, branch_IDEX, brInv_IDEX, jalr_IDEX;
  reg  [3:0] aluOp_IDEX;
  reg  [1:0] aluSrcA_IDEX, resultSel_IDEX;
  reg  [2:0] fpuOp_IDEX, fpuRm_IDEX, memMode_IDEX;

  always @ (posedge clk or posedge rst)
    if (rst)
      begin
        instr_IDEX <= NOP;   pc_IDEX <= 32'd0;  imm_IDEX <= 32'd0;
        xrd1_IDEX  <= 32'd0; xrd2_IDEX <= 32'd0;
        frd1_IDEX  <= 32'd0; frd2_IDEX <= 32'd0;
        rs1_IDEX   <= 5'd0;  rs2_IDEX <= 5'd0;  rd_IDEX <= 5'd0;
        xWE_IDEX   <= 1'b0;  fWE_IDEX <= 1'b0;
        aluOp_IDEX <= 4'd0;  aluSrcA_IDEX <= 2'd0; aluSrc_IDEX <= 1'b0;
        fpuOp_IDEX <= 3'd0;  fpuSrcA_IDEX <= 1'b0; fpuRm_IDEX  <= 3'd0;
        resultSel_IDEX <= 2'd0; storeSrc_IDEX <= 1'b0;
        memWrite_IDEX  <= 1'b0; memToReg_IDEX <= 1'b0; memMode_IDEX <= 3'd0;
        branch_IDEX    <= 1'b0; brInv_IDEX    <= 1'b0; jalr_IDEX    <= 1'b0;
      end
    else
      begin
        instr_IDEX <= instr_IFID; pc_IDEX <= pc_IFID; imm_IDEX <= imm_ID;
        xrd1_IDEX  <= xrd1_ID;    xrd2_IDEX <= xrd2_ID;
        frd1_IDEX  <= frd1_ID;    frd2_IDEX <= frd2_ID;
        rs1_IDEX   <= rs1_ID;     rs2_IDEX  <= rs2_ID;   rd_IDEX <= rd_ID;
        xWE_IDEX   <= xWE_ID;     fWE_IDEX  <= fWE_ID;
        aluOp_IDEX <= aluOp_ID;   aluSrcA_IDEX <= aluSrcA_ID; aluSrc_IDEX <= aluSrc_ID;
        fpuOp_IDEX <= fpuOp_ID;   fpuSrcA_IDEX <= fpuSrcA_ID; fpuRm_IDEX  <= fpuRm_ID;
        resultSel_IDEX <= resultSel_ID; storeSrc_IDEX <= storeSrc_ID;
        memWrite_IDEX  <= memWrite_ID;  memToReg_IDEX <= memToReg_ID;
        memMode_IDEX   <= memMode_ID;
        branch_IDEX    <= branch_ID;    brInv_IDEX    <= brInv_ID;
        jalr_IDEX      <= jalr_ID;
      end

  // registradores EX/MEM (declarados aqui porque o forwarding le EX/MEM)
  reg [31:0] instr_EXMEM, pc_EXMEM, result_EXMEM, storeData_EXMEM;
  reg  [4:0] rd_EXMEM;
  reg        xWE_EXMEM, fWE_EXMEM, memWrite_EXMEM, memToReg_EXMEM;
  reg  [2:0] memMode_EXMEM;

  // ===========================================================================
  // EX - forwarding, ALU, FPU e resolucao de desvios
  // ===========================================================================
  wire [31:0] aluA, aluB, alu_result;
  wire [31:0] fA, fB, fpu_result;

  // ------------------------------------------------- unidade de forwarding
  wire [1:0] fwdA, fwdB, fwdFA, fwdFB;

  forwarding_control u_fwd (
    .rs1_IDEX (rs1_IDEX),  .rs2_IDEX (rs2_IDEX),  .srcA_isF (fpuSrcA_IDEX),
    .rd_EXMEM (rd_EXMEM),  .xWE_EXMEM(xWE_EXMEM), .fWE_EXMEM(fWE_EXMEM),
    .rd_MEMWB (rd_WB),     .xWE_MEMWB(xWE_WB),    .fWE_MEMWB(fWE_WB),
    .fwdA(fwdA), .fwdB(fwdB), .fwdFA(fwdFA), .fwdFB(fwdFB)
  );

  // forwarding_mux de 3 entradas:  00 ID/EX   01 MEM/WB (wbData)   10 EX/MEM
  wire [31:0] xA_f, xB_f, fA_sel, fA_f, fB_f;

  mux4 u_fmux_A  (.s(fwdA),  .a(xrd1_IDEX), .b(wbData), .c(result_EXMEM), .d(xrd1_IDEX), .o(xA_f));
  mux4 u_fmux_B  (.s(fwdB),  .a(xrd2_IDEX), .b(wbData), .c(result_EXMEM), .d(xrd2_IDEX), .o(xB_f));

  // mux fA (banco X ou F) e DEPOIS o forwarding, com o banco certo (srcA_isF)
  mux2 u_mux_fA  (.s(fpuSrcA_IDEX), .a(frd1_IDEX), .b(xrd1_IDEX), .o(fA_sel));
  mux4 u_fmux_FA (.s(fwdFA), .a(fA_sel),    .b(wbData), .c(result_EXMEM), .d(fA_sel),    .o(fA_f));
  mux4 u_fmux_FB (.s(fwdFB), .a(frd2_IDEX), .b(wbData), .c(result_EXMEM), .d(frd2_IDEX), .o(fB_f));
  wire [31:0] pc_plus4_EX = pc_IDEX + 32'd4;
  wire [31:0] result_EX, storeData_EX;

  // operando A da ALU:  00 rs1 (X)   01 PC   10 zero (LUI)
  mux4 u_mux_aluA (.s(aluSrcA_IDEX), .a(xA_f), .b(pc_IDEX),
                   .c(32'd0), .d(32'd0), .o(aluA));

  // operando B da ALU:  0 rs2 (X)   1 imediato      (mux2: o = s ? a : b)
  mux2 u_mux_aluB (.s(aluSrc_IDEX), .a(imm_IDEX), .b(xB_f), .o(aluB));

  ALU u_alu (.a(aluA), .b(aluB), .ALUControl(aluOp_IDEX), .result(alu_result));

  assign fA = fA_f;
  assign fB = fB_f;

  fpu u_fpu (.a(fA), .b(fB), .op(fpuOp_IDEX), .rm(fpuRm_IDEX), .y(fpu_result));

  // resultSel:  00 ALU   01 FPU   10 PC+4 (jal/jalr)
  mux4 u_mux_res (.s(resultSel_IDEX), .a(alu_result), .b(fpu_result),
                  .c(pc_plus4_EX), .d(alu_result), .o(result_EX));

  // storeSrc:  0 rs2 do banco X (sw)   1 rs2 do banco F (fsw)
  // Usa os valores JA encaminhados: e eles que seguem para EX/MEM.
  mux2 u_mux_store (.s(storeSrc_IDEX), .a(fB_f), .b(xB_f), .o(storeData_EX));

  // desvios: zeroFlag = bit 0 da comparacao feita pela ALU
  wire zeroFlag   = alu_result[0];
  wire branchFlag = branch_IDEX & (zeroFlag ^ brInv_IDEX);

  assign exRedirect = branchFlag | jalr_IDEX;
  assign exTarget   = jalr_IDEX ? {alu_result[31:1], 1'b0}   // rs1 + imm, bit 0 zerado
                                : (pc_IDEX + imm_IDEX);      // branchOffset

  // --------------------------------------------------------------- EX/MEM

  always @ (posedge clk or posedge rst)
    if (rst)
      begin
        instr_EXMEM <= NOP; pc_EXMEM <= 32'd0;
        result_EXMEM <= 32'd0; storeData_EXMEM <= 32'd0; rd_EXMEM <= 5'd0;
        xWE_EXMEM <= 1'b0; fWE_EXMEM <= 1'b0;
        memWrite_EXMEM <= 1'b0; memToReg_EXMEM <= 1'b0; memMode_EXMEM <= 3'd0;
      end
    else
      begin
        instr_EXMEM <= instr_IDEX; pc_EXMEM <= pc_IDEX;
        result_EXMEM <= result_EX; storeData_EXMEM <= storeData_EX;
        rd_EXMEM <= rd_IDEX;
        xWE_EXMEM <= xWE_IDEX; fWE_EXMEM <= fWE_IDEX;
        memWrite_EXMEM <= memWrite_IDEX; memToReg_EXMEM <= memToReg_IDEX;
        memMode_EXMEM <= memMode_IDEX;
      end

  // ===========================================================================
  // MEM - memoria de dados
  // ===========================================================================
  wire [31:0] memData_MEM;

  dmem #(.INIT_FILE(DMEM_FILE)) u_dmem (
    .clk(clk), .reset(rst), .a(result_EXMEM), .rd(memData_MEM),
    .wd(storeData_EXMEM), .we(memWrite_EXMEM), .mode(memMode_EXMEM)
  );

  // --------------------------------------------------------------- MEM/WB
  reg [31:0] instr_MEMWB, pc_MEMWB, result_MEMWB, memData_MEMWB;
  reg  [4:0] rd_MEMWB;
  reg        xWE_MEMWB, fWE_MEMWB, memToReg_MEMWB;

  always @ (posedge clk or posedge rst)
    if (rst)
      begin
        instr_MEMWB <= NOP; pc_MEMWB <= 32'd0;
        result_MEMWB <= 32'd0; memData_MEMWB <= 32'd0; rd_MEMWB <= 5'd0;
        xWE_MEMWB <= 1'b0; fWE_MEMWB <= 1'b0; memToReg_MEMWB <= 1'b0;
      end
    else
      begin
        instr_MEMWB <= instr_EXMEM; pc_MEMWB <= pc_EXMEM;
        result_MEMWB <= result_EXMEM; memData_MEMWB <= memData_MEM;
        rd_MEMWB <= rd_EXMEM;
        xWE_MEMWB <= xWE_EXMEM; fWE_MEMWB <= fWE_EXMEM;
        memToReg_MEMWB <= memToReg_EXMEM;
      end

  // ===========================================================================
  // WB - o mesmo valor vai para os dois bancos; so grava quem tem WE = 1
  // ===========================================================================
  mux2 u_mux_wb (.s(memToReg_MEMWB), .a(memData_MEMWB), .b(result_MEMWB), .o(wbData));

  assign xWE_WB = xWE_MEMWB;
  assign fWE_WB = fWE_MEMWB;
  assign rd_WB  = rd_MEMWB;

endmodule
