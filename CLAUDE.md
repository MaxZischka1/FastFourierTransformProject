@AGENTS.md

## Claude-specific

- Before you say a change works, run the relevant `make sim_<unit>` and also `make sim_top`, and quote the `PassedTB` or `Failed with N errors` line. A change to scaling or timing that only passes because you edited the TB to match the RTL is not verified. Check it against the datasheet or a Python model (`magGen.py`).
- Don't touch the verified FFT core (`SDFCell*`, `DelayLine`, `SBM16`, `TopLevel`) unless the task asks for it. Make changes around it in `top.sv` and downstream.
- Build artifacts (`obj_dir_*`, `*.vcd`, `top.json`, `top.asc`, `synth.log`, `timing.json`) are disposable. `top.bin` is tracked, so only rebuild it when you mean to ship a new bitstream.
