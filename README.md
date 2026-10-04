# Z++

> A Gen Z-inspired programming language built in C with Flex and Bison.

**Z++** is a custom programming language designed for a Compiler Design course. It combines playful, readable syntax with the core ideas behind a real compiler: lexical analysis, parsing, abstract syntax trees, semantic checking, intermediate code, optimization, and execution.

Z++ is not intended to be a renamed version of another language. Its grammar, compiler internals, diagnostics, feature set, and examples will be developed independently.

> **Project status:** the Flex lexer and command-line token viewer are implemented. The language parser, semantic analysis, runtime, and intermediate-code generation are planned. You can inspect tokens now; Z++ programs cannot yet be executed.

[Build guide](docs/LEXER.md) · [Language decisions](docs/DESIGN_DECISIONS.md) · [OOP design](docs/OOP_DESIGN.md) · [Example source](examples/lexer_demo.zpp)

## Implemented features

- **61 named token kinds** covering keywords, identifiers, literals, operators, punctuation, and significant newlines.
- **OOP token recognition** — `club`, access keywords, `meta`, `remix`, `ts`, and `:`, `.`, `->`, `::`, `$`; destructor `~` reuses the NOT token.
- **Text and numeric recognition** — both quote styles produce text; numeric forms include decimal, binary, hexadecimal, fractions, and scientific notation.
- **Custom string escapes** — `\:` for newline, `\;` for tab, `\\` for backslash, and escaped quotes. Numeric underscores are rejected.
- **Comments and statement boundaries** — `//` line comments, non-nesting `** ... **` block comments, and newline suppression inside parentheses and brackets.
- **Source locations and lexical diagnostics** — filename, line, and column information for malformed numbers, invalid escapes, unclosed literals/comments, and unsupported characters.
- **Independent token inspection** — the token viewer prints token kinds, payloads, and source spans. Each reentrant scanner has its own context.

The first release will prioritize a small, correct language over a large list of partially implemented keywords.

## Syntax preview

```zpp
// Current language design; tokenization is implemented.
cook passed(score) {
    iyk (score >= 50) yk {
        ngl green_flag
    } ydk {
        ngl red_flag
    }
}

let score = int(spill("Score? "))
iyk (passed(score)) yk {
    tea("You cooked!", "\:")
}

bet (i in range(3)) {
    tea(i, " ")
}
```

This illustrates the agreed syntax. Function calls, input/output, and control flow require the planned parser and runtime.

## Core language design

| Concept | Agreed Z++ form | Purpose |
|---|---|---|
| Variable | `let name = value` | Declare a mutable, dynamically typed binding |
| Function / return | `cook name(...) { ... }` / `ngl value` | Declare a function and return a value |
| Conditional | `iyk (...) yk { ... }` | Start an if branch; `iyak` adds else-if and `ydk` adds else |
| Loops | `grind (...) { ... }` / `bet (i in range(...)) { ... }` | While-style and iterable loops |
| Loop control | `ick` / `ship` | Break / continue |
| Input / output | `spill(...)` / `tea(...)` | Read text with an optional prompt / print arguments with explicit spacing and newlines |
| Boolean literals | `nocap`, `cap` / `green_flag`, `red_flag` | True/false outside functions / inside functions |
| Null | `ghost` | Absence of a value |
| Logic | `++`, `\|\|`, `~` | AND, OR, NOT |
| List | `[42, "hello", nocap, ghost]` | A list may contain mixed value types |
| Club / member | `club Player { ... }` / `let alex = Player(10)` | Planned class-like definitions and instances |
| Access / receiver | `public:`, `private:`, `protected:` / `ts->field` | Planned visibility sections and actual member receiver |
| Inheritance / override | `meta public Parent` / `meta cook method()` / `remix` | Planned shared ancestors and checked dynamic dispatch |
| Reference parameter | `cook update($value) { ... }` | Planned call-scoped write-through alias to caller storage |

Statements use significant newlines and blocks use braces. Semicolons cannot terminate statements. `spill`, `tea`, `range`, and `int` are ordinary identifiers; their built-in behavior and binding protection will be implemented in later stages.

### Dynamic values

Variables will be able to hold different runtime types after reassignment. The agreed literal vocabulary covers integers, floating-point numbers, text, Booleans, null, and mixed lists. Both `'A'` and `"A"` are text; there is no separate character-literal token.

The lexer retains numeric spellings rather than converting them to machine values. Numeric storage limits, overflow behavior, and several runtime rules remain open in the [language decisions](docs/DESIGN_DECISIONS.md).

### Object-oriented design — tokenization implemented

The finalized [OOP design](docs/OOP_DESIGN.md) adds `club` definitions and member instances, public/private/protected sections, constructors and automatic destructors, multiple/virtual inheritance, `meta` methods with optional `remix` override checks, and call-scoped `$` reference parameters. Fields remain dynamically typed; member/list copies own independent nested state.

This is a C++-inspired design, not C++ compatibility. The design specifies automatic, checked cleanup. The lexer recognizes all 12 approved OOP token additions, bringing the count to 61. No OOP programs can be parsed or executed yet. Inspect the [OOP token sample](examples/oop_tokens.zpp) with `.\build\zpp-tokens.exe examples\oop_tokens.zpp`.

Constructors use the club name without `cook`; destructors use public `~ClubName()` without parameters or `ngl`. Cleanup runs the destructor body, then own fields and ordinary parent parts in reverse order, followed by shared virtual ancestors once. `$` references cannot escape their calls or invalidate active receiver/element storage. Static declarations, friends, templates, manual destruction and custom copy/move hooks are deferred.

## Compiler architecture

The implemented workflow is:

```text
Build:  Bison token contract -> generated header -> Flex scanner -> C executables
Usage:  .zpp source -> reentrant lexer -> tokens + payloads + locations -> token viewer
```

[`zpp_tokens.y`](src/parser/zpp_tokens.y) currently generates shared token definitions. Its empty start rule is a temporary scaffold; the generated parser C file is not compiled. The lexer handles tokenization and lexical diagnostics, while the CLI handles file input and token display.

### Planned compiler stages

| Stage | Responsibility | Status |
|---|---|---|
| Lexing | Produce tokens, decoded text, and source spans | Implemented |
| Parsing / AST | Validate grammar and construct an abstract syntax tree | Planned |
| Semantic analysis | Resolve names and check scope, return, and control-flow rules | Planned |
| TAC / optimization | Generate three-address code and apply behavior-preserving optimizations | Planned |
| Execution | Interpret validated programs with dynamic operand checks | Planned |

The architecture keeps compiler phases separate. The planned parser constructs the AST; semantic analysis validates program structure, and the runtime checks dynamically typed operations. The final execution/IR arrangement remains part of the design work.

## Technology

| Tool | Current role |
|---|---|
| C, compiled as C11 | Lexer support code, token viewer, and tests |
| Flex | Generates the reentrant lexical scanner |
| Bison | Generates the shared token and semantic-value header |
| GCC | Compiles the generated scanner and handwritten C code |
| PowerShell | Runs the Windows generation, build, and test script |

C17, CMake/CTest, and sanitizer-based checks remain future tooling goals; the current build uses C11-compatible code and a PowerShell script.

## Project structure

```text
Z-Plus-Plus/
|-- README.md
|-- docs/
|   |-- DESIGN_DECISIONS.md       # Agreed language rules and open decisions
|   |-- OOP_DESIGN.md             # Finalized OOP specification; execution pending
|   `-- LEXER.md                  # Build guide and scanner integration details
|-- include/zpp/lexer_types.h     # Context, source spans, and text ownership
|-- src/
|   |-- cli/tokens.c              # Token viewer
|   |-- lexer/zpp_lexer.l         # Handwritten Flex source
|   `-- parser/zpp_tokens.y       # Bison token contract; grammar pending
|-- tests/lexer/test_lexer.c      # Automated lexer tests
|-- examples/
|   |-- lexer_demo.zpp            # Core token sample
|   `-- oop_tokens.zpp            # OOP token sample; not executable
`-- tools/build-lexer.ps1         # Windows build and test entry point
```

Generated Flex/Bison files and executables live in the ignored `build/` directory.

## Getting started

### Prerequisites

- GCC with C11 support.
- Flex and Bison; the token contract requires Bison 3.0 or later.
- PowerShell for the Windows build script. On Windows, [WinFlexBison](https://github.com/lexxmark/winflexbison/releases) supplies `win_flex` and `win_bison`.

The verified Windows toolchain is Flex 2.6.4, Bison 3.8.2, and MinGW GCC 6.3. Other versions have not been verified here. No environment file, database, or external service is required.

### Build and run on Windows

From the repository root, with `win_flex`, `win_bison`, and `gcc` on PATH:

```powershell
.\tools\build-lexer.ps1
.\build\zpp-tokens.exe examples\lexer_demo.zpp
```

The script generates the Bison header first, generates the Flex scanner, compiles the viewer and tests, and runs the test suite. It stops on failure.

If the tools are outside PATH, replace the example paths with their installed locations:

```powershell
.\tools\build-lexer.ps1 -Flex 'C:\tools\winflexbison\win_flex.exe' -Bison 'C:\tools\winflexbison\win_bison.exe' -CC 'C:\MinGW\bin\gcc.exe'
```

For manual Linux/macOS commands and the portable tool paths used in this workspace, see the [lexer build guide](docs/LEXER.md). The POSIX instructions have not yet been verified on those platforms.

### Inspect a source file

```powershell
.\build\zpp-tokens.exe path\to\program.zpp
```

The sample file starts with output like:

```text
2:1-2:5  TOK_COOK
2:6-2:12  TOK_IDENTIFIER  "passed"
2:12-2:13  TOK_LPAREN
```

Positions are one-based and end-exclusive. The viewer displays decoded newline/tab payloads as `\n`/`\t`; Z++ source still uses `\:`/`\;`.

The CLI returns `0` on successful tokenization, `1` on a reported lexical error, and `2` for usage, setup, or checked output/close failures. Successful tokenization does not establish grammatical or semantic validity.

## Testing

After building, run the suite directly:

```powershell
.\build\test-lexer.exe
```

Expected result for the current suite:

```text
PASS: 159 lexer cases
```

Tests cover token categories, keyword boundaries, custom escapes, malformed input, comments, newline/EOF behavior, source spans, independent scanner instances, and large inputs crossing file-buffer boundaries. OOP cases cover club declarations, constructor/destructor spellings, qualified access, reference markers, and operator longest matches, without validating grammar or execution. Compilation uses `-Wall -Wextra -Werror -pedantic`.

Automated tests currently cover the lexer only. Parser, semantic, runtime, IR, optimizer, and end-to-end execution tests will accompany those implementations. Sanitizers and CI are not configured yet.

## Known limitations

- The Bison file defines tokens only. Grammar validation, AST construction, execution, and TAC generation are not implemented.
- Boolean spelling restrictions, protected built-ins, return rules, and loop-control placement are agreed rules awaiting semantic checks.
- Numeric edge-case acceptance is provisional. Numeric payloads retain source spelling; machine-range and overflow checks are deferred.
- Identifiers are ASCII and case-sensitive. Strings must close on the same physical line; block comments do not nest.
- Lexing stops at the first error. Flex's internal allocation/input failures retain its default fatal-error behavior; see [scanner integration details](docs/LEXER.md).

## Roadmap

- [x] Define the initial token vocabulary
- [x] Implement the reentrant Flex lexer with location tracking
- [x] Add the token viewer and lexer tests
- [x] Finalize the OOP design and lifecycle rules
- [x] Extend the scanner/token contract for OOP
- [ ] Finalize remaining grammar and runtime decisions
- [ ] Implement the Bison grammar and AST construction
- [ ] Add AST printing and parser golden tests
- [ ] Add scoped symbol tables and name resolution
- [ ] Add semantic diagnostics and dynamic operand checks
- [ ] Build a tree-walking interpreter
- [ ] Implement clubs, checked dispatch, value ownership, and automatic cleanup
- [ ] Lower validated programs to three-address code
- [ ] Add IR validation and basic optimization passes
- [ ] Add the planned CMake/CTest build workflow
- [ ] Run the full suite under sanitizers and continuous integration

Earlier proposals such as `receipts(...)` inspection, `checkpoint(...)` assertions, `speedrun` timing, pipelines, pointers, manual memory operations, and a bytecode VM remain ideas for later evaluation. They are not implemented or part of the approved initial token vocabulary.

## Project principles

- Make the language fun to read without making the compiler hard to reason about.
- Keep slang at the syntax boundary; use clear, conventional names inside the compiler.
- Finish and test the core language before adding advanced features.
- Treat error messages as part of the language design.
- Prefer a smaller feature that works end to end over a large feature that only parses.
- Document intentional grammar conflicts and eliminate accidental ones.
- Never run malformed or semantically invalid programs.

## Non-goals for the first release

- Full C++ compatibility, templates, and manual object lifetime management
- Garbage collection
- Native machine-code generation
- Package registry or dependency manager
- Networking and database libraries
- Full C compatibility

These may be researched later, but they are not required to demonstrate a well-engineered compiler.

## Course objective

Z++ is intended to demonstrate the complete journey from source code to checked execution while making each stage inspectable. The project will expose tokens, AST output, symbol tables, diagnostics, TAC, optimization results, and program output through separate CLI modes so every compiler concept can be demonstrated independently.

## Contributing

Read the [language decisions](docs/DESIGN_DECISIONS.md) before proposing syntax changes. For lexer changes, include a small `.zpp` example, add focused tests, and run the build/test script. Keep generated files in `build/` and describe behavior changes and verification in the pull request.

## License

The repository does not currently specify a license.
