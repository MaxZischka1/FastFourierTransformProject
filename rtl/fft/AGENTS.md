# rtl/fft: the verified FFT core

`TopLevel`, `SDFCell`, `SDFCell0`, `DelayLine`, `dataAdder`, `MUX2`, `Cell1BFU`, `ice40/SBM16` and `xilinx/DSP48Mult` are bit-exact against `sim/tb_TopLevel.cpp`, `sim/tb_SDFCell.cpp`, `sim/tb_SBM16.cpp` and `sim/tb_DSP48Mult.cpp`. **Do not edit them unless the task asks for it.** Make changes around the core, in `rtl/top.sv` and downstream. Some comments in these files are known to be wrong (see `docs/review.md`, P3). Leave them alone unless asked.

## Structure

`TopLevel` chains `log2(N)-1` `SDFCell`s of size N, N/2, ..., 4, then one `SDFCell0` of size 2. Each `SDFCell`:

1. counts `valid` modulo `size`. For the first half of the count it feeds the input into a `size/2` `DelayLine`, and for the second half it feeds back the difference.
2. `dataAdder` produces `(a+b)>>1` and `(a-b)>>1`.
3. The difference path is multiplied by the twiddle factor: `SBM16` on the iCE40, `DSP48Mult` with `xilinx=1`, or `Cell1BFU` (multiply by `-j`, no DSP) in the size-4 stage. `SDFCell0` has no multiplier.

The output is in **bit-reversed order**: output n carries bin `bitrev(n)`. `ledDriver` and `tb_top` undo it.

## Invariants

- **`valid` must be contiguous.** `DelayLine` shifts on every clock (`en` is tied to 1), and its data registers have no reset, so they map to SRLs. Only its valid bits reset. The SDF, `SBM16`, `DSP48Mult` and `Cell1BFU` counters advance only on `valid`. A gap in `valid` silently corrupts the output.
- **Frame position comes from counting `valid` since reset.** There is no frame marker. One extra or missing pulse misaligns every stage until the next reset.
- **The multiplier latency is wired by hand.** `SDFCell` delays the add path by 1 (`size == 4`, `Cell1BFU`) or 2 (`SBM16`/`DSP48Mult`) to match. If you change a multiplier's pipeline, change those `DelayLine` depths too.
- **`SBM16` is DSP-only.** It instantiates `SB_MAC16`. In simulation the model comes from `build/cells/SB_MAC16.v` (the Makefile extracts it from yosys). Never give that file to yosys.
- **The twiddle ROMs are loaded by bare file name.** `SBM16` always opens `twiddleRE.hex`/`twiddleIM.hex` (N=16). `DSP48Mult` opens `twiddleRE<N>.hex` when N > 16. The Makefile copies or generates these into `build/`, the working directory of every tool.
- **Don't regenerate the tracked N=16 tables with `scripts/twiddleGen.py`.** They use a different scaling (32768, with −1.0 stored as `0x8000`), and the script would change 9 of the 16 entries by 1 LSB. No test would catch it, because every model reads the same file as the RTL: with the script's tables swapped in, `make test` still passes. See `docs/review.md` §1.9.
- **The iCE40 build works only at N=16.** `SBM16` ignores N when picking its ROM, and N=32 would need 12 `SB_MAC16` out of 8. The Arty build (`xilinx=1`) is tested at N=16 and N=1024.
- **Scaling.** Every stage halves, so the output is X[k]/N. With real input in the low 12 bits (no boost), a full-scale on-bin tone comes out at |X| ≈ 1023.

## Checks after any change here

```sh
make sim_SBM16 sim_DSP48Mult sim_SDFCell sim_TopLevel sim_top sim_TopLevelArty
make lint_top
```

All of them must print `PassedTB`, and lint must exit 0. `make test_all` runs them all. If you changed the arithmetic, the golden models in `sim/tb_TopLevel.cpp`, `sim/tb_top.cpp` and `scripts/magGen.py` must change with it. A change that only passes because a model was edited to match is not verified.
