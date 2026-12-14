# Design and repository review

Review of `main` at `894f275`, December 2026. Each finding names the file, says why it matters, and points to the evidence. Where the evidence is an experiment, the result is quoted. Items marked **Fixed** were fixed by the reorganization that added this file. Everything else is open, and the backlog at the end lists it in priority order.

Tools used for the evidence: Verilator 5.040, Yosys 0.71, nextpnr-ice40 0.11.1. The Arty place-and-route and bitstream flow (nextpnr-xilinx, prjxray) was not run.

## Verdict

The FFT core is solid work. The SDF pipeline is bit-exact against its model, `SBM16` passes a 15,011-vector random scoreboard against the real `SB_MAC16` model, the `magToBin` square root has a formal proof, and the SRL-friendly `DelayLine` cuts the N=1024 flip-flop count by 10x. The iCE40 build closes timing at 24 MHz with 19% margin.

The weak points are around the core:

1. **The verification flow could report success for a failing testbench.** This was the most serious problem, and it is fixed.
2. **The display does not show what the README claims.** On the iCE40, a full-scale tone lights at most 6 of 8 LEDs. A tone between two bins lights 4 to 6 LEDs in every column. The Nyquist column reads 6 dB hot.
3. **The testbenches check that the RTL does what the RTL does.** Every golden model is a line-by-line copy of the RTL arithmetic, written three times in two languages. The full-chain test only ever lights two columns.
4. **The `N` and `xilinx` parameters suggest a portability that does not exist on the iCE40.**

## P0. The verification flow could lie (all fixed)

### 0.1 A failing sim passed on the next `make` (Fixed)

`sim_<unit>` depended on `waveform_<unit>.vcd`. A failing TB still writes its VCD, and the old Makefile had no `.DELETE_ON_ERROR`, so the next `make sim_<unit>` saw an up-to-date VCD and exited 0.

```
$ make sim_magToBin        # TB deliberately broken
Failed with 3 errors
make: *** [Makefile:126: waveform_magToBin.vcd] Error 1
$ make sim_magToBin
make: Nothing to be done for 'sim_magToBin'.     # exit 0
```

The same caching meant a passing sim printed nothing when re-run, so neither a person nor an agent could re-read `PassedTB`. `sim_<unit>` is now phony and always runs the binary. Builds are cached on the binary, not on the waveform.

### 0.2 "Failed with 0 errors" exited 0 (Fixed)

`finish()` in `sim/verilatorTB.h` printed "Failed" when `tb_called` was false, but it chose the exit code from `error_count` alone. A DUT that never produced output therefore passed under `make`:

```
$ make sim_adcSpi          # startTrans held low, so validO never rises
validO never asserted *ERROR*
Failed with 0 errors       # make exit 0
```

`tb_adcSpi`, `tb_magToBin` and `tb_ledDriver` print "never asserted *ERROR*" without counting it as an error, so they relied on this path. Now the exit code follows the printed verdict.

### 0.3 Changing a `-G` override or the TB harness did not rebuild (Fixed)

The `.stamp.verilate_<unit>` files depended on the RTL and TB sources, but not on the Makefile (where every `-G` sim override lives) or on `verilatorTB.{h,cpp}`. If you changed `-GreadDivCount` and re-ran, you got the old binary. Sim binaries now depend on the Makefile and the harness.

### 0.4 A failed model extraction stayed broken (Fixed)

If `yosys-config` was missing, the `SB_MAC16.v` rule's redirect still created the file, truncated. Every later `make` treated it as up to date and failed somewhere unrelated. Now `.DELETE_ON_ERROR` is set and the rule checks that the extracted file contains a complete module.

### 0.5 Minimum tool versions were undocumented (Fixed)

- `-Wno-PROCASSINIT` exists only from **Verilator 5.038** (July 2025). Ubuntu 24.04 ships 5.020, so every target fails with `Unknown warning specified`.
- **Yosys 0.33** (Ubuntu 24.04) cannot parse `magToBin.sv`: `Failed to resolve identifier \sqrtStep$func$magToBin`, because a function returns a packed struct. Yosys 0.71 works.

`make check_tools`, which `make test` runs first, now names the problem, and `AGENTS.md` lists the versions.

## P1. Design problems in the RTL (open)

### 1.1 The iCE40 build cannot reach the top two LEDs, and the Nyquist column reads hot

`top.sv` ties `boost` to 0 on the iCE40. Without boost, a 12-bit sample sits right-justified in a 16-bit word. Four stages of unconditional `>>1` then turn a full-scale on-bin tone into |X| = 1023, `magToBin` reports 63, and `ledDriver` shows 6 LEDs. I measured this with the bit-exact model (`magGen.py` arithmetic, `tb_top.cpp` gain chain), taking the best of three phases:

| Input | Boost | LEDs, columns 1..8 |
|---|---|---|
| 0 dBFS tone | off (iCE40) | 6 6 6 6 6 6 6 **7** |
| −6 dBFS | off | 5 5 5 6 6 6 5 **7** |
| −36 dBFS | off | 0 1 1 1 1 1 1 **2** |
| 0 dBFS | on (Arty SW3) | 8 8 8 8 8 8 8 8 |
| −6 dBFS | on | 8 8 8 8 8 8 8 8 |

Without boost, the useful range is LEDs 1 to 6, covering about −36 to 0 dBFS. With boost, everything above about −12 dBFS clips. Column 8 is bin N/2, the Nyquist bin. A real signal does not split its energy there with a mirror image, so the column reads one LED (6 dB) hot. Its value also depends on the tone's phase, and it sits in the anti-alias filter's stopband.

Fix: left-justify the sample (the `boost` shift) on both boards, and re-centre the dB-to-LED mapping in `ledDriver`. Then drop column 8 or halve its energy.

### 1.2 One tone lights the whole display (no window)

With a rectangular window and N=16, a 0 dBFS tone halfway between bins leaks into every column:

```
tone at 2.0 bins (1003 Hz): [0, 6, 0, 0, 0, 0, 0, 0]
tone at 2.5 bins (1253 Hz): [5, 6, 6, 5, 4, 4, 4, 4]
tone at 3.25 bins (1629 Hz): [4, 4, 6, 5, 4, 4, 3, 3]
```

A Hann window is already written, but it is commented out in `rtl/top.sv:55-96`. Either finish it (it needs a multiplier, and the UP5K has no DSPs left) or document that the display is only meaningful at N >= 512. On the iCE40, the spare `SB_RAM40_4K` blocks could hold a window table.

### 1.3 Square, then square root, then square again (and this is the critical path)

`magToBin` computes `re² + im²` exactly, runs a two-stage integer square root down to 7 bits, and outputs |X|/16. Then `ledDriver` immediately squares the result (`magIn * magIn`) to accumulate energy. All 8 DSPs are used by `SBM16`, so that 8x8 multiply is built from LUTs, and it feeds an 18-bit accumulator in the same cycle. It is the iCE40 critical path:

```
Max frequency for clock 'clk': 28.58 MHz (PASS at 24.00 MHz)
Source leds.magIn_SB_DFFSS_Q_6_DFFLC.O -> ... SB_CARRY chain ... (ledDriver energy accumulate)
```

Passing `magSq >> 8` straight to `ledDriver` would remove the square root, the LUT multiplier and the critical path. It would also make the formal proof of the square root unnecessary. The rounding differs slightly, so `tb_top`'s `OutputToBin` would change with it.

### 1.4 `N` is not portable on the iCE40, and nothing says so

- `SBM16` always loads `twiddleRE.hex`, the 16-point table. `DSP48Mult` picks `twiddleRE<N>.hex`. At N=32, the same FFT test fails with SBM16 and passes with DSP48Mult:

  ```
  N=32 xilinx=0 (SBM16):     Failed with 56 errors
  N=32 xilinx=1 (DSP48Mult): PassedTB
  ```

  Verilator gives no warning.
- N=32 would need 3 `SBM16` stages × 4 = 12 DSPs. The UP5K has 8, and N=16 already uses all 8 (`ICESTORM_DSP: 8/8 100%`).

Fix: make it a compile-time error (`if (!xilinx && N != 16) $error(...)` in `TopLevel`), and give SBM16 the same file-name logic as DSP48Mult.

### 1.5 Frame position comes from counting `valid` since reset

Every SDF counter, both twiddle counters, `Cell1BFU`'s `EvOdd` and `ledDriver`'s `writeCounter` all derive "where am I in the frame" by counting `valid` pulses since reset. One extra or missing `valid` misaligns all of them, permanently, until the next reset. Nothing marks a frame, and nothing checks the alignment. `AGENTS.md` documents the invariant, but the hardware does not enforce it. A `first`/`last` sideband (AXI-Stream `tlast`) that resets the counters would make the design self-healing. At minimum, add a sim assertion that `validOut` bursts are exactly N long.

### 1.6 `top.sv` is three different designs

`` `ifdef ARTY `` / `` `elsif VERILATOR `` / default (iCE40) select different port lists, a different clock source and a different `boost`. So the simulated `top` is neither board's top: `SB_HFOSC` and the Arty clock divider are never simulated. Split it into a portable core with a `clk` port (everything from the synchronizers down) and one thin wrapper per board under `boards/<board>/`.

### 1.7 The Arty clock comes from a fabric ripple divider

`clkDiv[1]` drives a `BUFG`. That is a logic-generated clock. The timing tools see no relationship between it and `clk100`, and it adds skew. Use an `MMCME2_BASE`/`PLLE2_BASE` to make 25 MHz, or run at 100 MHz with a 1-in-4 clock enable.

### 1.8 `adcSpi` drops samples silently

If the MCP3201 null bit is not 0, the FSM returns to `Idle` and the sample is lost. The FIFO waits for one more conversion, so that FFT frame is no longer uniformly sampled, and nothing counts or flags it. `adcData` also goes straight from the pin into the FSM with no synchronizer. That is safe today only because the data is sampled half an sclk period after it changes. Say so in the code, or add the 2FF.

### 1.9 Smaller RTL issues

- `boost` is synchronized but not latched at a frame boundary, so one frame can mix two gains.
- The iCE40 `SB_HFOSC` is an on-die oscillator, not a crystal. Its tolerance is on the order of ±10%, so the "500 Hz bins" are nominal.
- SDFCell's output delay depth (1 for `Cell1BFU`, 2 for `SBM16`/`DSP48Mult`) must equal the multiplier latency, and no `localparam` or assertion ties them together.
- No parameter is checked at elaboration: N a power of 2 and >= 16 (`ledDriver` assumes 8 columns), `fifo` depth a power of two (a comment only), `peakHold < 16` (`4'(peakHold)` truncates silently), and `decayDiv`/`peakDiv`/`readDivCount >= 2` (`$clog2(1)` makes a zero-width counter).
- `Cell1BFU` computes `-interOddRE1`, which wraps at −32768. It is unreachable with today's input scaling. The TB copies the wrap with an `int16_t` cast, so it would never catch it (see 2.1).
- The two twiddle tables use different scalings. The tracked N=16 tables are `round(32768·W^k)` clipped to `[−32768, 32767]`, so −1.0 is `0x8000`. `scripts/twiddleGen.py`, which makes the N=1024 tables, uses `round(32767·W^k)` clipped to ±32767, and its own comment ("scale by 2^15") describes the tracked tables rather than its code. The script therefore cannot reproduce the tracked files: 9 of the 16 entries differ by 1 LSB. With `0x8000`, −1.0 × −32768 wraps in the `[30:15]` slice. Like the `Cell1BFU` wrap, that is unreachable with today's input scaling.
- The data width (16) is hard-coded throughout the FFT, and every `SBM16` stage holds its own copy of the full N/2 twiddle ROM.

## P2. Verification (open, except where marked)

### 2.1 The golden models are copies of the RTL, written three times

`tb_TopLevel.cpp::generateRef`, `tb_top.cpp::ValToOutput` and `scripts/magGen.py::fft` are the same bit-exact radix-2 algorithm, in two languages. They are also transcriptions of the RTL arithmetic, not independent references: same `>>1` truncation, same Q1.15 slice, same `-j` wrap. An arithmetic bug copied into the model passes. The ROMs are not checked either: every model reads the twiddle file it is given, so with `twiddleGen.py`'s N=16 tables swapped in for the tracked ones (9 entries off by 1 LSB, see 1.9), `make test` still passed all 9 checks. Keep one bit-exact model (a shared C++ header, which `magGen.py` can call or mirror), and add one independent check: compare against a floating-point FFT with an SNR or tolerance bound, which would catch scaling and overflow bugs the bit-exact model inherits.

### 2.2 Coverage is thin where it matters

- `tb_TopLevel`: one frame of one fixed vector (a full-scale complex tone) at N=16. Random data is used only at N=1024. No back-to-back frames, and no reset mid-frame.
- `tb_SDFCell`: hard-wired to `size=8` with 28-element literal arrays.
- `tb_top` (the "main regression"): two frames. Frame 1 lights only column 2 (5 LEDs), frame 2 only column 5 (4 LEDs). LEDs 6 to 8, several columns at once, saturation and `boost` are never exercised end to end.
- `ledDriver`'s dynamic model is the best-covered block. Use it as the template.

### 2.3 Testbench structure

About 2,000 lines of UVM-style C++ in which most lines are ceremony:

- One heap-allocated transaction per clock. `tb_top` queues about 108 k `TopTxIn` objects up front for N=16, and about 6.4 M for `topArty`.
- `TLTxDrive`, `ADCDrive` and `SDFTxDrive` each hold a `new Tx()` member that is never used or freed.
- `check()` in `verilatorTB.cpp` is never called.
- `formatIns()` runs twice in `tb_TopLevel` and `tb_SDFCell`.
- `main_time`, `error_count` and `tb_called` are globals, and each TB must define `tb_called` or it fails to link.

### 2.4 Constants duplicated between the Makefile and the TBs

`tb_top` hard-codes `readDivCount = 64` to match `-GreadDivCount=64`. `tb_ledDriver` hard-codes `decayDiv/peakDiv/peakHold`. `tb_top` picks the SPI period with `FFTN == 16 ? 187 : 195`, inferring the board from the FFT size. Pass these with `-D` from the same Make variable that sets `-G`, so there is one source of truth.

### 2.5 Two sims wrote the same waveform (Fixed)

`sim_TopLevel` and `sim_TopLevelArty` both wrote `waveform_TopLevel.vcd`, so the N=1024 run silently replaced the N=16 trace. `sim_TopLevelArty` now runs with `+notrace`.

### 2.6 The lint waivers are global

`WARN_FLAGS` waives five warning classes for every file. Today they hide 46 warnings, all benign: 40 `PINCONNECTEMPTY` on DSP primitive outputs, 5 intentionally dropped bits, and 1 `PROCASSINIT` from `rtl/top.sv:32`, the reset synchronizer's power-up value. `-Wno-UNDRIVEN` ("not driven yet") hides nothing and is stale. Because the waivers are global, a real unused or undriven signal in new code is accepted silently. Move them to targeted `/* verilator lint_off */` lines.

### 2.7 No CI

Nothing runs `make test` on a push. A GitHub Actions job would need a Verilator >= 5.038 (the apt package is too old; use the `verilator/verilator` image or OSS CAD Suite) and `yosys-config` for the vendor models.

## P3. Code hygiene (open; comments in the verified core were left alone per AGENTS.md)

- **Wrong comments.**
  - The `SDFCell.sv` header describes `SDFCell0` ("final stage making N=2").
  - `SDFCell.sv:38` says `//This should be implemented in top level`.
  - `SBM16.sv` has "CHECK THIS CHANGEEDDEDE" twice and "**IMPORTANT**Before synthesizing analyize clock cycles", and its first line is a formula the module does not compute.
  - `SDFCell0.sv:1` says "RULE 1. All system that have valid Out passed from valid Real".
- **Dead code.**
  - A 40-line commented-out window in `top.sv`.
  - The `en` port, tied to 1 on every `DelayLine`, `SBM16` and `Cell1BFU`.
  - `SDFCell0`'s `muxOutValid`, a mux whose two inputs are both `validSR`, and its unused `adderValidOut`.
  - `SDFCell0`'s `size` parameter, which only works at 2.
  - The old Makefile had `sim_bram` targets for a `BRAM.sv` that does not exist (removed).
- **Names that mislead.**
  - `TopLevel` is the FFT, while `top` is the board.
  - `fifo` is a frame burst buffer, not a FIFO.
  - `Cell1BFU` is a `-j` rotator.
  - `dataAdder`'s `dataOutEv/Odd` are a sum and a difference.
- **Mixed conventions.**
  - Port casing: `magToBin` has `FFTOutRE`, `MagOut`; `adcSpi` has `next_state`.
  - `fifo` uses an active-high `clr` and a `clock` port, while everything else uses active-low `reset` and `clk`.
- **Inconsistent target names.** The old target names (`sim_LEDDr`, `waveform_spi.vcd`) didn't match the modules. Now every target and waveform is named after its module, and `sim_LEDDr` remains as an alias. (Fixed)

## P4. Repository and documentation (fixed unless noted)

- **Flat root.** 41 files mixed RTL, TBs, generators, constraints, test vectors and a bitstream. Now: `rtl/`, `sim/`, `scripts/`, `formal/`, `boards/`, `docs/`, plus `build/` for everything generated.
- **`make clean` deleted the tracked `top.bin`.** Builds now go to `build/ice40/top.bin`. The shipped file is `boards/ice40up5k/top.bin`, and only `make ship_bitstream` writes it.
- **The shipped `top.bin` can't be reproduced** (open). Nothing records which tool versions built it. A rebuild with Yosys 0.71 and nextpnr 0.11.1 differs. Record the versions next to it when you ship.
- **Synthesis depends on the file paths Yosys reads the sources by.** Byte-identical sources read as `top.sv` or as `/abs/path/top.sv` give 3156 or 3123 LUTs on the Arty: abc9 packs differently, while the flip-flop, DSP, SRL, CARRY4 and RAM counts are unchanged. The Makefile now runs Yosys from `build/` with `../rtl/...` paths, so the netlist does not depend on where the repo is cloned. Two clones at different paths produced byte-identical iCE40 and Arty netlists and the same iCE40 bitstream. Don't build a bitstream you mean to ship outside `make`. (Fixed)
- **Blanket `.gitignore` rules.** `*.json` and `*.hex` silently ignored any new config or vector file, such as a `twiddleRE32.hex` or a `.claude/settings.json`. Now only `build/` and the chipdb are ignored.
- **The Arty flow wrote into the demo folder.** It built its chipdb inside `OpenXC7_BlinkTest/`, and used `NEXTPNR_DIR`/`DB_DIR` without checking them. An unset variable produced commands like `pypy3 /xilinx/python/bbaexport.py`. Now the chipdb is `boards/arty_a7/chipdb/` (`CHIPDB_DIR`), and a missing variable is a clear error.
- **The formal target hid errors.** It sent Yosys's stderr to `/dev/null`, so a failing read printed nothing.
- **The README was a status log.** It was a running diary with stale lines ("waiting on the adc from digikey", "adjust the critical path in mag2Bin"; the critical path is now in `ledDriver`). It has been rewritten.

## What is good

- Bit-exact, self-checking scoreboards, including the random `SBM16` and `DSP48Mult` tests through the vendor DSP models.
- A formal BMC and induction proof of the `magToBin` root.
- `DelayLine` data registers without reset, which map to SRLs: 28,415 → 2,841 flip-flops at N=1024.
- One codebase targets two vendors, and both pass in simulation.
- `AGENTS.md` writes down invariants (contiguous `valid`, DSP-only `SBM16`, CWD-relative ROMs) that most projects leave for people to discover.

## Backlog (highest value first)

- [ ] 1.4: `$error` on `!xilinx && N != 16`, and per-N twiddle files in `SBM16`, all made by one script with one scaling (1.9).
- [ ] 2.1 and 2.2: one shared bit-exact model; a floating-point FFT check with a tolerance; a multi-frame random full-chain test that reaches LEDs 6 to 8.
- [ ] 1.1: left-justify the sample on both boards, re-centre the LED mapping, fix column 8.
- [ ] 1.3: pass `magSq` to `ledDriver`, drop the square root and the LUT square.
- [ ] 1.5: frame marker (`last`), or at least a burst-length assertion in sim.
- [ ] 2.7: CI running `make test`.
- [ ] 1.6 and 1.7: portable core plus per-board wrappers; an MMCM on the Arty.
- [ ] 1.2: finish or delete the window.
- [ ] 2.4 and 2.6: single-source TB constants; targeted lint waivers.
- [ ] 1.8 and 1.9: count dropped ADC samples; latch `boost` per frame; elaboration-time parameter checks.
- [ ] P3: fix the wrong comments and the names (`TopLevel` → `sdfFft`, `fifo` → `frameBuffer`) once you lift the "verified core" freeze.
