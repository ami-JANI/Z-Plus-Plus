# Z++ lexer

The handwritten Flex source is `src/lexer/zpp_lexer.l`. It implements the
61 named tokens in `DESIGN_DECISIONS.md`, including the approved OOP extension. It recognizes tokens and reports
lexical errors; it does not yet parse, type-check, or execute programs.

## Files

| File | Purpose |
|---|---|
| `src/lexer/zpp_lexer.l` | Reentrant Flex scanner, string decoding, comments, source positions, newline handling |
| `src/parser/zpp_tokens.y` | Bison token/value contract; its empty start rule is a temporary header-generation scaffold, not the language grammar |
| `include/zpp/lexer_types.h` | Scanner context, source span, and owned text payload definitions |
| `src/cli/tokens.c` | Independent token viewer |
| `tests/lexer/test_lexer.c` | Automated scanner tests |
| `tools/build-lexer.ps1` | Generate, compile, and test on Windows |
| `examples/lexer_demo.zpp` | Sample input for the token viewer |
| `examples/oop_tokens.zpp` | OOP token sample; not executable yet |

Generated C files, generated headers, and executables go into the ignored
`build/` directory. The placeholder parser C file is not compiled.

## Build on Windows

Install or unpack [WinFlexBison](https://github.com/lexxmark/winflexbison/releases)
and make GCC available. From the repository root:

```powershell
.\tools\build-lexer.ps1
.\build\zpp-tokens.exe examples\lexer_demo.zpp
```

If Flex and Bison are not on PATH, pass their executable paths:

```powershell
.\tools\build-lexer.ps1 -Flex 'C:\tools\winflexbison\win_flex.exe' -Bison 'C:\tools\winflexbison\win_bison.exe'
```

For the portable tools used in this workspace, the command is:

```powershell
.\tools\build-lexer.ps1 -Flex '..\.tools\winflexbison-2.5.25\win_flex.exe' -Bison '..\.tools\winflexbison-2.5.25\win_bison.exe'
```

The script runs the automated tests and stops if generation, compilation, or
testing fails. The implementation is C11-compatible so it also builds with
the existing MinGW GCC 6.3 toolchain; it can be used in the planned C17 project.

## Build with Flex, Bison, and GCC on Linux/macOS

Run these commands from the repository root, stopping on any failure:

```sh
mkdir -p build
bison --defines=build/zpp_parser.h -o build/zpp_parser.c src/parser/zpp_tokens.y
flex --header-file=build/zpp_lexer.h -o build/zpp_lexer.c src/lexer/zpp_lexer.l
gcc -std=c11 -Wall -Wextra -Werror -pedantic -Iinclude -Ibuild build/zpp_lexer.c src/cli/tokens.c -o build/zpp-tokens
gcc -std=c11 -Wall -Wextra -Werror -pedantic -Iinclude -Ibuild build/zpp_lexer.c tests/lexer/test_lexer.c -o build/test-lexer
./build/test-lexer
./build/zpp-tokens examples/lexer_demo.zpp
```

These POSIX commands are provided for portability; this implementation was
verified on Windows using Flex 2.6.4, Bison 3.8.2, and MinGW GCC 6.3.
No `-lfl` is needed because the scanner uses `noyywrap`.

## Implemented behavior

- Case-sensitive keywords; longer words such as `cooker` remain identifiers.
- `spill`, `tea`, `range`, and `int` remain ordinary identifiers.
- Both quote styles produce text. Decode `\:`, `\;`, `\\`, `\"`, and `\'`.
  An opposite quote is ordinary text. Physical multiline strings are rejected.
- `//` line comments and non-nesting `** ... **` block comments. Comment markers
  in strings are text; quotes in block comments are comment content.
- Decimal, binary, hexadecimal, decimal fractions, and scientific literals.
  Numeric underscores and digit-leading identifiers are rejected as malformed
  numbers, rather than split into valid-looking tokens.
- `++` is logical AND, `||` is OR, and `~` is NOT. Semicolons outside strings
  are errors. Operators and punctuation use the saved token names.
- Significant physical newlines terminate pending lines. Blank lines are
  skipped; parentheses and brackets suppress newlines, while braces do not.
  Newlines in block comments obey the same rule.
- A final candidate statement receives one synthetic newline when no delimiter
  is open. A closing brace does not require a synthetic newline. Completeness
  of the statement and matching of delimiters still belong to the parser.
- LF, CRLF, and CR each count as one physical line break. Source spans are
  one-based and end-exclusive. Tabs advance to eight-column stops. Other
  columns count source bytes, so decoded `\:` does not move the source line.

The current numeric edge policy is deliberately explicit but **provisional**:
fractions require digits on both sides of the dot; base prefixes are lowercase
`0b`/`0x`; exponent markers allow `e`/`E`; leading-zero decimal spellings are
retained; numeric suffixes are rejected. These settle scanner behavior for
testing, not the language's still-open numeric representation or overflow rules.
Integer and float payloads retain their original spelling without converting
to a machine value. Thus a huge literal may lex successfully and still fail
later checked conversion. No numeric range is promised by this lexer.

Member access such as `alex.score` produces identifier, dot, and identifier
tokens; `3.14` remains one float token. The existing malformed-number policy
still rejects `.5`, `5.`, and numeric-looking runs such as `3.14.field` or
`42.field`. Parenthesize a numeric receiver, such as `(3.14).field`, to expose
a separate dot token; whether that receiver supports the operation is a later
semantic/runtime check.

Unapproved switch keywords and other report proposals have not been reserved:
`match`, `case`, and `default` currently lex as identifiers. Boolean spelling
restrictions inside/outside functions are semantic checks, not scanner checks.

## C interface and ownership

Include generated `zpp_lexer.h`; it includes Bison's generated `zpp_parser.h`.
The scanner uses the [Flex Bison bridge](https://westes.github.io/flex/manual/Bison-Bridge.html)
and exposes `zpp_lex(&value, &location, scanner)`.

1. Initialize a `ZppLexerContext` with `zpp_lexer_context_init`.
2. Initialize a scanner with `zpp_lex_init_extra(&context, &scanner)`.
3. Set an input file with `zpp_set_in`, or use `zpp__scan_bytes` in tests.
4. Call `zpp_lex` for successive tokens. `0` means end of input.
5. Identifier, integer, float, and text tokens own `value.text.data`. Consume
   or transfer this allocation, then call `zpp_text_dispose` exactly once.
   The Bison contract includes a destructor for discarded payloads; successful
   parser actions will also need explicit ownership transfer or disposal.
6. On `ZPP_error`, read `context.error_message` and `context.error_location`.
   Stop processing this source. Subsequent scanner calls return `0`; the error
   flag remains set and must prevent compilation/execution.
7. Destroy the scanner, dispose the context, and close caller-owned files.

Use a fresh context and scanner for each source file. Separate scanner instances
can be interleaved without sharing lexer state. The token viewer opens files in
binary mode to preserve physical CR/LF locations and returns `1` on a lexical
error, `2` for invocation/setup failures, and `0` on successful tokenization.
Its displayed `\n`/`\t` escapes describe decoded payloads; they do not change
Z++'s source escape spellings.

The scanner stops at the first lexical error. Application-owned allocation
failures produce a lexer diagnostic. Flex's own generated buffer-allocation or
input failures retain its default fatal-error behavior. Embedding in a long-lived
service will require revisiting that behavior.

## Verification and next stage

### Implemented OOP token extension

The finalized [OOP design](OOP_DESIGN.md) adds 12 implemented named tokens:
`TOK_CLUB`, `TOK_PUBLIC`, `TOK_PRIVATE`, `TOK_PROTECTED`, `TOK_META`,
`TOK_REMIX`, `TOK_SELF`, `TOK_COLON`, `TOK_DOT`, `TOK_ARROW`, `TOK_SCOPE`,
and `TOK_REF`. Destructor `~` reuses `TOK_NOT`; `member` is not a keyword.
The scanner now has 61 named token kinds. `ts` can end a candidate statement;
unfinished `.`, `->`, `::`, `:`, and `$` do not trigger a synthetic EOF newline.
Physical newlines after access labels and inheritance headers remain visible
to the future parser unless inside parentheses or brackets.

The Bison contract, scanner rules, viewer names and tests have been updated
together. Tests cover keyword boundaries, fraction/dot distinction, `::`
versus `:`, `->` versus `-`/`>`, reference markers, and destructor token sequences.
Access control, inheritance, copying, dispatch and cleanup belong in later
semantic/runtime phases, not Flex actions.

Inspect `.\build\zpp-tokens.exe examples\oop_tokens.zpp` after building.
Successful tokenization is not a claim of OOP grammar or execution support.

The suite passes **159 lexer cases** and covers every token category, keyword boundaries, all approved escapes,
malformed literals, comments, newline rules, EOF behavior, NUL rejection, source
spans, independent scanner instances, and large inputs across file-buffer refills.
Generation and compilation run with warnings treated as errors.

Next, implement the real Bison grammar and AST. It must check delimiter matching,
statement completeness, trailing commas, assignment placement, and precedence.
Semantic analysis must enforce the function-only flags, protected built-ins,
return rules, and loop-control placement. A successful token dump does not yet
mean the input is a valid Z++ program.
