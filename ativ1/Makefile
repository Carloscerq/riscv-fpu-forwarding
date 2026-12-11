# =============================================================================
# Atividade 1 - pipeline de 5 estagios com FPU, sem forwarding
# Rode sempre a partir desta pasta (ativ1/).
# =============================================================================
RTL  := $(wildcard rtl/*.v)
IV   := iverilog -g2005
PY   := python3

.PHONY: figs all asm fpu control sim sem_bolhas test clean

all: test

## monta os programas e gera a versao com bolhas (regra 4 - d)
asm:
	$(PY) ../tools/asm.py prog/prog_ativ1.s prog/prog_ativ1.hex > /dev/null
	$(PY) ../tools/bolhas.py prog/prog_ativ1.s prog/prog_ativ1_bolhas.s 
	$(PY) ../tools/asm.py prog/prog_ativ1_bolhas.s prog/prog_ativ1_bolhas.hex > /dev/null

## Etapa 0: FPU isolada (testes do guia + vetores do modelo exato)
fpu: | build
	$(PY) tools/fpu_ref.py tb/fpu_vectors.hex > /dev/null
	$(IV) -o build/tb_fpu rtl/fpu.v tb/tb_fpu.v
	vvp build/tb_fpu

## Etapa 2: tabela de sinais do Control
control: | build
	$(IV) -o build/tb_control rtl/control.v tb/tb_control.v
	vvp build/tb_control

## Etapa 3: programa SEM bolhas (so f1..f4 devem dar certo)
sem_bolhas: | build
	$(IV) -DSEM_BOLHAS -D'PROG="prog/prog_ativ1.hex"' -D'VCD="build/ativ1_sem_bolhas.vcd"' \
	      -o build/sim_sem_bolhas $(RTL) tb/tb_riscv.v
	vvp build/sim_sem_bolhas

## Etapa 4: programa COM bolhas (resultado final)
sim: | build
	$(IV) -D'PROG="prog/prog_ativ1_bolhas.hex"' -D'VCD="build/ativ1.vcd"' \
	      -o build/sim $(RTL) tb/tb_riscv.v
	vvp build/sim

test: fpu control sem_bolhas sim

## formas de onda para o relatorio (SVG + PNG em ../docs/ativ1)
figs: sim sem_bolhas
	$(PY) ../tools/wave_pipe.py ativ1 build prog ../docs/ativ1

build:
	@mkdir -p build

clean:
	rm -rf build
