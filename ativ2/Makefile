# =============================================================================
# Atividade 2 - pipeline de 5 estagios com FPU e forwarding
# Rode sempre a partir desta pasta (ativ2/).
# =============================================================================
RTL  := $(wildcard rtl/*.v)
IV   := iverilog -g2005
PY   := python3
SRC  := prog/prog_ativ2_fonte.s

.PHONY: figs all asm forwarding sim opcaoB test clean

all: test

## gera os programas: Opcao A (bypass) e Opcao B (sem bypass)
asm:
	$(PY) ../tools/bolhas.py $(SRC) prog/prog_ativ2.s --forwarding --bypass
	$(PY) ../tools/asm.py prog/prog_ativ2.s prog/prog_ativ2.hex > /dev/null
	$(PY) ../tools/bolhas.py $(SRC) prog/prog_ativ2_opcaoB.s --forwarding
	$(PY) ../tools/asm.py prog/prog_ativ2_opcaoB.s prog/prog_ativ2_opcaoB.hex > /dev/null

## Etapa 5: forwarding_control isolada (4 casos do guia + bordas)
forwarding: | build
	$(IV) -o build/tb_fwd rtl/forwarding_control.v tb/tb_forwarding.v
	vvp build/tb_fwd

## Etapa 6, Opcao A: bypass no register file, nenhum NOP de dados
sim: | build
	$(IV) -D'PROG="prog/prog_ativ2.hex"' -D'VCD="build/ativ2.vcd"' -DRF_BYPASS=1 \
	      -o build/sim $(RTL) tb/tb_riscv.v
	vvp build/sim

## Etapa 6, Opcao B: register file sem bypass, 2 NOPs
opcaoB: | build
	$(IV) -D'PROG="prog/prog_ativ2_opcaoB.hex"' -D'VCD="build/ativ2_opcaoB.vcd"' -DRF_BYPASS=0 \
	      -o build/sim_opcaoB $(RTL) tb/tb_riscv.v
	vvp build/sim_opcaoB

test: forwarding sim opcaoB

## formas de onda para o relatorio (SVG + PNG em ../docs/ativ2)
figs: sim opcaoB
	$(PY) ../tools/wave_pipe.py ativ2 build prog ../docs/ativ2

build:
	@mkdir -p build

clean:
	rm -rf build
