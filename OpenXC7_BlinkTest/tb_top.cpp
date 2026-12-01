
#include "Vtop.h"
#include <cstdio>

int main() {
    Vtop dut;
    int errors = 0;
    for (int i = 0; i < 4; i++) {
        dut.a = i & 1;
        dut.b = i >> 1;
        dut.eval();
        if (dut.y != (dut.a & dut.b)) errors++;
    }
    if (errors) printf("Failed with %d errors\n", errors);
    else printf("PassedTB\n");
    return errors != 0;
}
