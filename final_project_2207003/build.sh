#!/bin/sh
# Build and run the Z++ interpreter on Linux/macOS (needs flex, bison, gcc).
set -e
bison -d 2207003.y
flex 2207003.l
gcc -std=c11 2207003.tab.c lex.yy.c -o 2207003 -lm
./2207003 2207003_input.txt output.txt
