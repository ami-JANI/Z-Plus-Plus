@echo off
REM Build and run the Z++ interpreter on Windows (win_flex_bison + MinGW gcc).
win_bison -d 2207003.y || exit /b 1
win_flex 2207003.l || exit /b 1
gcc -std=c11 2207003.tab.c lex.yy.c -o 2207003.exe || exit /b 1
2207003.exe 2207003_input.txt output.txt
