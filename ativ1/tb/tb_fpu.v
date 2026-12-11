`timescale 1ns / 1ps
// =============================================================================
// tb_fpu - Teste isolado da FPU (Etapa 0 do guia)
//
// 1) os dois testes pedidos no guia, com $display legivel;
// 2) ~14 mil vetores gerados pelo modelo exato tools/fpu_ref.py
//    (tb/fpu_vectors.hex: op rm a b esperado).
// =============================================================================
module tb_fpu;
  reg  [31:0] a, b;
  reg   [2:0] op, rm;
  wire [31:0] y;

  fpu dut (.a(a), .b(b), .op(op), .rm(rm), .y(y));

  integer fd, n, errors, total;
  reg [31:0] v_op, v_rm, v_a, v_b, v_y;

  initial
  begin
    errors = 0; total = 0;

    // ---------------------------------------------------- testes do guia
    op = 3'b000; rm = 3'b111; a = 32'h3FC00000; b = 32'h40100000; #1;
    $display("fadd.s   1.5 + 2.25   = %h  (esperado 40700000)", y);
    if (y !== 32'h40700000) errors = errors + 1;

    op = 3'b010; a = 32'd5; #1;
    $display("fcvt.s.w 5            = %h  (esperado 40a00000)", y);
    if (y !== 32'h40A00000) errors = errors + 1;

    // ---------------------------------------------- vetores do modelo exato
    fd = $fopen("tb/fpu_vectors.hex", "r");
    if (fd == 0) begin $display("ERRO: tb/fpu_vectors.hex nao encontrado"); $finish; end
    while (!$feof(fd))
      begin
        n = $fscanf(fd, "%h %h %h %h %h\n", v_op, v_rm, v_a, v_b, v_y);
        if (n == 5)
          begin
            op = v_op[2:0]; rm = v_rm[2:0]; a = v_a; b = v_b; #1;
            total = total + 1;
            if (y !== v_y)
              begin
                errors = errors + 1;
                if (errors <= 10)
                  $display("  [FALHA] op=%0d rm=%0d a=%h b=%h -> %h, esperado %h",
                           op, rm, a, b, y, v_y);
              end
          end
      end
    $fclose(fd);

    $display("vetores: %0d, falhas: %0d", total, errors);
    if (errors == 0) $display(">>> FPU OK");
    else             $display(">>> FPU COM FALHAS");
    $finish;
  end
endmodule
