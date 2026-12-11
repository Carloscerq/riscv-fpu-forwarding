`timescale 1ns / 1ps
// =============================================================================
// fpu - Unidade de Ponto Flutuante (subconjunto RV32F, precisao simples)
//
// Combinacional: o resultado sai no mesmo ciclo, dentro do estagio EX.
//
//   op = 3'b000  FADD     y = a + b                       (a, b em float)
//   op = 3'b001  FMUL     y = a * b                       (a, b em float)
//   op = 3'b010  FCVT_SW  y = float(int32 a)              (fcvt.s.w)
//   op = 3'b011  FCVT_WS  y = int32(float a)              (fcvt.w.s)
//   op = 3'b100  FMV_WX   y = a  (so copia os bits)       (fmv.w.x)
//
// rm (funct3 da instrucao) escolhe o arredondamento, como no RISC-V:
//   000 RNE (par mais proximo)  001 RTZ (truncar)  010 RDN (para -inf)
//   011 RUP (para +inf)         100 RMM (mais proximo, empate p/ longe de 0)
//   111 DYN: usaria o CSR frm; como nao ha CSRs, vale RNE (valor de reset).
//
// Simplificacoes (documentadas no relatorio):
//   - subnormais na entrada valem zero, e resultados abaixo do menor
//     normal viram zero com sinal (flush-to-zero);
//   - qualquer NaN de saida e o NaN canonico 0x7FC00000;
//   - nao ha flags de excecao (fflags).
// =============================================================================
module fpu (a, b, op, rm, y);
  input      [31:0] a, b;
  input       [2:0] op;
  input       [2:0] rm;
  output reg [31:0] y;

  localparam FADD    = 3'b000;
  localparam FMUL    = 3'b001;
  localparam FCVT_SW = 3'b010;
  localparam FCVT_WS = 3'b011;
  localparam FMV_WX  = 3'b100;

  localparam QNAN = 32'h7FC0_0000;

  // DYN (111) e codigos reservados caem em RNE
  wire [2:0] rmode = (rm > 3'b100) ? 3'b000 : rm;

  // ---------------------------------------------------------------------------
  // Decide se o valor truncado deve ser incrementado (comum a todas as ops).
  // lsb: ultimo bit mantido   g: guard   st: OR de todos os bits abaixo do g
  // ---------------------------------------------------------------------------
  function round_up;
    input [2:0] mode;
    input       sign, lsb, g, st;
    begin
      case (mode)
        3'b000 : round_up = g & (st | lsb);        // RNE
        3'b001 : round_up = 1'b0;                  // RTZ
        3'b010 : round_up = sign  & (g | st);      // RDN
        3'b011 : round_up = ~sign & (g | st);      // RUP
        3'b100 : round_up = g;                     // RMM
        default: round_up = g & (st | lsb);
      endcase
    end
  endfunction

  // ---------------------------------------------------------------------------
  // Arredonda e empacota um resultado ja normalizado.
  //   mant[26]   = 1 implicito      mant[25:3] = fracao (23 bits)
  //   mant[2]    = guard            mant[1:0]  = demais bits (sticky)
  //   exp        = expoente com bias (pode estar fora de 1..254)
  // ---------------------------------------------------------------------------
  function [31:0] round_pack;
    input [2:0]        mode;
    input              sign;
    input signed [11:0] exp;
    input [26:0]       mant;
    reg   [24:0]       m;
    reg signed [11:0]  e;
    begin
      m = {1'b0, mant[26:3]} +
          round_up(mode, sign, mant[3], mant[2], |mant[1:0]);
      e = exp;
      if (m[24])                       // 1.111..1 + 1 = 10.000..0
        begin
          m = m >> 1;
          e = e + 1;
        end

      if (e >= 255)                    // overflow
        begin
          if (mode == 3'b001 ||
              (mode == 3'b010 && !sign) ||
              (mode == 3'b011 &&  sign))
            round_pack = {sign, 8'hFE, 23'h7FFFFF};   // maior finito
          else
            round_pack = {sign, 8'hFF, 23'h0};        // infinito
        end
      else if (e <= 0)                 // underflow: flush-to-zero
        round_pack = {sign, 31'd0};
      else
        round_pack = {sign, e[7:0], m[22:0]};
    end
  endfunction

  // ------------------------------------------------------------ campos
  wire        sa = a[31], sb = b[31];
  wire  [7:0] ea = a[30:23], eb = b[30:23];
  wire [22:0] fa = a[22:0], fb = b[22:0];

  wire a_zero = (ea == 8'd0);                    // zero ou subnormal
  wire b_zero = (eb == 8'd0);
  wire a_inf  = (ea == 8'hFF) && (fa == 0);
  wire b_inf  = (eb == 8'hFF) && (fb == 0);
  wire a_nan  = (ea == 8'hFF) && (fa != 0);
  wire b_nan  = (eb == 8'hFF) && (fb != 0);

  wire [23:0] ma = {1'b1, fa};
  wire [23:0] mb = {1'b1, fb};

  // ======================================================================
  // FADD
  // ======================================================================
  reg  [31:0] add_y;
  reg         big_s, sml_s;
  reg   [7:0] big_e, sml_e, diff;
  reg  [26:0] big_m, sml_m;        // {1.fracao, g, r, s}
  reg  [27:0] sum;
  reg signed [11:0] add_e;
  integer     k, lz;

  always @ (*)
  begin
    // ordena por magnitude: big >= sml
    if (a[30:0] >= b[30:0])
      begin
        big_s = sa; big_e = ea; big_m = {ma, 3'b0};
        sml_s = sb; sml_e = eb; sml_m = {mb, 3'b0};
      end
    else
      begin
        big_s = sb; big_e = eb; big_m = {mb, 3'b0};
        sml_s = sa; sml_e = ea; sml_m = {ma, 3'b0};
      end

    diff = big_e - sml_e;

    // alinhamento com sticky: o que sai pela direita vira o bit 0
    if (diff >= 8'd27)
      sml_m = {26'd0, |sml_m};
    else
      begin
        for (k = 0; k < 27; k = k + 1)
          if (k < diff && sml_m[k]) sml_m[0] = 1'b1;
        sml_m = (sml_m >> diff) | {26'd0, sml_m[0]};
      end

    add_e = {4'd0, big_e};

    if (big_s == sml_s)
      sum = {1'b0, big_m} + {1'b0, sml_m};
    else
      sum = {1'b0, big_m} - {1'b0, sml_m};

    // normalizacao
    if (sum[27])                               // carry: desloca 1 p/ direita
      begin
        sum   = {1'b0, sum[27:2], sum[1] | sum[0]};
        add_e = add_e + 1;
      end
    else
      begin
        lz = 0;                                // zeros a esquerda do bit 26
        for (k = 0; k <= 26; k = k + 1)
          if (sum[k]) lz = 26 - k;
        sum   = sum << lz;
        add_e = add_e - lz;
      end

    // casos especiais
    if (a_nan || b_nan || (a_inf && b_inf && (sa != sb)))
      add_y = QNAN;
    else if (a_inf)
      add_y = a;
    else if (b_inf)
      add_y = b;
    else if (a_zero && b_zero)
      add_y = {(sa & sb) | ((sa | sb) & (rmode == 3'b010)), 31'd0};
    else if (a_zero)
      add_y = b;
    else if (b_zero)
      add_y = a;
    else if (sum == 28'd0)                    // x + (-x)
      add_y = {(rmode == 3'b010), 31'd0};
    else
      add_y = round_pack(rmode, big_s, add_e, sum[26:0]);
  end

  // ======================================================================
  // FMUL
  // ======================================================================
  reg  [31:0] mul_y;
  reg  [47:0] prod;
  reg  [26:0] mul_m;
  reg signed [11:0] mul_e;
  wire        mul_s = sa ^ sb;

  always @ (*)
  begin
    prod  = ma * mb;                           // 1.x * 1.y = [1, 4)
    mul_e = $signed({4'd0, ea}) + $signed({4'd0, eb}) - 12'sd127;

    if (prod[47])
      begin
        mul_m = {prod[47:24], prod[23], prod[22], |prod[21:0]};
        mul_e = mul_e + 1;
      end
    else
      mul_m = {prod[46:23], prod[22], prod[21], |prod[20:0]};

    if (a_nan || b_nan || (a_inf && b_zero) || (b_inf && a_zero))
      mul_y = QNAN;
    else if (a_inf || b_inf)
      mul_y = {mul_s, 8'hFF, 23'd0};
    else if (a_zero || b_zero)
      mul_y = {mul_s, 31'd0};
    else
      mul_y = round_pack(rmode, mul_s, mul_e, mul_m);
  end

  // ======================================================================
  // FCVT.S.W  (inteiro com sinal -> float)
  // ======================================================================
  reg  [31:0] cvsw_y;
  reg  [31:0] mag, norm;
  integer     msb;

  always @ (*)
  begin
    mag = sa ? (~a + 32'd1) : a;               // -2^31 da 0x80000000: ok
    msb = 0;
    for (k = 0; k < 32; k = k + 1)
      if (mag[k]) msb = k;
    norm = mag << (31 - msb);                  // 1 implicito no bit 31

    if (a == 32'd0)
      cvsw_y = 32'd0;
    else
      cvsw_y = round_pack(rmode, sa, 12'sd127 + msb,
                          {norm[31:8], norm[7], norm[6], |norm[5:0]});
  end

  // ======================================================================
  // FCVT.W.S  (float -> inteiro com sinal, saturando)
  // ======================================================================
  reg  [31:0] cvws_y;
  reg  [63:0] w, rem;
  reg  [32:0] ival;                            // magnitude com 1 bit extra
  reg signed [11:0] eu;                        // expoente sem bias
  reg   [6:0] shamt;
  reg         g_ws, st_ws;

  always @ (*)
  begin
    eu   = $signed({4'd0, ea}) - 12'sd127;
    w    = {8'd0, ma, 32'd0};                  // valor = w * 2^(eu-55)
    ival = 33'd0; g_ws = 1'b0; st_ws = 1'b0;
    rem  = 64'd0; shamt = 7'd0;

    if (a_zero)
      ;                                        // 0 (subnormais tambem)
    else if (eu < -1)                          // |a| < 0.5
      st_ws = 1'b1;
    else if (eu <= 31)
      begin
        shamt = 7'd55 - eu[6:0];               // 24..56
        ival  = w >> shamt;
        rem   = w << (7'd64 - shamt);          // bits descartados, no topo
        g_ws  = rem[63];
        st_ws = |rem[62:0];
      end

    ival = ival + round_up(rmode, sa, ival[0], g_ws, st_ws);

    if (a_nan || (!sa && (a_inf || eu > 31 || ival > 33'h0_7FFF_FFFF)))
      cvws_y = 32'h7FFF_FFFF;                  // NaN e +overflow
    else if (sa && (a_inf || eu > 31 || ival > 33'h0_8000_0000))
      cvws_y = 32'h8000_0000;                  // -overflow
    else
      cvws_y = sa ? (~ival[31:0] + 32'd1) : ival[31:0];
  end

  // ======================================================================
  // seletor de saida
  // ======================================================================
  always @ (*)
  begin
    case (op)
      FADD    : y = add_y;
      FMUL    : y = mul_y;
      FCVT_SW : y = cvsw_y;
      FCVT_WS : y = cvws_y;
      FMV_WX  : y = a;
      default : y = 32'd0;
    endcase
  end

endmodule
