#!/bin/sh
# Build the bring-up test ROMs into flash_ready/.
#   ./hardware/test_roms/build.sh
set -eu
cd "$(dirname "$0")"
OUT=../../flash_ready
CA65=${CA65:-ca65}
LD65=${LD65:-ld65}

build() {   # source output
    "$CA65" --cpu 6502 "$1.s" -o "$1.o"
    "$LD65" -C test_rom.cfg "$1.o" -o "$OUT/$2"
    rm -f "$1.o"
    sum=$(od -An -v -tu1 "$OUT/$2" | awk '{for(i=1;i<=NF;i++)s+=$i} END{printf "%04X", s%65536}')
    echo "  $OUT/$2  checksum $sum"
}

build all_leds_on 00a_all_leds_on.bin
build pattern_55  00b_pattern_55.bin
build safe_blink  00c_safe_blink.bin
