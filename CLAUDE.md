@AGENTS.md

## Claude-specific

- Before you say a change works, run the relevant `make sim_<unit>` and also `make sim_top` (or `make test`, which runs every unit sim, `sim_top` and `lint_top`), and quote the `PassedTB` or `Failed with N errors` line. Sims always re-run, so the line is always printed. A change to scaling or timing that only passes because you edited the TB to match the RTL is not verified. Check it against the datasheet or a Python model (`scripts/magGen.py`).
- Don't touch the verified FFT core (`rtl/fft/`: `SDFCell*`, `DelayLine`, `SBM16`, `TopLevel`) unless the task asks for it. Make changes around it in `rtl/top.sv` and downstream.
- Everything under `build/` is disposable (`make clean`). The shipped bitstream is `boards/ice40up5k/top.bin`, and only `make ship_bitstream` overwrites it, so run that only when you mean to ship a new bitstream.
