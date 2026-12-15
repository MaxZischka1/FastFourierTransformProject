# FFT spectrum analyzer on an FPGA

A streaming FFT spectrum analyzer in SystemVerilog. An MCP3201 ADC is read over SPI at 8 kSPS. Every N samples go through a single-path delay-feedback (SDF) radix-2 FFT (with an optional Hann window), and the spectrum is shown as eight bars on an 8x8 LED matrix: each bar follows the loudest bin in its band, linear in amplitude above a noise floor, with a smooth decay.

| Board | N | Columns | Clock | Toolchain |
|---|---|---|---|---|
| iCE40UP5K | 16 | bins 1 to 8, 500 Hz to 4 kHz, one bin each | 24 MHz (internal HFOSC / 2) | yosys, nextpnr-ice40, icepack |
| Arty A7-100T | 1024 | log-spaced bands, 500 Hz to 2.5 kHz | 25 MHz | yosys, nextpnr-xilinx (openXC7) |

Video:

https://github.com/user-attachments/assets/a05e287f-1762-4381-a237-b69075709cc5

Board setup:

<img width="1932" height="1933" alt="d4bcff0e-2ac7-4c49-a855-90eca75db59b" src="https://github.com/user-attachments/assets/0ee0878f-e3e5-4d81-acd6-1174fde27027" />

## Arty A7 in action

The Arty A7-100T build (N=1024) listening through a MAX9814 microphone and a band-pass filter:

![Arty A7 build: FPGA board, 8x8 LED matrix, band-pass filter and MAX9814 microphone, each labeled](docs/media/arty-build-labeled.jpg)

[Demo video with frequencies in Hz](docs/media/arty-fft-demo.mp4)

## Quick start

You need Verilator 5.038 or newer, a recent Yosys (0.33 is too old) with `yosys-config`, and python3. `make check_tools` checks them.

```sh
make test               # every testbench plus lint, one PASS/FAIL line each
make sim_top            # just the full-chain testbench
make bitstream          # build/ice40/top.bin (yosys, nextpnr-ice40 at 24 MHz, icepack)
make program            # flash it with iceprog
make help               # every target
```

To flash the shipped bitstream without building anything, run `iceprog boards/ice40up5k/top.bin`. Everything generated goes to `build/`, and `make clean` deletes it.

## How it works

```
adcSpi -> fifo (burst of N) -> TopLevel (log2 N SDF stages) -> magToBin -> ledDriver -> 8x8 LEDs
```

The MCP3201 is read at 8 kSPS (24 MHz / 187 / 16). The frame buffer collects N samples and bursts them into the FFT on consecutive clocks, optionally through a periodic Hann window (SW2 on the Arty, always on for the iCE40). On the iCE40 build, bins 1 to 8 (500 Hz to 4 kHz) are shown as one column each. On the Arty, the 8 columns are log-spaced bands from 500 Hz to 2.5 kHz, and each column takes the loudest single bin in its band, so wide bands don't collect more noise than narrow ones. That level is linear in magnitude: nothing lights at or below a noise floor (`floorLevel`, raised with boost), and above it each LED is `stepsPerLed = 2` magnitude counts. A new FFT frame raises a bar immediately. A free-running timer (`decayDiv` clocks per tick, independent of the FFT frame rate) then glides it down to the latest frame's level, dropping by 1 + level/4 each tick, so tall bars fall fast while the bottom LEDs linger. The display is scanned one row at a time at `readDivCount` clocks per row (2048 by default, about 1.5 kHz refresh, so a camera exposure sees many whole scans). At the start of each row everything is switched off for readDivCount/16 + 1 clocks, so the 2N3904 column drivers can turn off fully and the previous row doesn't ghost.

The FFT delay lines don't reset their data registers, only their valid bits, which lets synthesis map them onto shift-register primitives (SRLs). At N=1024 on the Arty this takes the design from 28,415 to 2,841 flip-flops.

On the iCE40, N=16 uses 65% of the logic cells and all 8 DSPs, and timing closes at 24 MHz with an Fmax of about 28.6 MHz (nextpnr 0.11.1).

## Repository layout

```
rtl/          the design: top.sv, frontend/ (ADC, frame buffer), fft/ (the SDF FFT), display/ (magnitude, LED driver)
sim/          Verilator testbenches, one per module, and their shared harness
formal/       formal proof of the magToBin square root
scripts/      Python generators for twiddle ROMs, test stimulus and golden FFT outputs
boards/       pin constraints, the shipped iCE40 bitstream, Arty bring-up designs
docs/         architecture.md (interfaces, latencies, number formats), review.md (known issues, backlog)
```

## Documentation

- `docs/architecture.md`: what each block expects and produces, latencies, number formats, the display mapping, resource use.
- `docs/review.md`: a critical review of the design and verification, with evidence, and a prioritized backlog.
- `AGENTS.md`: commands, invariants and code style. The `AGENTS.md` files in `rtl/fft/`, `sim/` and `boards/` add folder-specific rules. Coding agents read these files, but they are written for people too.
- `boards/arty_a7/openxc7_blink/README.md`: setting up openXC7 for the Arty.
