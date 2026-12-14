# OpenXC7 AND-Gate Test (Arty A7-100T)

This is the smallest possible test of the OpenXC7 flow. Two switches feed an AND gate, and the result drives an LED.

| Signal | Board | Pin |
|---|---|---|
| `a` | SW0 | A8 |
| `b` | SW1 | C11 |
| `y` | LD4 | H5 |

LD4 should light only when SW0 and SW1 are both on.

## Files

- `top.sv`: the design (`y = a & b`)
- `top.xdc`: pin constraints
- `tb_top.cpp`: Verilator testbench that tries all four input combinations

## Tools

- yosys
- nextpnr-xilinx, built with its `bbaexport.py` and `bbasm`
- prjxray-db, which provides `fasm2frames` and `xc7frames2bit`
- openFPGALoader
- pypy3 (or python3), used to build the chip database
- verilator (only needed for simulation)

The commands below use two paths. Set them to match your OpenXC7 install. The values shown are for the Linux snap; for Docker or a source build, change them.

```sh
export NEXTPNR_DIR=/snap/openxc7/current/opt/nextpnr-xilinx
export DB_DIR=$NEXTPNR_DIR/external/prjxray-db
```

Run every command from this folder.

## 1. Simulate

```sh
verilator -Wall --cc --exe --build top.sv tb_top.cpp -Mdir obj_dir_top
./obj_dir_top/Vtop
```

A pass prints `PassedTB`.

## 2. Build the chip database (one time only)

This step takes a few minutes. You only need to run it again if you change the part. The database goes in `boards/arty_a7/chipdb/`, which the main Makefile uses too, so it is built only once. From the repo root, `make boards/arty_a7/chipdb/xc7a100tcsg324-1.bin` does the same thing.

```sh
mkdir -p ../chipdb
pypy3 $NEXTPNR_DIR/xilinx/python/bbaexport.py --device xc7a100tcsg324-1 --bba ../chipdb/xc7a100tcsg324-1.bba
bbasm -l ../chipdb/xc7a100tcsg324-1.bba ../chipdb/xc7a100tcsg324-1.bin
```

## 3. Synthesize

```sh
yosys -p "synth_xilinx -flatten -abc9 -nobram -arch xc7 -top top; write_json top.json" top.sv
```

The result should be 2 IBUF, 1 LUT2 and 1 OBUF.

## 4. Place and route

```sh
nextpnr-xilinx --chipdb ../chipdb/xc7a100tcsg324-1.bin --xdc top.xdc --json top.json --write-fasm top.fasm
```

## 5. Generate the bitstream

```sh
fasm2frames --part xc7a100tcsg324-1 --db-root $DB_DIR/artix7 top.fasm > top.frames
xc7frames2bit --part_file $DB_DIR/artix7/xc7a100tcsg324-1/part.yaml --part_name xc7a100tcsg324-1 --frm_file top.frames --output_file top.bit
```

## 6. Program the board

```sh
openFPGALoader -b arty_a7_100t top.bit
```

This loads the design into SRAM, so it is lost when the board powers off. To write it to flash instead, add `-f`.

## Clean up

```sh
rm -rf obj_dir_top top.json top.fasm top.frames top.bit
```
