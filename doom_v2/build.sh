#!/bin/sh
set -eu
cd "$(dirname "$0")"
generated=$(mktemp ./doom_data.XXXXXX)
trap 'rm -f "$generated"' EXIT
python3 -B gen_doom_data.py "$@" > "$generated"
mv "$generated" doom_data.inc
ca65 --cpu 65C02 -D CPU_MHZ=1 -I . doom.s -o doom.o
ld65 -C board.cfg doom.o -o doom.bin -m doom.map
rm -f doom.o
