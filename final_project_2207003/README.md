# Z++ final project (roll 2207003)

Deliverables: `2207003.l` (Flex), `2207003.y` (Bison grammar + interpreter), `2207003_input.txt` (Z++ program).
`2207003_output.txt` is the expected output of the input file.

## Build and run

```
bison -d 2207003.y                 # makes 2207003.tab.c and 2207003.tab.h
flex 2207003.l                     # makes lex.yy.c (includes 2207003.tab.h)
gcc -std=c11 2207003.tab.c lex.yy.c -o 2207003 -lm
./2207003 2207003_input.txt output.txt
```

Windows (win_flex_bison + MinGW): run `build.bat`, or use `win_bison`/`win_flex` in the commands above and drop `-lm`.
With no arguments the program reads `2207003_input.txt` and writes `output.txt`.
Program output also appears on the console. Errors are written as `LEXICAL/SYNTAX/SEMANTIC/RUNTIME ERROR - LINE n - message`.
