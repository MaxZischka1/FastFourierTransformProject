MODULE=TopLevel
SRCS = $(MODULE).sv MUX2.sv SDFCell.sv dataAdder.sv DelayLine.sv SBM16.sv SDFCell0.sv Cell1BFU.sv DSP48Mult.sv
TOP_SRCS = top.sv adcSpi.sv fifo.sv magToBin.sv ledDriver.sv $(SRCS)
SB_MAC16_SIM = obj_dir_cells/SB_MAC16.v
DSP48E1_SIM = obj_dir_cells/DSP48E1.v
# UNDRIVEN: allow module outputs/signals that are not driven yet
WARN_FLAGS = -Wall -Wno-PROCASSINIT -Wno-UNDRIVEN -Wno-PINCONNECTEMPTY -Wno-UNUSEDSIGNAL -Wno-EOFNEWLINE

.PHONY:lint
lint: $(SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM)
	verilator --lint-only $(WARN_FLAGS) -sv $(SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM) --top-module TopLevel

$(SB_MAC16_SIM):
	mkdir -p obj_dir_cells
	{ for w in WIDTHEXPAND WIDTHTRUNC UNUSEDSIGNAL UNDRIVEN DECLFILENAME; do echo "/* verilator lint_off $$w */"; done; awk '/^module SB_MAC16/,/^endmodule/' $(shell yosys-config --datdir)/ice40/cells_sim.v; } > $(SB_MAC16_SIM)

$(DSP48E1_SIM):
	mkdir -p obj_dir_cells
	{ for w in WIDTHEXPAND WIDTHTRUNC UNUSEDSIGNAL UNDRIVEN DECLFILENAME GENUNNAMED UNUSEDPARAM PROCASSINIT COMBDLY LATCH CASEINCOMPLETE BLKSEQ MULTIDRIVEN UNOPTFLAT WIDTH ASCRANGE SELRANGE; do echo "/* verilator lint_off $$w */"; done; awk '/^module DSP48E1/,/^endmodule/' $(shell yosys-config --datdir)/xilinx/cells_sim.v; } > $(DSP48E1_SIM)

.PHONY: lint_adcSpi
lint_adcSpi: adcSpi.sv
	verilator --lint-only -Wall -Wno-EOFNEWLINE -Wno-DECLFILENAME -sv adcSpi.sv --top-module adcSpi

.PHONY: clean
clean:
	rm -rf .stamp.*;
	rm -rf ./obj_dir_TopLevel
	rm -rf ./obj_dir_bram
	rm -rf waveform_TopLevel.vcd
	rm -rf ./obj_dir_SBM16 ./obj_dir_cells waveform_SBM16.vcd
	rm -rf ./obj_dir_DSP48Mult waveform_DSP48Mult.vcd
	rm -rf ./obj_dir_formal ./obj_dir_ledTest
	rm -rf ./obj_dir_TopLevelArty ./obj_dir_topArty waveform_TopLevelArty.vcd
	rm -rf ./obj_dir_SDFCell waveform_SDFCell.vcd
	rm -rf ./obj_dir_top waveform_top.vcd
	rm -rf ./obj_dir_adcSpi
	rm -rf waveform_spi.vcd
	rm -rf ./obj_dir_magToBin
	rm -rf waveform_magToBin.vcd
	rm -rf ./obj_dir_LEDDr
	rm -rf waveform_LEDDr.vcd
	rm -f fftOutRE.hex fftOutIM.hex
	rm -rf waveform_bram.vcd
	rm -f topArty.json topArty.fasm topArty.frames topArty.bit synthArty.log
	rm -f twiddleRE1024.hex twiddleIM1024.hex
	rm -f top.json top.asc top.bin synth.log pnr.log pnr.json report.json timing.json


waves_bram: waveform_bram.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_bram.vcd

sim_bram: waveform_bram.vcd

waveform_bram.vcd: ./obj_dir_bram/VBRAM
	@./obj_dir_bram/VBRAM

./obj_dir_bram/VBRAM: .stamp.verilate_bram
	@make -C obj_dir_bram -f VBRAM.mk VBRAM

.stamp.verilate_bram: BRAM.sv tb_BRAM.cpp
	verilator $(WARN_FLAGS) --trace -cc BRAM.sv --top-module BRAM --exe tb_BRAM.cpp verilatorTB.cpp --Mdir obj_dir_bram -CFLAGS "-std=c++17"
	@touch .stamp.verilate_bram

waves_SBM16: waveform_SBM16.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_SBM16.vcd

sim_SBM16: waveform_SBM16.vcd

waveform_SBM16.vcd: ./obj_dir_SBM16/VSBM16
	@./obj_dir_SBM16/VSBM16

./obj_dir_SBM16/VSBM16: .stamp.verilate_SBM16
	@make -C obj_dir_SBM16 -f VSBM16.mk VSBM16

.stamp.verilate_SBM16: SBM16.sv tb_SBM16.cpp $(SB_MAC16_SIM)
	verilator $(WARN_FLAGS) --trace -cc SBM16.sv $(SB_MAC16_SIM) -GlogN=4 -GlogSize=4 --top-module SBM16 --exe tb_SBM16.cpp verilatorTB.cpp --Mdir obj_dir_SBM16 -CFLAGS "-DVERILATOR -std=c++17"
	@touch .stamp.verilate_SBM16

waves_SDFCell: waveform_SDFCell.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_SDFCell.vcd

sim_SDFCell: waveform_SDFCell.vcd

waveform_SDFCell.vcd: ./obj_dir_SDFCell/VSDFCell
	@./obj_dir_SDFCell/VSDFCell

./obj_dir_SDFCell/VSDFCell: .stamp.verilate_SDFCell
	@make -C obj_dir_SDFCell -f VSDFCell.mk VSDFCell

.stamp.verilate_SDFCell: $(SRCS) tb_SDFCell.cpp $(SB_MAC16_SIM) $(DSP48E1_SIM)
	verilator $(WARN_FLAGS) -Wno-UNUSED --trace -cc $(SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM) --top-module SDFCell --exe tb_SDFCell.cpp verilatorTB.cpp --Mdir obj_dir_SDFCell -CFLAGS "-DVERILATOR -std=c++17"
	@touch .stamp.verilate_SDFCell

waves_TopLevel: waveform_TopLevel.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_TopLevel.vcd

sim_TopLevel: waveform_TopLevel.vcd

waveform_TopLevel.vcd: ./obj_dir_TopLevel/VTopLevel
	@./obj_dir_TopLevel/VTopLevel

./obj_dir_TopLevel/VTopLevel: .stamp.verilate_TopLevel
	@make -C obj_dir_TopLevel -f VTopLevel.mk VTopLevel

.stamp.verilate_TopLevel: $(SRCS) tb_TopLevel.cpp $(SB_MAC16_SIM) $(DSP48E1_SIM)
	verilator $(WARN_FLAGS) -Wno-UNUSED --trace -cc $(SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM) --top-module TopLevel --exe tb_TopLevel.cpp verilatorTB.cpp --Mdir obj_dir_TopLevel -CFLAGS "-DVERILATOR -DFFTN=16 -std=c++17"
	@touch .stamp.verilate_TopLevel

waves_magToBin: waveform_magToBin.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_magToBin.vcd

sim_magToBin: waveform_magToBin.vcd

waveform_magToBin.vcd: ./obj_dir_magToBin/VmagToBin fftOutRE.hex fftOutIM.hex
	@./obj_dir_magToBin/VmagToBin

./obj_dir_magToBin/VmagToBin: .stamp.verilate_magToBin
	@make -C obj_dir_magToBin -f VmagToBin.mk VmagToBin

.stamp.verilate_magToBin: magToBin.sv tb_magToBin.cpp
	verilator $(WARN_FLAGS) -Wno-UNUSED --trace -cc magToBin.sv --top-module magToBin --exe tb_magToBin.cpp verilatorTB.cpp --Mdir obj_dir_magToBin -CFLAGS "-DVERILATOR -std=c++17"
	@touch .stamp.verilate_magToBin

fftOutRE.hex: magGen.py inputsRE.hex inputsIM.hex twiddleRE.hex twiddleIM.hex
	python3 magGen.py

fftOutIM.hex: fftOutRE.hex

.PHONY: lint_magToBin
lint_magToBin: magToBin.sv
	verilator --lint-only $(WARN_FLAGS) -sv magToBin.sv --top-module magToBin

waves_LEDDr: waveform_LEDDr.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_LEDDr.vcd

sim_LEDDr: waveform_LEDDr.vcd

waveform_LEDDr.vcd: ./obj_dir_LEDDr/VledDriver
	@./obj_dir_LEDDr/VledDriver

./obj_dir_LEDDr/VledDriver: .stamp.verilate_LEDDr
	@make -C obj_dir_LEDDr -f VledDriver.mk VledDriver

.stamp.verilate_LEDDr: ledDriver.sv tb_ledDriver.cpp
	verilator $(WARN_FLAGS) -Wno-UNUSED --trace -cc ledDriver.sv -GreadDivCount=8 -GdecayDiv=40 -GpeakDiv=300 -GpeakHold=3 --top-module ledDriver --exe tb_ledDriver.cpp verilatorTB.cpp --Mdir obj_dir_LEDDr -CFLAGS "-DVERILATOR -std=c++17"
	@touch .stamp.verilate_LEDDr

.PHONY: lint_LEDDr
lint_LEDDr: ledDriver.sv
	verilator --lint-only $(WARN_FLAGS) -sv ledDriver.sv --top-module ledDriver

waves_adcSpi: waveform_spi.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_spi.vcd

sim_adcSpi: waveform_spi.vcd

waveform_spi.vcd: ./obj_dir_adcSpi/VadcSpi
	@./obj_dir_adcSpi/VadcSpi

./obj_dir_adcSpi/VadcSpi: .stamp.verilate_adcSpi
	@make -C obj_dir_adcSpi -f VadcSpi.mk VadcSpi

waves_top: waveform_top.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_top.vcd

sim_top: waveform_top.vcd

waveform_top.vcd: ./obj_dir_top/Vtop
	@./obj_dir_top/Vtop

./obj_dir_top/Vtop: .stamp.verilate_top
	@make -C obj_dir_top -f Vtop.mk Vtop

.stamp.verilate_top: $(TOP_SRCS) tb_top.cpp $(SB_MAC16_SIM) $(DSP48E1_SIM)
	verilator $(WARN_FLAGS) -Wno-UNUSED -Wno-DECLFILENAME -Wno-CASEINCOMPLETE --trace -cc $(TOP_SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM) -GreadDivCount=64 -GdecayDiv=2 -GpeakDiv=2 -GpeakHold=0 --top-module top --exe tb_top.cpp verilatorTB.cpp --Mdir obj_dir_top -CFLAGS "-DVERILATOR -DFFTN=16 -std=c++17"
	@touch .stamp.verilate_top

.stamp.verilate_adcSpi: adcSpi.sv tb_adcSpi.cpp
	verilator $(WARN_FLAGS) -Wno-UNUSED -Wno-DECLFILENAME --trace -cc adcSpi.sv --top-module adcSpi --exe tb_adcSpi.cpp verilatorTB.cpp --Mdir obj_dir_adcSpi -CFLAGS "-DVERILATOR -std=c++17"
	@touch .stamp.verilate_adcSpi

yosys_sta:
	yosys -p "read_verilog -sv $(TOP_SRCS); synth_ice40 -top top -abc9 -device u; sta"
yosys_synthesize: top.json

top.json: $(TOP_SRCS)
	yosys -l synth.log -p "read_verilog -sv $(TOP_SRCS); synth_ice40 -top top -json top.json"

next_pnrRep: top.asc

top.asc: top.json pins.pcf
	nextpnr-ice40 --up5k --package sg48 --json top.json --pcf pins.pcf --asc top.asc --freq 24 --report timing.json

bitstream: top.bin

top.bin: top.asc
	icepack top.asc top.bin

.PHONY: program
program: top.bin
	iceprog top.bin

.PHONY: lint_top
lint_top: $(TOP_SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM)
	verilator --lint-only $(WARN_FLAGS) -Wno-DECLFILENAME -Wno-CASEINCOMPLETE -sv $(TOP_SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM) --top-module top

waves_DSP48Mult: waveform_DSP48Mult.vcd
	@echo
	@echo "## WAVES ##"
	gtkwave waveform_DSP48Mult.vcd

sim_DSP48Mult: waveform_DSP48Mult.vcd

waveform_DSP48Mult.vcd: ./obj_dir_DSP48Mult/VDSP48Mult
	@./obj_dir_DSP48Mult/VDSP48Mult

./obj_dir_DSP48Mult/VDSP48Mult: .stamp.verilate_DSP48Mult
	@make -C obj_dir_DSP48Mult -f VDSP48Mult.mk VDSP48Mult

.stamp.verilate_DSP48Mult: DSP48Mult.sv tb_DSP48Mult.cpp $(DSP48E1_SIM)
	verilator $(WARN_FLAGS) --trace -cc DSP48Mult.sv $(DSP48E1_SIM) -GlogN=4 -GlogSize=4 --top-module DSP48Mult --exe tb_DSP48Mult.cpp verilatorTB.cpp --Mdir obj_dir_DSP48Mult -CFLAGS "-DVERILATOR -std=c++17"
	@touch .stamp.verilate_DSP48Mult

twiddleRE1024.hex: twiddleGen.py
	python3 twiddleGen.py 1024

twiddleIM1024.hex: twiddleRE1024.hex

ARTY_FLAGS = -GN=1024 -Gxilinx=1

.PHONY: sim_TopLevelArty sim_topArty
sim_TopLevelArty: ./obj_dir_TopLevelArty/VTopLevel twiddleRE1024.hex
	@./obj_dir_TopLevelArty/VTopLevel

./obj_dir_TopLevelArty/VTopLevel: $(SRCS) tb_TopLevel.cpp $(SB_MAC16_SIM) $(DSP48E1_SIM)
	verilator $(WARN_FLAGS) -Wno-UNUSED --trace -cc $(SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM) $(ARTY_FLAGS) --top-module TopLevel --exe tb_TopLevel.cpp verilatorTB.cpp --Mdir obj_dir_TopLevelArty -CFLAGS "-DVERILATOR -DFFTN=1024 -std=c++17"
	@make -C obj_dir_TopLevelArty -f VTopLevel.mk VTopLevel

sim_topArty: ./obj_dir_topArty/Vtop twiddleRE1024.hex
	@./obj_dir_topArty/Vtop +notrace
	@./obj_dir_topArty/Vtop +notrace +boost

./obj_dir_topArty/Vtop: $(TOP_SRCS) tb_top.cpp $(SB_MAC16_SIM) $(DSP48E1_SIM)
	verilator $(WARN_FLAGS) -Wno-UNUSED -Wno-DECLFILENAME -Wno-CASEINCOMPLETE --trace -cc $(TOP_SRCS) $(SB_MAC16_SIM) $(DSP48E1_SIM) -GreadDivCount=64 -GdecayDiv=2 -GpeakDiv=2 -GpeakHold=0 $(ARTY_FLAGS) -GinternalCount=195 --top-module top --exe tb_top.cpp verilatorTB.cpp --Mdir obj_dir_topArty -CFLAGS "-DVERILATOR -DFFTN=1024 -std=c++17 -O2"
	@make -C obj_dir_topArty -f Vtop.mk Vtop

.PHONY: formal_magToBin
formal_magToBin: magToBin.sv formal_magToBin.sv
	mkdir -p obj_dir_formal
	yosys -q -p "read_verilog -sv -formal magToBin.sv formal_magToBin.sv; prep -top formal_magToBin; flatten; cutpoint w:dut.magSq; connect -set magSqTap dut.magSq; chformal -lower; async2sync; dffunmap; write_smt2 -wires obj_dir_formal/magToBin.smt2" 2>/dev/null
	yosys-smtbmc -s z3 -t 4 --dump-vcd obj_dir_formal/cex_magToBin.vcd obj_dir_formal/magToBin.smt2
	yosys-smtbmc -s z3 -i -t 4 obj_dir_formal/magToBin.smt2

ARTY_PART = xc7a100tcsg324-1
ARTY_CHIPDB = OpenXC7_BlinkTest/chipdb/$(ARTY_PART).bin

$(ARTY_CHIPDB):
	mkdir -p $(@D)
	pypy3 $(NEXTPNR_DIR)/xilinx/python/bbaexport.py --device $(ARTY_PART) --bba $(@:.bin=.bba)
	bbasm -l $(@:.bin=.bba) $@

.PHONY: arty_synthesize arty_pnr arty_bitstream arty_program
arty_synthesize: topArty.json
arty_pnr: topArty.fasm
arty_bitstream: topArty.bit

topArty.json: $(TOP_SRCS) twiddleRE1024.hex
	yosys -q -l synthArty.log -p "read_verilog -sv -defer -DARTY $(TOP_SRCS); hierarchy -top top -chparam N 1024 -chparam xilinx 1 -chparam internalCount 195; synth_xilinx -flatten -abc9 -nobram -arch xc7 -top top; write_json $@"

topArty.fasm: topArty.json arty.xdc $(ARTY_CHIPDB)
	nextpnr-xilinx --chipdb $(ARTY_CHIPDB) --xdc arty.xdc --json topArty.json --fasm $@ --freq 25

topArty.frames: topArty.fasm
	fasm2frames --part $(ARTY_PART) --db-root $(DB_DIR)/artix7 $< > $@.tmp
	mv $@.tmp $@

topArty.bit: topArty.frames
	xc7frames2bit --part_file $(DB_DIR)/artix7/$(ARTY_PART)/part.yaml --part_name $(ARTY_PART) --frm_file $< --output_file $@

arty_program: topArty.bit
	openFPGALoader -b arty_a7_100t $<

LED_TEST_DIR = obj_dir_ledTest

.PHONY: led_test led_test_bitstream
led_test_bitstream: $(LED_TEST_DIR)/ledTest.bit

$(LED_TEST_DIR)/ledTest.xdc: arty.xdc
	mkdir -p $(@D)
	grep -E 'clk100|adcCs|adcSclk|rowOut|colOut' $< > $@

$(LED_TEST_DIR)/ledTest.json: ledTest.sv
	mkdir -p $(@D)
	yosys -q -l $(LED_TEST_DIR)/synth.log -p "read_verilog -sv $<; synth_xilinx -flatten -abc9 -nobram -arch xc7 -top ledTest; write_json $@"

$(LED_TEST_DIR)/ledTest.fasm: $(LED_TEST_DIR)/ledTest.json $(LED_TEST_DIR)/ledTest.xdc $(ARTY_CHIPDB)
	nextpnr-xilinx --chipdb $(ARTY_CHIPDB) --xdc $(LED_TEST_DIR)/ledTest.xdc --json $< --fasm $@ --freq 100

$(LED_TEST_DIR)/ledTest.frames: $(LED_TEST_DIR)/ledTest.fasm
	fasm2frames --part $(ARTY_PART) --db-root $(DB_DIR)/artix7 $< > $@.tmp
	mv $@.tmp $@

$(LED_TEST_DIR)/ledTest.bit: $(LED_TEST_DIR)/ledTest.frames
	xc7frames2bit --part_file $(DB_DIR)/artix7/$(ARTY_PART)/part.yaml --part_name $(ARTY_PART) --frm_file $< --output_file $@

led_test: $(LED_TEST_DIR)/ledTest.bit
	openFPGALoader -b arty_a7_100t $<
