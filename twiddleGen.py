#Claude generated file to generate set WROM values.

import sys
import numpy as np

N = int(sys.argv[1]) if len(sys.argv) > 1 else 16

k = np.arange(N // 2)
w = np.exp(-2j * np.pi * k / N)

# Q1.15: scale by 2^15, saturate (+1.0 isn't representable), two's complement
q15 = lambda x: np.clip(np.round(x * 32767), -32767, 32767).astype(int) & 0xFFFF

suffix = "" if N == 16 else str(N)
np.savetxt(f"twiddleRE{suffix}.hex", q15(w.real), fmt="%04X")
np.savetxt(f"twiddleIM{suffix}.hex", q15(w.imag), fmt="%04X")
