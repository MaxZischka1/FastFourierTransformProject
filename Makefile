.DELETE_ON_ERROR:
.DEFAULT_GOAL := help
.SUFFIXES:

override BUILD := build
ICE40 := $(BUILD)/ice40
ARTY := $(BUILD)/arty
LEDTEST := $(BUILD)/ledTest
ADCTEST := $(BUILD)/adcTest
ADCRAW := $(BUILD)/adcRaw
FORMAL := $(BUILD)/formal
CELLS := $(BUILD)/cells

VERILATOR := verilator
VERILATOR_MIN := 5.038

FFT_SRCS := rtl/fft/TopLevel.sv rtl/fft/MUX2.sv rtl/fft/SDFCell.sv rtl/fft/dataAdder.sv rtl/fft/DelayLine.sv rtl/fft/ice40/SBM16.sv rtl/fft/SDFCell0.sv rtl/fft/Cell1BFU.sv rtl/fft/xilinx/DSP48Mult.sv
TOP_SRCS := rtl/top.sv rtl/frontend/adcSpi.sv rtl/frontend/fifo.sv rtl/display/magToBin.sv rtl/display/ledDriver.sv $(FFT_SRCS)

SB_MAC16_SIM := $(CELLS)/SB_MAC16.v
DSP48E1_SIM := $(CELLS)/DSP48E1.v
VENDOR_SIM := $(SB_MAC16_SIM) $(DSP48E1_SIM)
TB_COMMON := sim/verilatorTB.h sim/verilatorTB.cpp

WARN_FLAGS := -Wall -Wno-PROCASSINIT -Wno-UNDRIVEN -Wno-PINCONNECTEMPTY -Wno-UNUSEDSIGNAL -Wno-EOFNEWLINE
LINT_FLAGS := $(WARN_FLAGS) -Wno-DECLFILENAME -Wno-CASEINCOMPLETE
TOP_SIM_PARAMS := -GreadDivCount=64 -GdecayDiv=2
ARTY_GFLAGS := -GN=1024 -Gxilinx=1

SIMS := SBM16 DSP48Mult SDFCell TopLevel adcSpi magToBin ledDriver top TopLevelArty topArty

SBM16_SRCS := rtl/fft/ice40/SBM16.sv $(SB_MAC16_SIM)
SBM16_GFLAGS := -GlogN=4 -GlogSize=4
SBM16_DATA := twiddleRE.hex twiddleIM.hex

DSP48Mult_SRCS := rtl/fft/xilinx/DSP48Mult.sv $(DSP48E1_SIM)
DSP48Mult_GFLAGS := -GlogN=4 -GlogSize=4
DSP48Mult_DATA := twiddleRE.hex twiddleIM.hex

SDFCell_SRCS := $(FFT_SRCS) $(VENDOR_SIM)
SDFCell_WARN := -Wno-UNUSED
SDFCell_DATA := twiddleRE.hex twiddleIM.hex inputsRE.hex inputsIM.hex

TopLevel_SRCS := $(FFT_SRCS) $(VENDOR_SIM)
TopLevel_WARN := -Wno-UNUSED
TopLevel_DEFS := -DFFTN=16
TopLevel_DATA := twiddleRE.hex twiddleIM.hex inputsRE.hex inputsIM.hex

adcSpi_SRCS := rtl/frontend/adcSpi.sv
adcSpi_WARN := -Wno-UNUSED -Wno-DECLFILENAME

magToBin_SRCS := rtl/display/magToBin.sv
magToBin_WARN := -Wno-UNUSED
magToBin_DATA := fftOutRE.hex fftOutIM.hex

ledDriver_SRCS := rtl/display/ledDriver.sv
ledDriver_WARN := -Wno-UNUSED
ledDriver_GFLAGS := -GreadDivCount=8 -GdecayDiv=40

top_SRCS := $(TOP_SRCS) $(VENDOR_SIM)
top_WARN := -Wno-UNUSED -Wno-DECLFILENAME -Wno-CASEINCOMPLETE
top_GFLAGS := $(TOP_SIM_PARAMS)
top_DEFS := -DFFTN=16
top_DATA := twiddleRE.hex twiddleIM.hex
top_RUN := ./obj_dir_top/Vtop && ./obj_dir_top/Vtop +notrace +nohann

TopLevelArty_TOP := TopLevel
TopLevelArty_SRCS := $(FFT_SRCS) $(VENDOR_SIM)
TopLevelArty_WARN := -Wno-UNUSED
TopLevelArty_GFLAGS := $(ARTY_GFLAGS)
TopLevelArty_DEFS := -DFFTN=1024
TopLevelArty_DATA := twiddleRE1024.hex twiddleIM1024.hex inputsRE.hex inputsIM.hex
TopLevelArty_RUN := ./obj_dir_TopLevelArty/VTopLevel +notrace

topArty_TOP := top
topArty_SRCS := $(TOP_SRCS) $(VENDOR_SIM)
topArty_WARN := -Wno-UNUSED -Wno-DECLFILENAME -Wno-CASEINCOMPLETE
topArty_GFLAGS := $(TOP_SIM_PARAMS) $(ARTY_GFLAGS) -GinternalCount=195
topArty_DEFS := -DFFTN=1024 -O2
topArty_DATA := twiddleRE1024.hex twiddleIM1024.hex
topArty_RUN := ./obj_dir_topArty/Vtop +notrace && ./obj_dir_topArty/Vtop +notrace +boost && ./obj_dir_topArty/Vtop +notrace +nohann

define VSIM
$(1)_TOP ?= $(1)
$(1)_BIN := $(BUILD)/obj_dir_$(1)/V$$($(1)_TOP)
$$($(1)_BIN): $$($(1)_SRCS) sim/tb_$$($(1)_TOP).cpp $(TB_COMMON) Makefile | $(BUILD)
	$$(VERILATOR) $$(WARN_FLAGS) $$($(1)_WARN) --trace --cc --exe --build -j 0 $$($(1)_SRCS) $$($(1)_GFLAGS) --top-module $$($(1)_TOP) sim/tb_$$($(1)_TOP).cpp sim/verilatorTB.cpp --Mdir $(BUILD)/obj_dir_$(1) -CFLAGS "-DVERILATOR -std=c++17 $$($(1)_DEFS)"
.PHONY: sim_$(1) waves_$(1)
sim_$(1): $$($(1)_BIN) $$(addprefix $(BUILD)/,$$($(1)_DATA))
	cd $(BUILD) && $$(or $$($(1)_RUN),./obj_dir_$(1)/V$$($(1)_TOP))
waves_$(1): sim_$(1)
	gtkwave $(BUILD)/waveform_$$($(1)_TOP).vcd
endef
$(foreach unit,$(SIMS),$(eval $(call VSIM,$(unit))))

.PHONY: sim_LEDDr waves_LEDDr
sim_LEDDr: sim_ledDriver
waves_LEDDr: waves_ledDriver

$(BUILD) $(ICE40) $(ARTY) $(LEDTEST) $(ADCTEST) $(ADCRAW) $(FORMAL) $(CELLS):
	mkdir -p $@

$(BUILD)/twiddle%.hex: rtl/fft/twiddle%.hex | $(BUILD)
	cp $< $@

$(BUILD)/inputs%.hex: sim/vectors/inputs%.hex | $(BUILD)
	cp $< $@

$(BUILD)/twiddleRE1024.hex: scripts/twiddleGen.py | $(BUILD)
	cd $(BUILD) && python3 $(CURDIR)/scripts/twiddleGen.py 1024

$(BUILD)/twiddleIM1024.hex: $(BUILD)/twiddleRE1024.hex

$(BUILD)/fftOutRE.hex: scripts/magGen.py $(BUILD)/inputsRE.hex $(BUILD)/inputsIM.hex $(BUILD)/twiddleRE.hex $(BUILD)/twiddleIM.hex
	cd $(BUILD) && python3 $(CURDIR)/scripts/magGen.py

$(BUILD)/fftOutIM.hex: $(BUILD)/fftOutRE.hex

YOSYS_DATDIR = $(shell yosys-config --datdir)

$(SB_MAC16_SIM): | $(CELLS)
	{ for w in WIDTHEXPAND WIDTHTRUNC UNUSEDSIGNAL UNDRIVEN DECLFILENAME; do echo "/* verilator lint_off $$w */"; done; awk '/^module SB_MAC16/,/^endmodule/' $(YOSYS_DATDIR)/ice40/cells_sim.v; } > $@
	@grep -q '^endmodule' $@ || { echo "could not extract SB_MAC16 from $(YOSYS_DATDIR)/ice40/cells_sim.v (is yosys-config on PATH?)"; exit 1; }

$(DSP48E1_SIM): | $(CELLS)
	{ for w in WIDTHEXPAND WIDTHTRUNC UNUSEDSIGNAL UNDRIVEN DECLFILENAME GENUNNAMED UNUSEDPARAM PROCASSINIT COMBDLY LATCH CASEINCOMPLETE BLKSEQ MULTIDRIVEN UNOPTFLAT WIDTH ASCRANGE SELRANGE; do echo "/* verilator lint_off $$w */"; done; awk '/^module DSP48E1/,/^endmodule/' $(YOSYS_DATDIR)/xilinx/cells_sim.v; } > $@
	@grep -q '^endmodule' $@ || { echo "could not extract DSP48E1 from $(YOSYS_DATDIR)/xilinx/cells_sim.v (is yosys-config on PATH?)"; exit 1; }

.PHONY: lint
lint: lint_top

lint_%: $(VENDOR_SIM)
	$(VERILATOR) --lint-only $(LINT_FLAGS) -sv $(TOP_SRCS) $(VENDOR_SIM) --top-module $*

TESTS := $(addprefix sim_,SBM16 DSP48Mult SDFCell TopLevel adcSpi magToBin ledDriver top) lint_top
TESTS_ALL := $(TESTS) sim_TopLevelArty sim_topArty formal_magToBin

define RUN_CHECKS
	@mkdir -p $(BUILD); fail=0; \
	for t in $(1); do \
		log=$(BUILD)/check_$$t.log; \
		if $(MAKE) --no-print-directory $$t > $$log 2>&1 && { case $$t in sim_*) grep -q PassedTB $$log && ! grep -q 'Failed with' $$log;; esac; }; then \
			echo "PASS  $$t"; \
		else \
			echo "FAIL  $$t  (full log: $$log)"; tail -n 8 $$log | sed 's/^/      /'; fail=1; \
		fi; \
	done; \
	exit $$fail
endef

.PHONY: test test_all check_tools
test: check_tools
	$(call RUN_CHECKS,$(TESTS))

test_all: check_tools
	$(call RUN_CHECKS,$(TESTS_ALL))

check_tools:
	@command -v $(VERILATOR) >/dev/null || { echo "verilator not found, need >= $(VERILATOR_MIN)"; exit 1; }
	@v=$$($(VERILATOR) --version | awk '{print $$2}'); \
	if [ "$$(printf '%s\n%s\n' $(VERILATOR_MIN) $$v | sort -V | head -n 1)" != "$(VERILATOR_MIN)" ]; then \
		echo "verilator $$v is too old, need >= $(VERILATOR_MIN) (WARN_FLAGS uses -Wno-PROCASSINIT)"; exit 1; \
	fi
	@command -v yosys-config >/dev/null || { echo "yosys-config not found, the SB_MAC16 and DSP48E1 sim models are extracted from yosys's share directory"; exit 1; }
	@command -v python3 >/dev/null || { echo "python3 not found, scripts/magGen.py writes the magToBin stimulus"; exit 1; }

.PHONY: yosys_synthesize yosys_sta next_pnrRep bitstream ship_bitstream program
yosys_synthesize: $(ICE40)/top.json

$(ICE40)/top.json: $(TOP_SRCS) $(BUILD)/twiddleRE.hex $(BUILD)/twiddleIM.hex | $(ICE40)
	cd $(BUILD) && yosys -l $(ICE40:$(BUILD)/%=%)/synth.log -p "read_verilog -sv $(addprefix ../,$(TOP_SRCS)); synth_ice40 -top top -json $(@:$(BUILD)/%=%)"

yosys_sta: $(BUILD)/twiddleRE.hex $(BUILD)/twiddleIM.hex
	cd $(BUILD) && yosys -p "read_verilog -sv $(addprefix ../,$(TOP_SRCS)); synth_ice40 -top top -abc9 -device u; sta"

next_pnrRep: $(ICE40)/top.asc

$(ICE40)/top.asc: $(ICE40)/top.json boards/ice40up5k/pins.pcf
	nextpnr-ice40 --up5k --package sg48 --json $< --pcf boards/ice40up5k/pins.pcf --asc $@ --freq 24 --report $(ICE40)/timing.json

bitstream: $(ICE40)/top.bin

$(ICE40)/top.bin: $(ICE40)/top.asc
	icepack $< $@

ship_bitstream: $(ICE40)/top.bin
	cp $< boards/ice40up5k/top.bin

program: $(ICE40)/top.bin
	iceprog $<

.PHONY: formal_magToBin
formal_magToBin: rtl/display/magToBin.sv formal/formal_magToBin.sv | $(FORMAL)
	yosys -q -p "logger -nowarn magSqTap; read_verilog -sv -formal rtl/display/magToBin.sv formal/formal_magToBin.sv; prep -top formal_magToBin; flatten; cutpoint w:dut.magSq; connect -set magSqTap dut.magSq; chformal -lower; async2sync; dffunmap; write_smt2 -wires $(FORMAL)/magToBin.smt2"
	yosys-smtbmc -s z3 -t 4 --dump-vcd $(FORMAL)/cex_magToBin.vcd $(FORMAL)/magToBin.smt2
	yosys-smtbmc -s z3 -i -t 4 $(FORMAL)/magToBin.smt2

ARTY_PART := xc7a100tcsg324-1
ARTY_PARAMS := -chparam N 1024 -chparam xilinx 1 -chparam internalCount 195
CHIPDB_DIR ?= boards/arty_a7/chipdb
ARTY_CHIPDB := $(CHIPDB_DIR)/$(ARTY_PART).bin
need = $(if $($(1)),,$(error $(1) is not set, see boards/arty_a7/openxc7_blink/README.md))

$(ARTY_CHIPDB):
	$(call need,NEXTPNR_DIR)
	mkdir -p $(@D)
	pypy3 $(NEXTPNR_DIR)/xilinx/python/bbaexport.py --device $(ARTY_PART) --bba $(@:.bin=.bba)
	bbasm -l $(@:.bin=.bba) $@

.PHONY: arty_synthesize arty_pnr arty_bitstream arty_program
arty_synthesize: $(ARTY)/top.json
arty_pnr: $(ARTY)/top.fasm
arty_bitstream: $(ARTY)/top.bit

$(ARTY)/top.json: $(TOP_SRCS) $(BUILD)/twiddleRE1024.hex $(BUILD)/twiddleIM1024.hex | $(ARTY)
	cd $(BUILD) && yosys -q -l $(ARTY:$(BUILD)/%=%)/synth.log -p "read_verilog -sv -defer -DARTY $(addprefix ../,$(TOP_SRCS)); hierarchy -top top $(ARTY_PARAMS); synth_xilinx -flatten -abc9 -nobram -arch xc7 -top top; write_json $(@:$(BUILD)/%=%)"

$(ARTY)/top.fasm: $(ARTY)/top.json boards/arty_a7/arty.xdc $(ARTY_CHIPDB)
	nextpnr-xilinx --chipdb $(ARTY_CHIPDB) --xdc boards/arty_a7/arty.xdc --json $< --fasm $@ --freq 25

arty_program: $(ARTY)/top.bit
	openFPGALoader -b arty_a7_100t $<

%.frames: %.fasm
	$(call need,DB_DIR)
	fasm2frames --part $(ARTY_PART) --db-root $(DB_DIR)/artix7 $< > $@.tmp
	mv $@.tmp $@

%.bit: %.frames
	$(call need,DB_DIR)
	xc7frames2bit --part_file $(DB_DIR)/artix7/$(ARTY_PART)/part.yaml --part_name $(ARTY_PART) --frm_file $< --output_file $@

.PHONY: led_test led_test_bitstream
led_test_bitstream: $(LEDTEST)/ledTest.bit

$(LEDTEST)/ledTest.xdc: boards/arty_a7/arty.xdc | $(LEDTEST)
	grep -E 'clk100|adcCs|adcSclk|rowOut|colOut' $< > $@

$(LEDTEST)/ledTest.json: boards/arty_a7/ledTest.sv | $(LEDTEST)
	yosys -q -l $(LEDTEST)/synth.log -p "read_verilog -sv $<; synth_xilinx -flatten -abc9 -nobram -arch xc7 -top ledTest; write_json $@"

$(LEDTEST)/ledTest.fasm: $(LEDTEST)/ledTest.json $(LEDTEST)/ledTest.xdc $(ARTY_CHIPDB)
	nextpnr-xilinx --chipdb $(ARTY_CHIPDB) --xdc $(LEDTEST)/ledTest.xdc --json $< --fasm $@ --freq 100

led_test: $(LEDTEST)/ledTest.bit
	openFPGALoader -b arty_a7_100t $<

.PHONY: adc_test adc_test_bitstream adc_raw adc_raw_bitstream
adc_test_bitstream: $(ADCTEST)/top.bit
adc_raw_bitstream: $(ADCRAW)/top.bit

$(ADCTEST)/top.json: $(TOP_SRCS) $(BUILD)/twiddleRE1024.hex $(BUILD)/twiddleIM1024.hex | $(ADCTEST)
	cd $(BUILD) && yosys -q -l $(ADCTEST:$(BUILD)/%=%)/synth.log -p "read_verilog -sv -defer -DARTY -DADC_TEST $(addprefix ../,$(TOP_SRCS)); hierarchy -top top $(ARTY_PARAMS); synth_xilinx -flatten -abc9 -nobram -arch xc7 -top top; write_json $(@:$(BUILD)/%=%)"

$(ADCTEST)/top.fasm: $(ADCTEST)/top.json boards/arty_a7/arty.xdc $(ARTY_CHIPDB)
	nextpnr-xilinx --chipdb $(ARTY_CHIPDB) --xdc boards/arty_a7/arty.xdc --json $< --fasm $@ --freq 25

adc_test: $(ADCTEST)/top.bit
	openFPGALoader -b arty_a7_100t $<

$(ADCRAW)/top.xdc: boards/arty_a7/arty.xdc | $(ADCRAW)
	cp $< $@
	echo "set_property PACKAGE_PIN D10 [get_ports {uartTx}]" >> $@
	echo "set_property IOSTANDARD LVCMOS33 [get_ports {uartTx}]" >> $@

$(ADCRAW)/top.json: $(TOP_SRCS) $(BUILD)/twiddleRE1024.hex $(BUILD)/twiddleIM1024.hex | $(ADCRAW)
	cd $(BUILD) && yosys -q -l $(ADCRAW:$(BUILD)/%=%)/synth.log -p "read_verilog -sv -defer -DARTY -DADC_RAW $(addprefix ../,$(TOP_SRCS)); hierarchy -top top $(ARTY_PARAMS); synth_xilinx -flatten -abc9 -nobram -arch xc7 -top top; write_json $(@:$(BUILD)/%=%)"

$(ADCRAW)/top.fasm: $(ADCRAW)/top.json $(ADCRAW)/top.xdc $(ARTY_CHIPDB)
	nextpnr-xilinx --chipdb $(ARTY_CHIPDB) --xdc $(ADCRAW)/top.xdc --json $< --fasm $@ --freq 25

adc_raw: $(ADCRAW)/top.bit
	openFPGALoader -b arty_a7_100t $<
	python3 scripts/adcRead.py

.PHONY: clean help
clean:
	rm -rf $(BUILD)

help:
	@echo "Everything is built under $(BUILD)/. Run make from the repo root."
	@echo
	@echo "Verification"
	@echo "  make test                  every unit sim, sim_top and lint_top, one PASS/FAIL line each (the regression)"
	@echo "  make test_all              test, plus the N=1024 Arty sims and formal_magToBin"
	@echo "  make sim_<unit>            build if needed, then always run; prints PassedTB or 'Failed with N errors'"
	@echo "                             units: $(SIMS)"
	@echo "  make waves_<unit>          sim_<unit>, then gtkwave $(BUILD)/waveform_<module>.vcd"
	@echo "  make lint_<module>         verilator lint with LINT_FLAGS, e.g. lint_top, lint_ledDriver"
	@echo "  make formal_magToBin       BMC and induction proof of the magToBin square root (yosys-smtbmc, z3)"
	@echo "  make check_tools           confirm verilator >= $(VERILATOR_MIN), yosys-config and python3"
	@echo
	@echo "iCE40UP5K"
	@echo "  make yosys_synthesize      $(ICE40)/top.json and synth.log"
	@echo "  make next_pnrRep           $(ICE40)/top.asc and timing.json at 24 MHz"
	@echo "  make bitstream             $(ICE40)/top.bin"
	@echo "  make program               iceprog $(ICE40)/top.bin"
	@echo "  make ship_bitstream        copy $(ICE40)/top.bin over the tracked boards/ice40up5k/top.bin"
	@echo "  iceprog boards/ice40up5k/top.bin flashes the shipped bitstream without building anything"
	@echo
	@echo "Arty A7-100T (openXC7, needs NEXTPNR_DIR and DB_DIR exported)"
	@echo "  make arty_bitstream        $(ARTY)/top.bit (N=1024)"
	@echo "  make arty_program          openFPGALoader to SRAM"
	@echo "  make led_test              build and flash boards/arty_a7/ledTest.sv"
	@echo "  make adc_test              build and flash with an internal test tone in place of the ADC (-DADC_TEST)"
	@echo "  make adc_raw               build and flash the raw SPI tap (-DADC_RAW, UART on D10), then run scripts/adcRead.py"
	@echo
	@echo "  make clean                 rm -rf $(BUILD)"
