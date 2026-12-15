import argparse
import collections
import glob
import os
import statistics
import termios
import time


def openPort(path):
    fd = os.open(path, os.O_RDONLY | os.O_NOCTTY)
    attrs = termios.tcgetattr(fd)
    attrs[0] = 0
    attrs[1] = 0
    attrs[2] = termios.CS8 | termios.CREAD | termios.CLOCAL
    attrs[3] = 0
    attrs[4] = attrs[5] = termios.B1000000
    attrs[6][termios.VMIN] = 0
    attrs[6][termios.VTIME] = 1
    termios.tcsetattr(fd, termios.TCSANOW, attrs)
    termios.tcflush(fd, termios.TCIFLUSH)
    return fd


def frames(data):
    i = 0
    while i + 4 <= len(data):
        if data[i] & 0x80 and not any(b & 0x80 for b in data[i + 1:i + 4]):
            count = data[i] & 0x1F
            bits = (data[i + 1] << 9) | (data[i + 2] << 2) | (data[i + 3] >> 5)
            yield count, bits
            i += 4
        else:
            i += 1


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", default=(glob.glob("/dev/serial/by-id/*Digilent*if01*") or ["/dev/ttyUSB1"])[0])
    parser.add_argument("--seconds", type=float, default=2.0)
    parser.add_argument("--show", type=int, default=10)
    parser.add_argument("--save")
    args = parser.parse_args()

    fd = openPort(args.port)
    data = bytearray()
    end = time.time() + args.seconds
    while time.time() < end:
        data += os.read(fd, 65536)
    os.close(fd)

    got = list(frames(data))
    print(f"{len(data)} bytes, {len(got)} conversions in {args.seconds:.1f} s ({len(got) / args.seconds:.0f}/s)")
    if not got:
        print("no conversions: check SW1 (reset) and SW0 (startTrans) are up")
        return

    print("bits per conversion:", dict(collections.Counter(c for c, _ in got)))
    for count, bits in got[:args.show]:
        print(f"  {count:2d} bits: {format(bits, '016b')[16 - count:] if count else '-'}")

    aborted = sum(1 for count, _ in got if count < 15)
    if aborted:
        print(f"{aborted} conversions aborted at the null bit (adcData read 1): the MCP3201 is not driving DOUT low")
    full = [bits & 0xFFF for count, bits in got if count == 15]
    if full:
        print(f"value min {min(full)} max {max(full)} mean {statistics.mean(full):.1f} "
              f"stdev {statistics.pstdev(full):.1f} (mid-scale 2048)")
        if args.save:
            with open(args.save, "w") as f:
                f.write("\n".join(map(str, full)) + "\n")
            print(f"saved {len(full)} samples to {args.save}")
        if max(full) == min(full):
            print("value never changes: DC only, nothing would show on the display")


main()
