param(
    [string]$Flex = 'win_flex',
    [string]$Bison = 'win_bison',
    [string]$CC = 'gcc'
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot

# Resolve explicit relative tool paths before changing the working directory.
foreach ($toolName in @('Flex', 'Bison', 'CC')) {
    $toolValue = Get-Variable -Name $toolName -ValueOnly
    $toolPath = (Get-Command $toolValue -ErrorAction Stop).Source
    Set-Variable -Name $toolName -Value $toolPath
}

Push-Location $projectRoot
try {
    New-Item -ItemType Directory -Force build | Out-Null
    & $Bison --defines=build/zpp_parser.h -o build/zpp_parser.c src/parser/zpp_tokens.y
    if ($LASTEXITCODE -ne 0) { throw 'Bison token header generation failed.' }
    & $Flex --header-file=build/zpp_lexer.h -o build/zpp_lexer.c src/lexer/zpp_lexer.l
    if ($LASTEXITCODE -ne 0) { throw 'Flex scanner generation failed.' }
    # This lexer is C11-compatible, including on the course's older MinGW GCC.
    $compileFlags = @('-std=c11', '-Wall', '-Wextra', '-Werror', '-pedantic', '-Iinclude', '-Ibuild')
    & $CC @compileFlags build/zpp_lexer.c src/cli/tokens.c -o build/zpp-tokens.exe
    if ($LASTEXITCODE -ne 0) { throw 'Token viewer compilation failed.' }
    & $CC @compileFlags build/zpp_lexer.c tests/lexer/test_lexer.c -o build/test-lexer.exe
    if ($LASTEXITCODE -ne 0) { throw 'Lexer test compilation failed.' }
    & ./build/test-lexer.exe
    if ($LASTEXITCODE -ne 0) { throw 'Lexer tests failed.' }
    Write-Output 'Ready: .\build\zpp-tokens.exe examples\lexer_demo.zpp'
} finally {
    Pop-Location
}
