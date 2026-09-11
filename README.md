# Z++

> A Gen Z-inspired programming language built in C with Flex and Bison.

**Z++** is a custom programming language designed for a Compiler Design course. It combines playful, readable syntax with the core ideas behind a real compiler: lexical analysis, parsing, abstract syntax trees, semantic checking, intermediate code, optimization, and execution.

Z++ is not intended to be a renamed version of another language. Its grammar, compiler internals, diagnostics, feature set, and examples will be developed independently.

> **Project status:** language design and compiler architecture phase. The items below describe the planned system and will be marked complete only after they are implemented and tested.

## Planned highlights

- **Gen Z-style readability** — expressive keywords such as `cook`, `vibecheck`, `nah`, `yap`, and `drop`
- **Purposeful keyword families** — organized around types, variables, control flow, functions, collections, I/O, errors, memory, and debugging
- **Strong fundamentals** — variables, expressions, conditionals, loops, functions, scopes, arrays, and strings
- **Systems-level learning** — optional pointers, manual allocation, and bitwise operations after the safe core is stable
- **Modern language ideas** — immutable-by-default bindings, type inference, pipelines, structured errors, and deferred cleanup
- **Useful diagnostics** — line and column locations, source snippets, clear error categories, and recovery after syntax errors
- **Five-stage compiler pipeline** — Lexing → Parsing/AST → Semantic Analysis → TAC/Optimization → Execution

The first release will prioritize a small, correct language over a large list of partially implemented keywords.

## Syntax preview

```zpp
cook main() -> whole {
    let username: text = "bestie";
    mut score: whole = 95;

    vibecheck (score >= 80) {
        yap("W, {username}! You cooked.");
    } nah {
        yap("Lock in and run it back.");
    }

    loop (mut i: whole = 0; i < 3; i = i + 1) {
        yap("level: {i}");
    }

    drop 0;
}
```

The syntax is provisional and will evolve alongside the lexer, grammar, and semantic rules.

## Core language design

| Concept | Planned Z++ form | Purpose |
|---|---|---|
| Function | `cook name(...) -> type` | Declare a function with an explicit return type |
| Immutable variable | `let name: type = value` | Safe default binding |
| Mutable variable | `mut name: type = value` | Explicitly allow reassignment |
| Conditional | `vibecheck (...) { ... } nah { ... }` | Branch based on a Boolean expression |
| Loop | `loop (...) { ... }` | Repeat a block using a condition or range |
| Output | `yap(...)` | Print formatted output |
| Return | `drop value` | Return a value from a function |
| Boolean literals | `nocap`, `cap` | Represent true and false |
| Stop loop | `ghost` | Exit the nearest loop |
| Skip iteration | `skip` | Continue with the next iteration |

### Initial types

- `whole` — signed integer
- `decimal` — floating-point number
- `truth` — Boolean value
- `char` — single character
- `text` — string value
- `void` — no value
- `T[]` — array of `T`

Pointer types and explicit memory management are planned for a later milestone, after type checking and scope handling are reliable.

## Signature features

Z++ plans to explore four features beyond the basic course grammar:

### `receipts(expression)`

A debugging built-in that reports an expression's value, inferred type, and source location.

```zpp
receipts(score + bonus);
```

### `checkpoint(condition, message)`

A readable assertion that stops execution with a structured diagnostic when an invariant fails.

```zpp
checkpoint(balance >= 0, "balance cannot be negative");
```

### `speedrun { ... }`

A timed block for comparing algorithms during development.

```zpp
speedrun {
    sort(values);
}
```

### Pipeline operator `|>`

Passes a value through a sequence of functions without deeply nested calls.

```zpp
let result = input |> trim |> lowercase |> tokenize;
```

These are design goals, not claims of completed functionality.

## Compiler architecture

```text
Z++ source (.zpp)
        |
        v
Flex lexer --------------> tokens + source locations
        |
        v
Bison parser ------------> typed abstract syntax tree
        |
        v
Semantic analysis -------> scopes, symbols, types, control-flow checks
        |
        v
Three-address IR --------> validation + optimization passes
        |
        +-----------------> tree-walking interpreter (early milestones)
        |
        `-----------------> bytecode virtual machine (later milestone)
```

The architecture keeps each compiler phase separate. The parser constructs the AST; it does not execute programs or perform unrelated semantic work. Every later phase consumes a validated representation from the phase before it.

## Five compiler stages

1. **Lexing** — Flex converts source text into tokens while tracking precise locations.
2. **Parsing and AST construction** — Bison validates grammar and builds a tagged-union AST.
3. **Semantic analysis** — scoped symbol tables resolve names and check types, function calls, returns, and control flow.
4. **TAC generation and optimization** — the compiler lowers the checked AST into three-address code, validates it, and applies safe passes such as constant folding and dead-code removal.
5. **Execution** — an interpreter executes valid programs; a compact bytecode VM is a later extension.

## Technology

| Tool | Role |
|---|---|
| C17 | Compiler, runtime, data structures, and command-line interface |
| Flex | Reentrant lexical scanner |
| Bison | Pure/reentrant parser with explicit parse context |
| CMake | Portable build configuration |
| CTest | Automated unit and integration tests |
| AddressSanitizer / UBSan | Memory and undefined-behavior checks during development |

## Planned repository structure

```text
Z-Plus-Plus/
|-- CMakeLists.txt
|-- README.md
|-- docs/
|   |-- language-spec.md
|   |-- grammar.md
|   `-- diagnostics.md
|-- include/zpp/
|   |-- ast/
|   |-- semantic/
|   |-- ir/
|   `-- runtime/
|-- src/
|   |-- cli/
|   |-- lexer/
|   |-- parser/
|   |-- ast/
|   |-- semantic/
|   |-- ir/
|   |-- optimizer/
|   `-- runtime/
|-- tests/
|   |-- lexer/
|   |-- parser/
|   |-- semantic/
|   |-- runtime/
|   `-- programs/
|-- examples/
`-- tools/
```

Generated Flex and Bison output will live in the build directory rather than being mixed with handwritten source files.

## Correctness goals

- Reentrant scanner and parser state; no avoidable global compiler state
- Explicit ownership rules for tokens, AST nodes, symbols, IR, and runtime values
- Tagged unions for AST nodes and runtime values
- Nested lexical scopes with duplicate-declaration checks
- Type checking before interpretation or IR generation
- Control-flow validation for `drop`, `ghost`, and `skip`
- Deterministic output and non-zero exit codes on failure
- Syntax-error recovery that can report more than one useful diagnostic
- IR validation before and after every optimization pass
- No optimizer transformation unless tests prove it preserves behavior

## Roadmap

- [ ] Freeze the minimum language specification and token vocabulary
- [ ] Create the CMake project and compiler CLI
- [ ] Implement the reentrant Flex lexer with location tracking
- [ ] Implement the Bison grammar and AST construction
- [ ] Add AST printing and parser golden tests
- [ ] Add scoped symbol tables and name resolution
- [ ] Add type checking and semantic diagnostics
- [ ] Build a tree-walking interpreter
- [ ] Lower the typed AST to three-address code
- [ ] Add IR validation and basic optimization passes
- [ ] Add arrays, strings, and structured error handling
- [ ] Add the signature debugging and pipeline features
- [ ] Evaluate pointers, explicit memory operations, and a bytecode VM
- [ ] Run the full suite under sanitizers and continuous integration

## Testing strategy

Z++ will use several levels of automated tests:

- **Lexer tests** for tokens, comments, escapes, malformed literals, and source locations
- **Parser tests** for precedence, associativity, valid programs, invalid programs, and recovery
- **Semantic tests** for scopes, shadowing, types, calls, returns, and unreachable statements
- **Runtime tests** for expressions, control flow, functions, arrays, and failure behavior
- **IR tests** using readable golden files
- **Optimizer differential tests** comparing results before and after optimization
- **End-to-end tests** that compile and run complete `.zpp` programs
- **Memory-safety tests** using AddressSanitizer, UndefinedBehaviorSanitizer, and Valgrind where available

## Project principles

- Make the language fun to read without making the compiler hard to reason about.
- Keep slang at the syntax boundary; use clear, conventional names inside the compiler.
- Finish and test the core language before adding advanced features.
- Treat error messages as part of the language design.
- Prefer a smaller feature that works end to end over a large feature that only parses.
- Document intentional grammar conflicts and eliminate accidental ones.
- Never run malformed or semantically invalid programs.

## Non-goals for the first release

- Classes and inheritance
- Garbage collection
- Native machine-code generation
- Package registry or dependency manager
- Networking and database libraries
- Full C compatibility

These may be researched later, but they are not required to demonstrate a well-engineered compiler.

## Course objective

Z++ is intended to demonstrate the complete journey from source code to checked execution while making each stage inspectable. The project will expose tokens, AST output, symbol tables, diagnostics, TAC, optimization results, and program output through separate CLI modes so every compiler concept can be demonstrated independently.
