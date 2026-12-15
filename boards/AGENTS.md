# boards: pins, constraints and hardware

## iCE40UP5K (`ice40up5k/`)

- `pins.pcf` is the pin map. `resetN` and `startTrans` use the iCE40's internal pull-ups.
- `top.bin` is the **shipped** bitstream. `make bitstream` builds `build/ice40/top.bin` and never touches the tracked file. Run `make ship_bitstream` only when you mean to ship a new one. When you do, record the yosys and nextpnr versions in the commit message, because a rebuild with different versions is not byte-identical.
- The clock is `SB_HFOSC` 48 MHz / 2 = 24 MHz. That is an on-die oscillator, not a crystal, so the bin frequencies are nominal. `boost` is tied to 0.
- N=16 uses all 8 `SB_MAC16`. Fmax is about 28.6 MHz against the 24 MHz target.

## Arty A7-100T (`arty_a7/`)

- Built with `-DARTY`. The 100 MHz oscillator is divided by 4 to 25 MHz (a fabric divider into a `BUFG`). `internalCount = 195` gives about 8.01 kSPS, and N=1024.
- Switches: SW0 is `startTrans`, SW1 is `resetN` (down holds reset), SW2 is `hann` (up applies the Hann window), SW3 is `boost` (8x gain into the FFT).
- ADC on Pmod JA: pin 1 `adcCs`, pin 3 `adcData`, pin 4 `adcSclk`. LED `rowOut` is on JB, `colOut` on JC.
- `ledTest.sv` drives only the matrix (walking dot, all on, staircase). Use it to check the wiring before blaming the RTL: `make led_test`.
- `openxc7_blink/` is a self-contained AND-gate smoke test for the openXC7 toolchain. Its README lists the tools and the `NEXTPNR_DIR`/`DB_DIR` exports that the main Makefile also needs.
- The chip database is built once into `arty_a7/chipdb/` (gitignored, a few minutes to build). It is shared with `openxc7_blink/`. Override the location with `CHIPDB_DIR=...`.

## Shared hardware

- The MCP3201 sits behind an external Sallen-Key anti-alias filter, with its corner around 3–4 kHz. This is why the sample rate stays at 8 kSPS.
- LED matrix: `colOut` drives 2N3904 low-side column switches. `rowOut` drives the anodes. Scanning is by row so that each column's series resistor feeds one LED. The blanking time between rows lets the transistors fully turn off so the previous row doesn't ghost.
