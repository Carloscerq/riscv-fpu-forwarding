# =============================================================================
# RV32I Single Cycle - SD212_A510
#
# Sempre execute a partir da raiz do projeto: o imem.v carrega o programa
# pelo caminho relativo "./rtl/imem.hex".
# =============================================================================

RTL    := $(wildcard rtl/*.v)
TB     := tb/tb_riscv.v
TOP    := tb_riscv
SIM    := build/sim
VCD    := riscv.vcd

IVFLAGS := -g2005

# ----------------------------------------------------------------- Xcelium
# Instalacao usada: /cadence/XCELIUM2409 (xrun 24.09).
# A simulacao exige licenca; aponte o servidor antes de rodar, por exemplo:
#   export CDS_LIC_FILE=5280@servidor-de-licencas
# O alvo 'xelab' (compilacao + elaboracao) roda sem licenca de simulacao e
# serve como uma segunda verificacao do RTL, alem do iverilog.
XRUN   := xrun
XDIR   := build/xcelium
XFLAGS := -64bit -timescale 1ns/1ps -nohistory \
          -xmlibdirname $(XDIR)/xcelium.d \
          -top $(TOP) $(RTL) $(TB)

.PHONY: all sim asm figs wave clean \
        xsim xelab xgui xcov xclean

all: sim

## monta rtl/imem.s -> rtl/imem.hex
asm:
	python3 tools/asm.py rtl/imem.s rtl/imem.hex

## gera as figuras de formas de onda em docs/ a partir do riscv.vcd
figs: $(VCD)
	python3 tools/wave.py $(VCD) rtl/imem.lst docs

$(VCD): $(SIM)
	vvp $(SIM) > /dev/null

## compila e roda o testbench auto-verificavel
sim: $(SIM)
	vvp $(SIM)

$(SIM): $(RTL) $(TB)
	@mkdir -p build
	iverilog $(IVFLAGS) -o $(SIM) $(RTL) $(TB)

## abre as formas de onda
wave: $(VCD)
	gtkwave $(VCD) &

# =============================================================================
# Fluxo Xcelium (xrun)
#
# Os alvos abaixo rodam o MESMO testbench do fluxo iverilog e geram o mesmo
# riscv.vcd, entao 'make figs' funciona depois de qualquer um dos dois.
# Todos os artefatos do xrun ficam em build/xcelium/.
# =============================================================================

## compila, elabora e simula com o Xcelium (precisa de licenca)
xsim: | $(XDIR)
	@$(XRUN) $(XFLAGS) -access +rwc -l $(XDIR)/xrun.log; \
	st=$$?; \
	if [ $$st -ne 0 ] && grep -q NOLICN $(XDIR)/xrun.log 2>/dev/null; then \
	  echo ""; \
	  echo "=================================================================="; \
	  echo " O Xcelium compilou e elaborou o projeto, mas nao conseguiu"; \
	  echo " licenca de simulacao. Aponte o servidor antes de rodar:"; \
	  echo ""; \
	  echo "     export CDS_LIC_FILE=<porta>@<servidor>"; \
	  echo ""; \
	  echo " Sem licenca de simulacao voce ainda pode:"; \
	  echo "     make xelab   checar o RTL com o proprio Xcelium"; \
	  echo "     make sim     rodar o mesmo testbench no iverilog"; \
	  echo "=================================================================="; \
	fi; \
	exit $$st

## so compila e elabora: checagem de RTL que dispensa licenca de simulacao
xelab: | $(XDIR)
	$(XRUN) $(XFLAGS) -elaborate -l $(XDIR)/xelab.log
	@echo ""
	@echo "--- erros e avisos do Xcelium ---"
	@grep -E '\*[WEF],' $(XDIR)/xelab.log || echo "(nenhum)"

## simula abrindo o SimVision
xgui: | $(XDIR)
	$(XRUN) $(XFLAGS) -access +rwc -gui -l $(XDIR)/xgui.log

## simula com cobertura de codigo; a base fica em build/xcelium/cov
## (o visualizador 'imc' nao esta instalado nesta maquina; se estiver na sua,
##  abra com:  imc -load build/xcelium/cov)
xcov: | $(XDIR)
	$(XRUN) $(XFLAGS) -access +rwc -coverage all \
	        -covoverwrite -covworkdir $(XDIR)/cov -l $(XDIR)/xcov.log
	@echo ""
	@echo "base de cobertura gravada em $(XDIR)/cov"

$(XDIR):
	@mkdir -p $(XDIR)

## remove apenas os artefatos do Xcelium
xclean:
	rm -rf $(XDIR) xcelium.d xrun.log xrun.history .simvision waves.shm INCA_libs

clean: xclean
	rm -rf build $(VCD)
