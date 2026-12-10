#!/bin/sh
set -eu
cd "$(dirname "$0")"
WAD="${1:-/usr/share/doom/freedoom1.wad}"
python3 -B gen_doom_data.py "$WAD" > doom_data.inc
ca65 --cpu 65C02 -D CPU_MHZ=1 -I . doom.s -o doom.o
ld65 -C board.cfg doom.o -o doom.bin -m doom.map
rm -f doom.o
