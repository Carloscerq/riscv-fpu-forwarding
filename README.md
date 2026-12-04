# RV32I Single Cycle — SD212_A510

Implementação do processador RISC-V de ciclo único descrito no material
`SD212_A510_Implementação RISC-V.pdf` (Aula 30).

## Estrutura

```
rtl/
  imem.v            memória de instruções (ROM, 256 palavras)
  dmem.v            memória de dados (RAM, 1024 bytes, byte-addressable)
  regfile.v         banco de registradores 32 x 32 bits
  alu.v             unidade lógica e aritmética
  extendImm.v       unidade de extensão de sinal
  control.v         decodificador / unidade de controle
  mux2.v            multiplexador 2:1
  mux4.v            multiplexador 4:1
  adder.v           somador de 32 bits
  pc.v              registrador do contador de programa
  riscv.v           integração (top-level)
  imem.s            programa de teste em assembly
  imem.hex          programa carregado pelo $readmemh
  imem.lst          listagem pc -> instrução (usada para rotular as figuras)
  imem_exemplo.hex  o programa de exemplo do slide 39
tb/
  tb_riscv.v        testbench auto-verificável
tools/
  asm.py            montador mínimo de RV32I (gera o .hex a partir do .s)
  wave.py           gera as figuras de formas de onda a partir do .vcd
docs/
  fig*.svg / .png   formas de onda (ver o relatório no fim deste arquivo)
Makefile
```

## Como rodar

Sempre a partir da raiz do projeto, porque o `imem.v` usa o caminho relativo
`./rtl/imem.hex`:

```bash
make sim
```

Saída esperada: `>>> TODOS OS TESTES PASSARAM`.

Para remontar o programa de teste depois de editar `rtl/imem.s`:

```bash
make asm
```

Para regerar as figuras de formas de onda em `docs/`:

```bash
make figs
```

Para abrir as ondas no GTKWave:

```bash
make wave
```

### Rodando no Xcelium

O projeto roda nos dois simuladores disponíveis na máquina: **Icarus Verilog**
(alvos acima) e **Cadence Xcelium 24.09** (`/cadence/XCELIUM2409`). Os alvos do
Xcelium usam o mesmo testbench e geram o mesmo `riscv.vcd`.

```bash
make xsim      # compila, elabora e simula (precisa de licença)
make xelab     # só compila e elabora — não precisa de licença de simulação
make xgui      # simula abrindo o SimVision
make xcov      # simula com cobertura de código
make xclean    # remove só os artefatos do Xcelium
```

Todos os artefatos do `xrun` (biblioteca, logs, cobertura) ficam em
`build/xcelium/`, e o `make clean` também os remove.

Se a licença não estiver configurada, aponte o servidor antes de rodar:

```bash
export CDS_LIC_FILE=<porta>@<servidor>
```

O alvo `xelab` é útil mesmo sem licença de simulação: ele exercita o
compilador e o elaborador do Xcelium e imprime os avisos encontrados,
servindo como uma segunda opinião sobre o RTL além do `iverilog -Wall`.

## O que veio do documento e o que foi completado

O material traz o código **completo** de 5 módulos, que foram transcritos
sem alterações (apenas com a diretiva `timescale` e comentários acrescentados):

| Módulo   | Slide |
|----------|-------|
| `imem`   | 12    |
| `mux2`   | 32    |
| `mux4`   | 33    |
| `adder`  | 34    |
| `pc`     | 35    |

Os demais aparecem no material apenas como **modelos truncados** — o cabeçalho
e um `(...)` no lugar do corpo. Para esses, o cabeçalho (nome do módulo, nome e
ordem das portas, larguras, `parameter` e `localparam`) foi mantido exatamente
como no documento, e o corpo foi implementado a partir do texto e das tabelas:

| Módulo      | Slide do cabeçalho | Especificação usada no corpo        |
|-------------|--------------------|-------------------------------------|
| `dmem`      | 15                 | slides 13 e 14 (modos de operação)  |
| `regfile`   | 18                 | slides 16 e 17                      |
| `ALU`       | 21                 | slide 21 (lista de `localparam`)    |
| `extendImm` | 26                 | slide 24 (tabela de formatos)       |
| `control`   | 31                 | slides 29 e 30, e o diagrama        |

O **top-level `riscv.v` não existe no documento** em forma de código — apenas
como o diagrama de microarquitetura dos slides 10 e 37. A integração foi escrita
seguindo esse diagrama, ligação por ligação.

## Codificação dos sinais de controle

Leitura dos multiplexadores a partir do diagrama (slide 10):

| Sinal    | Valor | Origem                                   |
|----------|-------|------------------------------------------|
| `PCSel`  | 0     | `PC + 4`                                 |
|          | 1     | resultado da ALU (JALR)                  |
|          | 2     | `PC + ExtImm` (JAL e desvios tomados)    |
| `RegSel` | 0     | dado lido da RAM (loads)                 |
|          | 1     | resultado da ALU                         |
|          | 2     | `ExtImm` (LUI)                           |
|          | 3     | `PC + 4` (JAL / JALR)                    |
| `rs1Sel` | 0     | `rdout1`                                 |
|          | 1     | `PC` (AUIPC)                             |
| `rs2Sel` | 0     | `rdout2`                                 |
|          | 1     | `ExtImm`                                 |

> Atenção ao `mux2` do material: `o = (s) ? a : b`. A porta `a` corresponde à
> entrada rotulada **1** no diagrama e a porta `b` à entrada rotulada **0**.
> O `riscv.v` já leva isso em conta.

Modos da memória de dados (`memMode`, slide 14):

| Valor   | Significado       | Instruções |
|---------|-------------------|------------|
| `3'b000`| 4 bytes           | LW, SW     |
| `3'b001`| unsigned 2 bytes  | LHU, SH    |
| `3'b010`| signed 2 bytes    | LH         |
| `3'b011`| unsigned 1 byte   | LBU, SB    |
| `3'b100`| signed 1 byte     | LB         |

## Instruções suportadas

Todas as do slide 29, mais os loads/stores estreitos do anexo (slide 47), que
são o motivo de existir a entrada `mode` na RAM:

```
LUI    AUIPC  JAL    JALR
BEQ    BNE    BLT    BGE    BLTU   BGEU
LB     LH     LW     LBU    LHU
SB     SH     SW
ADDI   SLTI   SLTIU  XORI   ORI    ANDI   SLLI  SRLI  SRAI
ADD    SUB    SLL    SLT    SLTU   XOR    SRL   SRA   OR   AND
```

## Observações de implementação

Três pontos em que o documento deixa uma escolha em aberto, e o que foi feito:

1. **BNE.** A lista de operações da ALU (slide 21) tem `EQ` mas não tem um
   "diferente". O `control` configura a ALU com `EQ` e **inverte a condição**
   ao decidir o `PCSel`, mantendo a ALU exatamente como especificada.

2. **JALR.** O diagrama liga o resultado da ALU direto ao mux do PC, sem o
   `and` com `~1` que a especificação oficial do RISC-V exige para zerar o bit
   0 do endereço de destino. A implementação é fiel ao diagrama. Se quiser o
   comportamento da especificação oficial, basta mascarar o bit 0 na entrada
   `b` do `u_mux_pc` em `rtl/riscv.v`.

3. **Reset.** O `pc.v` do material usa reset assíncrono em nível alto; o
   `regfile` e a `dmem` seguem a mesma convenção e zeram seu conteúdo.

O `iverilog` emite dois avisos benignos, que foram mantidos para não alterar o
código que o documento fornece:

- `$readmemh ... Not enough words in the file` — o `imem.hex` tem menos de 256
  palavras; as posições restantes ficam indefinidas e nunca são buscadas.
- `@* is sensitive to all 1024 words in array 'mem'` — é a leitura combinacional
  correta da RAM em um processador de ciclo único.

## Cobertura do testbench

O `tb/tb_riscv.v` roda o programa de `rtl/imem.s` e confere, pelos sinais
internos, 31 registradores e 5 posições da memória de dados — incluindo
extensão de sinal em `LB`, escrita parcial em `SB`/`SH`, os quatro tipos de
desvio, um desvio **não** tomado, e os endereços de retorno de `JAL` e `JALR`.

---

# Relatório de produção

## 1. Objetivo

Produzir, em Verilog sintetizável, o processador RISC-V RV32I de ciclo único
descrito no material **SD212_A510 — Implementação de um RISC-V** (Aula 30), e
comprovar seu funcionamento por simulação.

## 2. Ponto de partida: o que o material realmente fornece

A primeira etapa foi inventariar o documento. O resultado contrariou a
expectativa inicial de que bastaria transcrever código: dos 11 blocos da
microarquitetura, **apenas 5 aparecem com o corpo completo**. Os outros vêm
como modelos truncados — cabeçalho seguido de `(...)` ou `( ....)` no lugar da
lógica — e o nível superior não aparece como código, apenas como desenho.

| Situação no material | Blocos | Slides |
|---|---|---|
| Código completo | `imem`, `mux2`, `mux4`, `adder`, `pc` | 12, 32, 33, 34, 35 |
| Só o cabeçalho, corpo elidido | `dmem`, `regfile`, `ALU`, `extendImm`, `control` | 15, 18, 21, 26, 31 |
| Nenhum código, só o diagrama | `riscv` (integração) | 10 e 37 |

Boa parte da especificação do que foi elidido está em **figuras**, não em
texto: o diagrama de microarquitetura (slide 10), a tabela de formatos de
instrução (slide 24), a tabela de instruções suportadas (slide 29) e os anexos
de aritmética, lógica, load/store e desvios (slides 41–50). A extração do PDF
precisou recuperar tanto o texto quanto essas imagens para que a implementação
tivesse base.

## 3. Método

1. **Transcrição literal** dos 5 módulos completos. Única alteração: a
   diretiva `` `timescale `` e comentários. Nomes de porta, larguras e estilo
   foram preservados, inclusive a convenção invertida do `mux2`.
2. **Preservação dos cabeçalhos** dos 5 módulos truncados — nome do módulo,
   nome e ordem das portas, larguras, `parameter` e, no caso da ALU, a tabela
   completa de `localparam` com a codificação de 4 bits. Isso garante que o
   resultado continue compatível com o material e com qualquer testbench ou
   correção baseada nele.
3. **Implementação do corpo** a partir das descrições em texto e das tabelas:
   os cinco modos da RAM (slide 14), a semântica do banco de registradores
   (slides 16–17), os seis formatos de imediato (slide 24) e o conjunto de
   instruções (slide 29).
4. **Reconstrução do nível superior** lendo o diagrama dos slides 10 e 37
   ligação por ligação, para determinar a origem de cada entrada dos
   multiplexadores (resultado na tabela de codificação de sinais acima).
5. **Verificação** com um programa que exercita todas as instruções e um
   testbench auto-verificável.

## 4. Decisões de projeto

Três pontos ficaram em aberto no material e exigiram decisão explícita.

**BNE sem operação dedicada na ALU.** A lista de `localparam` do slide 21 vai
de `ADD` a `SGTE` e inclui `EQ`, mas não um "diferente". As cinco comparações
disponíveis (`EQ`, `ULT`, `UGTE`, `SLT`, `SGTE`) cobrem exatamente BEQ, BLTU,
BGEU, BLT e BGE — ou seja, BNE é o único desvio sem operação própria, o que
indica que a intenção era resolvê-lo por inversão. O decodificador configura a
ALU com `EQ` e **inverte a condição** ao escolher o `PCSel`. A ALU permanece
idêntica à especificada, e a Figura 4 mostra o efeito: no `bne`, `jump = 0` e
mesmo assim `PCSel = 2`.

**JALR sem máscara do bit 0.** A especificação oficial do RISC-V manda zerar o
bit menos significativo do endereço calculado. O diagrama do slide 10 liga o
resultado da ALU direto ao multiplexador do PC, sem esse `and`. Optou-se por
seguir o diagrama, documentando a divergência; como todos os destinos do
programa de teste são alinhados, o comportamento é idêntico na prática.

**Loads e stores estreitos.** A tabela do slide 29 lista apenas `LW` e `SW`,
mas a RAM tem uma entrada `mode` de 3 bits com cinco modos definidos, e o anexo
do slide 47 lista `LB`, `LH`, `LBU`, `LHU`, `SB` e `SH`. Essas instruções foram
implementadas: sem elas, a entrada `mode` não teria função.

## 5. Infraestrutura de verificação

Como não há toolchain RISC-V instalada, foram escritas duas ferramentas de
apoio, ambas sem dependências externas:

- **`tools/asm.py`** — montador mínimo de RV32I. Aceita rótulos, calcula os
  deslocamentos de desvio e salto e gera o `imem.hex` no formato do
  `$readmemh`, além de uma listagem `imem.lst`.
- **`tools/wave.py`** — lê o `riscv.vcd` e desenha as figuras de formas de
  onda em SVG, anotando cada ciclo com a instrução correspondente (via
  `imem.lst`) e traduzindo `AluOp`, `PCSel`, `RegSel` e `memMode` para nomes
  legíveis em vez de números.

O programa de teste tem **49 instruções** e executa **43** (as demais ficam em
caminhos propositalmente não tomados, para provar que os desvios funcionam). O
testbench faz **37 verificações** — 31 registradores, 5 palavras da memória de
dados e a invariância de `x0`.

## 6. Resultado

O projeto foi verificado em **dois simuladores independentes**, com o mesmo
testbench e o mesmo resultado:

| Simulador | Comando | Resultado | Tempo de simulação |
|---|---|---|---|
| Icarus Verilog 11 | `make sim` | 37/37 verificações OK | 815 ns |
| Cadence Xcelium 24.09 | `make xsim` | 37/37 verificações OK | 815 ns |

```
$ make xsim
...
>>> TODOS OS TESTES PASSARAM

Simulation complete via $finish(1) at time 815 NS + 0
```

O Xcelium não reportou nenhum erro nem aviso de elaboração além do mesmo
`$readmem default memory order` que vem do código original do material. A
concordância entre um simulador de código aberto e um comercial é um indício
forte de que o RTL não depende de comportamento específico de ferramenta.

### Equivalência das formas de onda

Os dois simuladores produzem VCDs bem diferentes em tamanho — 34 KB no
iverilog contra 106 KB no Xcelium — porque o Xcelium também registra os
transitórios combinacionais de largura zero que ocorrem na borda de clock.
Isso fazia o gerador de figuras quebrar barramentos em segmentos repetidos.

O `tools/wave.py` passou então a normalizar os valores (larguras de bits
diferentes para o mesmo número), descartar pulsos mais curtos que 0,1 ns e
unir vizinhos iguais. Com isso, **as cinco figuras saem byte a byte idênticas
a partir de qualquer um dos dois VCDs** — o que, de quebra, é mais uma
confirmação de que os simuladores concordam ciclo a ciclo:

```
$ diff figs_iverilog/ figs_xcelium/
---> 5 identicas, 0 diferentes
```

Dimensão do código produzido:

| Arquivo | Linhas |
|---|---:|
| `rtl/control.v` | 230 |
| `rtl/riscv.v` | 159 |
| `rtl/dmem.v` | 85 |
| `rtl/extendImm.v` | 56 |
| `rtl/alu.v` | 50 |
| `rtl/regfile.v` | 35 |
| `rtl/mux4.v` | 32 |
| `rtl/imem.v`, `rtl/pc.v` | 21 cada |
| `rtl/mux2.v` | 19 |
| `rtl/adder.v` | 12 |
| `tb/tb_riscv.v` | 139 |
| `tools/asm.py` + `tools/wave.py` | 538 |

## 7. Formas de onda

As figuras abaixo vêm do mesmo `riscv.vcd` produzido por `make sim`. Em todas,
a linha **`instrucao`** mostra a instrução que está sendo executada no ciclo,
obtida cruzando `pc_out` com a listagem do montador.

### 7.1 Reset, busca e escrita no banco de registradores

![Reset e busca](docs/fig1_reset_busca.svg)

`rst` é solto em 20 ns. A partir daí o processador executa **uma instrução por
ciclo**: `pc_out` avança de 4 em 4 (0, 4, 8, 12, …), `instr` acompanha o
conteúdo da ROM, e `AluOp` muda a cada instrução (`ADD`, `SUB`, `AND`, `OR`,
`XOR`). `regWE` permanece em 1 porque todas essas instruções escrevem em `rd`,
e `wr_data` carrega o resultado correto antes de cada borda de subida —
2, 4, 6, 2, 4, 6, 4. Isso comprova o ciclo completo busca → decodificação →
execução → escrita dentro de um único período de clock.

### 7.2 ALU, extensão de sinal, LUI e AUIPC

![ALU e imediatos](docs/fig2_alu_imediatos.svg)

Três evidências nesta figura:

- **`rs1Sel` sobe exatamente durante o `auipc`** e `alu_a` passa a valer 56,
  que é o próprio `pc_out` naquele ciclo — o multiplexador está selecionando o
  PC como operando, como manda o diagrama.
- **`lui x14, 0x12345`** produz `ext_imm = 305418240` (`0x12345000`) e
  `wr_data` igual a esse valor, embora `alu_result` seja outro: `RegSel = 2`
  desvia o imediato direto para o banco de registradores, sem passar pela ALU.
- **`srai x21, x10, 1`** mostra `ext_imm = 1025` (`0x401`), porque o campo
  `funct7` ocupa a parte alta do imediato tipo I; a ALU usa apenas
  `b[4:0] = 1` e devolve `FFFFFFFC`, ou seja, −4 — o deslocamento aritmético
  preservou o sinal.

### 7.3 Memória de dados

![Memória de dados](docs/fig3_memoria.svg)

A sequência `sw`/`lw`, `sh`/`lhu`, `sb`/`lb` percorre os três tamanhos de
acesso. `alu_result` fornece o endereço (64, 72, 80), `memWE` sobe só nas
escritas e `memMode` muda conforme a largura (`0 word`, `1 hw u`, `3 b u`,
`4 byte s`).

O trecho destacado é o mais relevante: `sb x10, 16(x24)` grava **um único
byte** de `FFFFFFF8`, e o `lb` seguinte devolve `mem_rdata = FFFFFFF8` — a
unidade de leitura replicou o bit de sinal do byte `0xF8` para os 32 bits. Com
`RegSel = 0`, esse valor chega a `wr_data` e vai para `x27`.

### 7.4 Desvios condicionais

![Desvios](docs/fig4_desvios.svg)

Esta figura comprova o mecanismo de desvio inteiro, incluindo a decisão de
projeto do BNE:

| Instrução | `AluOp` | `alu_a`, `alu_b` | `jump` | `PCSel` | `pc_next` |
|---|---|---|---|---|---|
| `beq x1, x1` | `EQ` | 2, 2 | 1 | 2 PC+imm | 128 (pula 124) |
| `bne x1, x2` | `EQ` | 2, 4 | **0** | **2 PC+imm** | 140 (pula 136) |
| `blt x10, x1` | `SLT` | −8, 2 | 1 | 2 PC+imm | 152 (pula 148) |
| `bgeu x1, x10` | `UGTE` | 2, −8 | 0 | **0 PC+4** | 160 (segue) |

No `bne`, `jump = 0` e o desvio acontece mesmo assim — é a condição invertida
no decodificador. No `bgeu`, `2 >= 0xFFFFFFF8` é falso em aritmética sem
sinal, o desvio **não** é tomado e o PC segue para `PC+4`; a instrução seguinte
executa e grava 1 em `x31`, o que o testbench confirma. `regWE` fica em 0
durante todos os desvios, como esperado.

### 7.5 Saltos incondicionais

![jal e jalr](docs/fig5_jal_jalr.svg)

No `jal` (PC = 164): `PCSel = 2` leva o PC para 176, pulando duas instruções, e
`RegSel = 3` grava `pc_plus4 = 168` como endereço de retorno.

No `jalr` (PC = 180): a ALU soma `x24 + 20 = 188`, `PCSel = 1` seleciona esse
resultado e `RegSel = 3` grava 184 em `x24`. Como a leitura do banco de
registradores é combinacional e a escrita é síncrona, a instrução lê o valor
antigo de `x24` (168) e grava o novo (184) no mesmo ciclo — o comportamento
correto, e um bom teste da separação leitura/escrita.

A última instrução, `jal x0, halt`, mantém `pc_next = 192` indefinidamente.
`regWE` continua em 1, mas o destino é `x0`: a escrita é descartada, e o
testbench confirma que `x0` permaneceu zero.

## 8. Limitações e possíveis extensões

- Não implementa `FENCE`, `ECALL`, `EBREAK` nem os CSRs — coerente com o
  escopo do material.
- Não há detecção de endereço desalinhado nem de instrução inválida; um
  `opcode` desconhecido é tratado como NOP.
- `JALR` não zera o bit 0 do destino (ver seção 4).
- As memórias são pequenas (1 KB de instruções, 1 KB de dados), como no
  material. Ambas são parametrizáveis.
