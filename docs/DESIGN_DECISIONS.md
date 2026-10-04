# What to Do to Make a `.l` File

1. **List the tokens Z++ needs.** Completed for the agreed initial feature set: see the consolidated token inventory below. It covers keywords, identifiers, literals, operators, punctuation, comments, and invalid input. Open edge cases are explicitly listed before implementation.

2. **Create the lexer file.** Store the handwritten Flex source at `src/lexer/zpp_lexer.l`. Generated files such as `lex.yy.c` should go into the build directory.

3. **Create the three Flex sections.** A `.l` file contains a definitions section, a rules section, and an additional C code section, separated by `%%` lines.

4. **Configure the scanner.** Use Flex options suitable for a compiler, including a reentrant scanner, Bison integration, location tracking, and disabling unused default functions. The intended starting options are `reentrant`, `bison-bridge`, `bison-locations`, `noyywrap`, `nounput`, and `noinput`.

5. **Include the parser-generated token header.** Include the header produced by Bison so the lexer returns the exact token identifiers expected by the parser. CMake must generate the Bison header before compiling the Flex output.

6. **Define reusable regular expressions.** Add named patterns for digits, identifier starts, identifier continuations, whitespace, integer literals, floating-point literals, and strings. Both quote styles produce text; no separate character-literal token is currently approved. Keep these definitions above the first `%%`.

7. **Add keyword rules before the identifier rule.** Flex selects the longest match and then the earliest rule for equal-length matches. Rules for `cook`, `iyk`, `yk`, `iyak`, `ydk`, and the other reserved spellings must therefore appear before the general identifier pattern. A longer name such as `cooker` remains one identifier.

8. **Recognize literals and store their values.** Retain numeric spellings until representation and checked conversion rules are settled. Decode text escapes safely; both quote styles produce text, not a separate character token. Store token payloads through Bison's semantic-value interface instead of global variables.

9. **Recognize operators and comment markers.** Define the agreed multi-character spellings such as `==`, `!=`, `<=`, `>=`, `++`, `||`, and `+=` alongside their single-character operators. Flex's longest-match rule selects the longer spelling; rule order resolves equal-length matches. Recognize `//` and `**` as comment markers in ordinary source, while strings and comment states have their own rules.

10. **Handle punctuation, whitespace, and comments.** Return punctuation needed by the grammar, ignore insignificant whitespace, and support the chosen line-comment and block-comment formats. Comments must still update source locations.

11. **Track filenames, lines, and columns.** Every token should carry a source span. Update counters for normal text, physical newlines, tabs, and comments. Decoding `\:` inside a string changes its value, not the physical source line number.

12. **Report lexical errors clearly.** Detect invalid characters, malformed numeric literals, invalid escapes, unterminated strings, and unterminated comments. Report the offending source span and continue only when recovery is safe.

13. **Add an explicit end-of-file rule.** Return the parser's end-of-input value and detect unfinished lexer states before finishing.

14. **Generate the scanner.** During early experiments, run `flex src/lexer/zpp_lexer.l`. In the real project, make CMake generate and compile the scanner automatically.

15. **Test the lexer independently.** Add tests for every keyword, literal category, operator, comment style, whitespace case, invalid character, malformed literal, and source location. Provide a command such as `zpp tokens example.zpp` to inspect the token stream.

16. **Connect the lexer to Bison only after token tests pass.** Pass the scanner and compiler context explicitly into the pure Bison parser. Do not use the lexer to perform semantic analysis, execute code, or construct unrelated compiler state.

## Current implementation and design snapshot

Updated 5 October 2026. This document and the Word language guide retain all 133 numbered decisions. The OOP rules are finalized, and their tokens are now implemented; other core proposals remain explicitly tracked below. The Word documents record the design milestone, not this latest scanner implementation status.

| Area | Current status |
|---|---|
| Flex lexer and token viewer | Implemented with 61 named token kinds |
| Recorded lexer test suite | 159 cases, including OOP tokenization; no OOP execution tests yet |
| OOP design | Finalized in Decisions 66–133 and [OOP_DESIGN.md](OOP_DESIGN.md) |
| OOP token extension | All 12 additions implemented in scanner, shared contract, token names and tests |
| Parser, semantic analysis and execution | Planned; the Bison file currently supplies a token contract only |
| TAC and optimization | Planned; lifecycle effects must be preserved |

The lab report includes the finalized OOP scope, while its switch, numeric and other unapproved core choices remain labeled as proposals. Token recognition does not implement OOP grammar, semantics or execution.

---

# Step 1 — Consolidated Z++ Token Inventory

The initial lexer/parser contract defines **49 core named token kinds**; the implemented OOP additions below and in Decision 133 bring the current total to **61**, plus Bison's end-of-input value `0`. Token names are symbolic C identifiers; Bison assigns their numeric codes. The lexer is implemented at `src/lexer/zpp_lexer.l`; the language parser is not implemented yet. See [LEXER.md](LEXER.md) for building, testing, and the provisional numeric edge policy.

## Implemented OOP additions

| Source spelling | Bison token |
|---|---|
| `club` | `TOK_CLUB` |
| `public`, `private`, `protected` | `TOK_PUBLIC`, `TOK_PRIVATE`, `TOK_PROTECTED` |
| `meta`, `remix` | `TOK_META`, `TOK_REMIX` |
| `ts` | `TOK_SELF` |
| `:`, `.`, `->`, `::`, `$` | `TOK_COLON`, `TOK_DOT`, `TOK_ARROW`, `TOK_SCOPE`, `TOK_REF` |

Destructor `~` reuses `TOK_NOT`. `member` is terminology, not a keyword;
`class`, `virtual`, `override`, and `this` remain identifiers. The parser will
distinguish destructor declarations from logical NOT and validate OOP syntax.

## Reserved statement and control-flow keywords

| Source spelling | Bison token | Meaning |
|---|---|---|
| `let` | `TOK_LET` | Declare a mutable, dynamically typed variable |
| `cook` | `TOK_COOK` | Declare a function |
| `ngl` | `TOK_RETURN` | Return a value from a function |
| `iyk` | `TOK_IF` | Start a conditional |
| `yk` | `TOK_THEN` | Introduce an if/else-if body |
| `iyak` | `TOK_ELSE_IF` | Add an else-if branch |
| `ydk` | `TOK_ELSE` | Add an else branch |
| `grind` | `TOK_WHILE` | Start a while-style loop |
| `bet` | `TOK_FOR` | Start an iterable for-loop |
| `in` | `TOK_IN` | Separate the loop binding from its iterable |
| `ick` | `TOK_BREAK` | Exit the nearest enclosing loop |
| `ship` | `TOK_CONTINUE` | Continue the nearest enclosing loop |

Keyword matching is case-sensitive and uses whole identifier matches. `cook` is reserved; `cooker` and `Cook` are ordinary identifiers. Keyword recognition does not execute the construct.

## Reserved value spellings

| Source spelling | Bison token | Value | Allowed location |
|---|---|---|---|
| `nocap` | `TOK_TRUE` | Boolean true | Outside function bodies |
| `cap` | `TOK_FALSE` | Boolean false | Outside function bodies |
| `green_flag` | `TOK_GREEN_FLAG` | Boolean true | Inside function bodies |
| `red_flag` | `TOK_RED_FLAG` | Boolean false | Inside function bodies |
| `ghost` | `TOK_NULL` | Absence of a value | Inside or outside functions |

The lexer returns these tokens wherever they occur in ordinary source. Semantic analysis checks the Boolean spelling restrictions. Boolean values passed through variables, parameters, and returns have no such location restriction. Quoted spellings such as `"red_flag"` are strings.

## Identifiers and literal payloads

| Input category | Bison token | Accepted examples | Semantic payload |
|---|---|---|---|
| Identifier | `TOK_IDENTIFIER` | `score`, `_count`, `user_name`, `score2` | Identifier spelling |
| Integer literal | `TOK_INT_LITERAL` | `42`, `0b1010`, `0xFF` | Checked numeric value, or retained spelling until representation is settled |
| Floating-point literal | `TOK_FLOAT_LITERAL` | `3.14`, `1.5e3`, `1.5e-3` | Checked numeric value, or retained spelling until representation is settled |
| Text literal | `TOK_TEXT_LITERAL` | `"hello"`, `'hello'`, `'A'` | Decoded text and its length |

Identifiers match `[A-Za-z_][A-Za-z0-9_]*`. Underscores are allowed in names but forbidden in numbers. Numeric-looking input such as `1_000` or `2score` is diagnosed rather than split into apparently valid tokens.

Both quote styles produce text and must close on the same physical line. There is no approved `TOK_CHAR_LITERAL`. Literal tokens do not imply statically typed variables: `let value = 42` followed by `value = "hello"` remains valid.

| String escape | Decoded content |
|---|---|
| `\:` | Newline |
| `\;` | Tab |
| `\\` | One backslash |
| `\"` | Double quote |
| `\'` | Single quote |

The opposite quote may appear directly inside a string. Unknown escapes, including `\n` and `\t`, are lexical errors. Comment markers within strings are text. A decoded newline is not a source-level `TOK_NEWLINE`.

## Operators

| Spelling | Bison token | Meaning |
|---|---|---|
| `+` | `TOK_PLUS` | Addition |
| `-` | `TOK_MINUS` | Subtraction or unary negation |
| `*` | `TOK_STAR` | Multiplication |
| `/` | `TOK_SLASH` | Division |
| `%` | `TOK_PERCENT` | Remainder |
| `==` | `TOK_EQ` | Equality |
| `!=` | `TOK_NE` | Inequality |
| `<` | `TOK_LT` | Less than |
| `<=` | `TOK_LE` | Less than or equal |
| `>` | `TOK_GT` | Greater than |
| `>=` | `TOK_GE` | Greater than or equal |
| `++` | `TOK_AND` | Logical AND |
| `\|\|` | `TOK_OR` | Logical OR |
| `~` | `TOK_NOT` | Logical NOT |
| `=` | `TOK_ASSIGN` | Assignment or declaration-initializer separator |
| `+=` | `TOK_ADD_ASSIGN` | Add and assign |
| `-=` | `TOK_SUB_ASSIGN` | Subtract and assign |
| `*=` | `TOK_MUL_ASSIGN` | Multiply and assign |
| `/=` | `TOK_DIV_ASSIGN` | Divide and assign |
| `%=` | `TOK_MOD_ASSIGN` | Remainder and assign |

The parser distinguishes subtraction from negation, so `-42` is `TOK_MINUS` followed by `TOK_INT_LITERAL`. An exponent sign in `1.5e-3` stays within the floating-point token. `++` is AND, not increment; `~` is logical NOT, not bitwise complement. `//` and `**` are comments, not arithmetic operators.

Logical operands must be Boolean, with short-circuit AND/OR. The agreed relative precedence is NOT, comparisons, AND, OR, from highest to lowest. Arithmetic precedence and comparison chaining remain open. Assignment is allowed as a statement or in a condition; chained assignments and assignment expressions in other contexts are rejected by the grammar.

## Punctuation and termination

| Input | Bison token | Purpose |
|---|---|---|
| `(` | `TOK_LPAREN` | Begin a call, condition, parameter list, or grouped expression |
| `)` | `TOK_RPAREN` | Close the corresponding parenthesized form |
| `{` | `TOK_LBRACE` | Open a block |
| `}` | `TOK_RBRACE` | Close a block; may terminate its final statement |
| `[` | `TOK_LBRACKET` | Open a list literal or index expression |
| `]` | `TOK_RBRACKET` | Close a list literal or index expression |
| `,` | `TOK_COMMA` | Separate elements, parameters, or arguments |
| Significant physical newline | `TOK_NEWLINE` | Terminate a statement or separate permitted header/branch positions |
| End of input | `0` | Bison end-of-input marker |

Newlines within parentheses or brackets are suppressed; braces do not suppress them. Blank/comment-only lines do not generate unnecessary terminators. A comment newline must still terminate a pending statement when significant. A complete final statement without a trailing newline receives one synthetic `TOK_NEWLINE` before EOF if needed. Incomplete syntax remains an error.

Conditional keywords and braces may be separated by newlines. Function and loop opening braces may follow the completed header on a later line. The parser accepts newlines in those approved positions rather than relying on global newline removal. Trailing commas are optional in non-empty calls, parameter lists, and list literals; repeated or element-free commas are invalid. Empty lists and parameter lists are valid.

## Recognized input that is skipped

| Input | Lexer behavior |
|---|---|
| Spaces and tabs outside strings | Skip while updating source locations |
| Non-significant newlines | Skip while updating source locations |
| `//` through the line ending | Skip comment text; process the newline normally |
| `**` through the next `**` | Skip non-nesting comment text; preserve significant newlines |

Use scanner states for strings and block comments so comment markers inside text, and quotes inside comments, are handled correctly. Comment contents do not produce ordinary parser tokens. Whitespace and comments must not merge neighboring identifiers.

## Built-ins use the identifier token

| Name | Agreed behavior |
|---|---|
| `spill` | Optional text prompt; read non-blank input as text; error on exhausted input |
| `tea` | Print arguments consecutively with explicit spaces/newlines; zero arguments print nothing |
| `range` | One to three arguments; inclusive start, exclusive stop; nonzero step |
| `int` | Explicit integer conversion; detailed conversion rules remain open |

All four names produce `TOK_IDENTIFIER`. Semantic analysis protects their bindings from declarations, parameters, loop bindings, and reassignment in every scope. Their runtime behavior does not need separate lexer tokens.

## Invalid input and responsibility boundaries

The lexer reports unknown characters, malformed numbers, forbidden numeric underscores, invalid identifier starts, unsupported escapes, unterminated strings, and unterminated block comments. A semicolon outside a string has no approved token and is invalid. Preserve the offending span in every diagnostic. The mechanism for reporting lexical failure to Bison is still an implementation choice; no extra error token has been approved here.

The parser diagnoses malformed expressions, mismatched delimiters, missing required keywords/braces, and unsupported statement shapes. Semantic analysis diagnoses wrong-scope Boolean literals, invalid return/loop-control locations, undeclared names, protected built-in writes, and use of statically known no-value functions as values. Runtime checks validate dynamic operand types and built-in operations.

The implemented OOP additions are listed above and in Decision 133. Static type annotations, bitwise operators, pipelines, general pointer syntax, and string interpolation remain outside the approved initial vocabulary; `$` is a reference-parameter marker, not a pointer operator.

## Example token trace

```zpp
let ready = nocap
iyk (ready) yk { tea("Ready\:") }
```

```text
TOK_LET TOK_IDENTIFIER("ready") TOK_ASSIGN TOK_TRUE TOK_NEWLINE
TOK_IF TOK_LPAREN TOK_IDENTIFIER("ready") TOK_RPAREN TOK_THEN
TOK_LBRACE TOK_IDENTIFIER("tea") TOK_LPAREN
TOK_TEXT_LITERAL("Ready" followed by a decoded newline)
TOK_RPAREN TOK_RBRACE
0
```

This trace assumes EOF immediately after the closing brace. That brace closes the block and needs no synthetic statement terminator. A physical newline after it can be handled according to the grammar's block-separation rules.

## Decisions still needed before finalizing implementation

1. Numeric edge cases: `.5`, `5.`, uppercase base/exponent markers, leading zeros, suffixes, and malformed-number recovery.
2. Integer and floating-point representation, overflow, and conversion behavior.
3. Full precedence/associativity and the placement of assignment within compound conditions.
4. Local scope rules, `bet` loop bindings, callable variables, and partial function returns.
5. Collection indexing/mutation and which values are iterable.
6. Optional annotations, interpolation, and other future syntax, if added to the initial version.
7. Diagnostic recovery details and physical newline normalization for LF/CRLF input.

Step 1's initial inventory is complete. These open items refine the grammar and runtime; any new source spelling must be explicitly approved before extending this table.

---

# Z++ Design Decisions

This section is the living decision log for Z++. New decisions should be appended with their status and reasoning so the language specification, lexer, parser, and implementation remain consistent. Earlier entries preserve the discussion history; their statements that something remains open are superseded by later resolving entries. Decisions 108–133 were finalized under the user's instruction to take the necessary remaining OOP decisions. The consolidated current OOP specification is [OOP_DESIGN.md](OOP_DESIGN.md). Design approval does not mean implementation is complete.

## Confirmed decisions

1. **Language name:** The language is named **Z++**.

2. **Project purpose:** Z++ is a custom programming language and compiler for a Compiler Design course.

3. **Implementation requirements:** The compiler will be written in **C**, with **Flex** for lexical analysis and **Bison** for parsing.

4. **Language identity:** Z++ will use readable Gen Z-inspired syntax while keeping its compiler internals conventionally named and maintainable.

5. **Independent implementation:** Z++ may learn architectural lessons from reference projects, but its grammar, code, feature behavior, diagnostics, and branding will be independently designed.

6. **Source extension:** Z++ source files will use the `.zpp` extension.

7. **Compiler pipeline:** The planned pipeline is:

   ```text
   Source → Lexer → Parser/AST → Semantic Analysis → TAC/Optimization → Execution
   ```

8. **Phase separation:** The Flex lexer produces tokens, the Bison parser constructs the AST, semantic passes validate the AST, and execution happens only after successful validation.

9. **Generated files:** Flex and Bison generated C and header files will be placed in the build directory, separate from handwritten source files.

10. **Compiler architecture:** The scanner and parser will be reentrant. Compiler state will be passed through an explicit context instead of avoidable global variables.

11. **Correctness priority:** Z++ will prioritize a smaller complete language, useful diagnostics, and end-to-end tests over a large number of partially implemented keywords.

12. **Syntax vocabulary:** The current language design uses `cook` for functions, `ngl` for returning a value, `iyk`, `yk`, and `ydk` for if, then, and else, `spill` for input, and `tea` for output. These spellings supersede the earlier proposed `vibecheck`, `nah`, and `yap` names; older examples using those names are historical.

13. **Diagnostics:** Errors should contain a category or code, filename, line, column, highlighted source span, explanation, and a helpful suggestion when one can be determined safely.

14. **Inspectability:** The compiler should be able to display tokens, AST structure, symbol tables, TAC, optimized TAC, and execution output independently.

15. **Dynamic typing:** Z++ variables hold runtime-tagged values. A mutable variable may be assigned values of different runtime types during execution.

16. **No semicolons:** Z++ source code will not use semicolons as statement terminators. Significant newlines will produce a `TOK_NEWLINE` token for the parser.

17. **Block syntax:** Z++ will use `{` and `}` to delimit blocks. Indentation is recommended for readability but does not change program meaning.

18. **Multiline expressions:** In the first version, an expression may continue across lines when it is enclosed in parentheses or brackets. The lexer will ignore newlines while inside those delimiters.

19. **Blank lines:** Empty lines and comment-only lines will not create executable statements or unnecessary parser tokens.

20. **Variable declarations:** `let` declares a variable. All declared variables are mutable, so a variable may later receive a value of the same or a different runtime type. Z++ will not reserve a separate `mut` keyword.

21. **Boolean literals outside functions:** `nocap` is the true literal and `cap` is the false literal outside function bodies. They are rejected inside function bodies, where `green_flag` and `red_flag` are used instead. The lexer returns `TOK_TRUE` for `nocap` and `TOK_FALSE` for `cap`; semantic analysis enforces their scope restriction. `true` and `false` are not reserved words. This scope rule supersedes earlier examples using `nocap` or `cap` everywhere.

22. **Null literal:** `ghost` represents the absence of a value and produces `TOK_NULL`. It is distinct from Boolean false, numeric zero, and empty text. This replaces the proposed `null` spelling and the earlier proposed use of `ghost` for loop-break. The selected loop-break keyword is now `ick` (Decision 48).

23. **Comment delimiters:** `//` begins a single-line comment that ends at the newline or end of file. `**` opens a block comment, and the next `**` closes it; the block may occupy one line or span multiple lines. Comment markers inside strings are ordinary literal content. Comments are skipped while retaining source-location tracking; a newline ending a single-line comment still terminates the preceding statement when significant. An unclosed block comment is a lexical error. The `**` spelling is reserved for comments rather than exponentiation. Decisions 57 and 58 specify non-nesting and significant newlines inside block comments.

24. **String delimiters:** Both single quotes and double quotes delimit text strings. The closing quote must match the opening quote. Both forms produce `TOK_TEXT_LITERAL`; `'A'` is a one-character string, not a character literal. This supersedes the earlier proposed use of single quotes for character literals. Decisions 25 through 28 settle escapes and reject multiline ordinary strings. Interpolation and any separate character-literal syntax remain open.

25. **Custom string escapes:** A single backslash followed by a colon (`\:`) inserts a newline; a single backslash followed by a semicolon (`\;`) inserts a tab. These sequences are decoded inside strings, and the semicolon in `\;` is string content rather than a statement terminator. A single quote can appear unescaped inside a double-quoted string, and a double quote can appear unescaped inside a single-quoted string.

   ```zpp
   tea("Hello\:World")
   tea("Name\;Score")
   tea("It's working")
   tea('He said "hello"')
   ```

26. **Backslash and quote escaping:** `\\` decodes to one literal backslash, `\"` decodes to a double quote, and `\'` decodes to a single quote. Quote escaping follows the familiar C++ convention, while both Z++ quote styles still produce text strings. An unescaped matching quote closes the string; the opposite quote may appear directly. The custom `\:` and `\;` escapes remain the agreed newline and tab spellings.

   ```zpp
   tea("He said \"hello\"")
   tea('It\'s working')
   tea("C:\\Users\\Alex")
   ```

27. **Unknown escapes:** An unsupported string escape is a lexical error. The diagnostic must identify the offending sequence and its source location and list the supported escapes: `\:`, `\;`, `\\`, `\"`, and `\'`. The lexer must not silently discard the backslash or replace the sequence with another value. Conventional `\n` and `\t` spellings are unsupported under the current escape vocabulary.

28. **Single-line string literals:** Ordinary single-quoted and double-quoted strings must close on the same physical source line. An actual line break or end of file before the closing delimiter produces an unterminated-string lexical error. Use `\:` to include a newline in the decoded string value. Backslash-newline continuation is not supported. Parentheses or brackets around an expression do not permit an individual string literal to span physical lines. A separate multiline-string form remains a possible future feature.

29. **Numeric literal formats:** Version 1 will recognize decimal integers (`42`), decimal floating-point literals (`3.14`), scientific notation (`1.5e3`), binary integers (`0b1010`), and hexadecimal integers (`0xFF`). Integer forms produce `TOK_INT_LITERAL`; floating-point and scientific forms produce `TOK_FLOAT_LITERAL`. A leading minus is a separate operator token, so `-42` is tokenized as `TOK_MINUS` followed by `TOK_INT_LITERAL`. An exponent's sign belongs to the numeric literal, as in `1.5e-3`. Exact edge-case spellings, storage limits, and overflow behavior remain to be specified.

   ```zpp
   let count = 42
   let price = 3.14
   let scale = 1.5e3
   let flags = 0b1010
   let mask = 0xFF
   let population = 1000000
   let offset = -42
   ```

30. **No numeric separators:** Underscores are not allowed in numeric literals. This replaces the earlier acceptance of underscore digit separators. Numeric-looking input such as `1_000`, `0b1010_0011`, or `0xFF_A0` must produce a malformed-number lexical error rather than silently ignoring the underscore or accepting the input as separate valid tokens. Underscores remain allowed in identifiers.

31. **Identifier syntax:** Variable and function names must match `[A-Za-z_][A-Za-z0-9_]*`. They begin with an ASCII letter or underscore and continue with ASCII letters, digits, or underscores. Names are case-sensitive, so `score` and `Score` are distinct. Reserved keywords cannot be used as identifiers. Examples of valid names include `_count`, `user_name`, `get_score`, and `score2`. Digit-leading names such as `2score` and non-ASCII names are invalid. Malformed digit-leading input must be diagnosed rather than accepted as an integer followed by an identifier. Valid ordinary names produce `TOK_IDENTIFIER` with their spelling as the semantic value. Unicode identifier support is deferred.

32. **Arithmetic operators:** Version 1 will recognize `+` as `TOK_PLUS`, `-` as `TOK_MINUS`, `*` as `TOK_STAR`, `/` as `TOK_SLASH`, and `%` as `TOK_PERCENT`. Their intended operations are addition, subtraction or unary negation, multiplication, division, and remainder. The parser distinguishes unary negation from subtraction using context; the lexer returns the same minus token for both. `//` starts a single-line comment rather than an integer-division operator, and `**` starts a block comment rather than exponentiation. Exponentiation is planned as the ordinary built-in call `pow(a, b)`, not a reserved keyword. Numeric promotion, division results, remainder rules, string addition, overflow, and division-by-zero behavior remain to be specified.

33. **Comparison operators:** Version 1 will recognize `==` as `TOK_EQ`, `!=` as `TOK_NE`, `<` as `TOK_LT`, `<=` as `TOK_LE`, `>` as `TOK_GT`, and `>=` as `TOK_GE`. Each valid comparison produces a Boolean value, displayed as `nocap` or `cap`. Equality between different runtime types, numeric cross-type comparisons, text ordering, and chained comparisons remain to be specified. The single `=` spelling is separate from equality and will be considered with assignment syntax.

34. **Logical operator spellings:** `++` produces `TOK_AND`, `||` produces `TOK_OR`, and `~` produces `TOK_NOT`. They mean logical AND, OR, and NOT respectively. `++` is not an increment operator, and `~` is not a bitwise-complement operator. The lexer must recognize `++` as one token rather than two plus tokens. Alternative spellings such as `&&`, `!`, `and`, `or`, and `not` are not approved logical operators.

35. **Logical behavior and precedence:** Logical operands must be Boolean values; numbers, strings, and `ghost` are not implicitly converted to Boolean. Logical AND skips its right operand when its left operand is `cap`. Logical OR skips its right operand when its left operand is `nocap`. When the right operand is evaluated, it must also be Boolean. Logical NOT requires a Boolean operand and reverses its value. From higher to lower binding strength, the agreed ordering is NOT, comparisons, AND, then OR. Short-circuit behavior belongs in execution and IR generation; precedence belongs in the Bison grammar, not the lexer. A non-Boolean evaluated operand produces a runtime type error under dynamic typing.

36. **Assignment operators:** Version 1 will recognize `=` as `TOK_ASSIGN`, `+=` as `TOK_ADD_ASSIGN`, `-=` as `TOK_SUB_ASSIGN`, `*=` as `TOK_MUL_ASSIGN`, `/=` as `TOK_DIV_ASSIGN`, and `%=` as `TOK_MOD_ASSIGN`. Plain assignment replaces a variable's value and may change its runtime type. Compound assignments perform the corresponding arithmetic operation and assign the result; their operand compatibility follows the arithmetic runtime rules still to be specified. The lexer must return each compound operator as one token. Which additional assignable targets are supported remains to be decided.

37. **Assignments in conditions:** Assignment expressions are allowed inside conditions. An assignment expression evaluates to its assigned value, so `iyk (ready = nocap) yk { ... }` assigns a Boolean and uses that Boolean as the condition. Conditions require Boolean values with no implicit truthiness: `iyk (score = 10) yk { ... }` performs the assignment but then produces a runtime type error because its result is an integer. The `=` operator remains assignment, while `==` remains equality comparison. Assignment placement within compound conditions remains to be specified.

38. **Restricted assignment contexts:** Assignments are permitted as standalone statements and in conditions. Chained assignment such as `a = b = 10` is rejected. Assignment expressions in other contexts, such as function arguments, arithmetic expressions, or declaration initializers, are also rejected. Declaration initialization such as `let a = 10` remains valid; its `=` introduces the initializer rather than a nested assignment expression. These restrictions belong in the Bison grammar and do not require additional lexer tokens.

39. **Punctuation tokens:** Version 1 will recognize `(` as `TOK_LPAREN`, `)` as `TOK_RPAREN`, `{` as `TOK_LBRACE`, `}` as `TOK_RBRACE`, `[` as `TOK_LBRACKET`, `]` as `TOK_RBRACKET`, and `,` as `TOK_COMMA`. Parentheses delimit calls, conditions, and grouped expressions; braces delimit blocks; brackets delimit list literals and indexing; commas separate arguments and list elements. Decisions 63 through 65 settle trailing commas, empty forms, and mixed-type lists. Other collection runtime behavior remains open. Parentheses and brackets suppress significant newlines as previously agreed, while block braces do not.

40. **Functions and return:** `cook` declares a function and produces `TOK_COOK`. `ngl` returns a value from the current function and produces `TOK_RETURN`; it replaces the proposed `drop` spelling. The initial syntax is `cook name(a, b) { ... }` with unannotated parameters and no required return-type annotation. A value-returning statement is `ngl expression`, terminated according to the newline rules. Argument values are dynamically typed; operations validate their operand types at runtime. Bare return, implicit return values, default parameters, and variadic parameters remain to be decided.

   ```zpp
   cook add(a, b) {
       ngl a + b
   }

   let result = add(10, 20)
   ```

41. **No-value functions:** A function with no value-returning `ngl` finishes at its closing brace and produces no usable value. It does not implicitly return `ghost`. Calling such a function as a standalone statement is valid; assigning its result or using it where a value is required is a compile-time semantic error when the called function is statically known. This rule does not prevent dynamic typing of values returned by other functions. Handling functions with partially returning paths, bare `ngl`, and calls through dynamically selected function values remains to be specified.

   ```zpp
   cook greet(name) {
       tea("Hello", name)
   }

   greet("Alex")                 // Valid standalone call
   let result = greet("Alex")    // Compile error: function returns no value
   ```

## Further confirmed decisions

42. **Conditional keywords:** `iyk` means if and produces `TOK_IF`; `yk` means then and produces `TOK_THEN`; `ydk` means else and produces `TOK_ELSE`. These replace the earlier proposed `vibecheck` and `nah` spellings. Blocks continue to use braces. The intended shape is `iyk (condition) yk { ... } ydk { ... }`; exact placement and newline rules for `yk` and `ydk` remain to be discussed.

43. **Function-scoped Boolean flags:** Unquoted `green_flag` means true and unquoted `red_flag` means false, and both are usable only inside a function body. They may appear in returns and other expressions within that body. `ngl green_flag` returns true, and `ngl red_flag` returns false. Their use outside a function is a compile-time semantic error. The lexer recognizes them everywhere as reserved tokens `TOK_GREEN_FLAG` and `TOK_RED_FLAG`; semantic analysis enforces the function-body restriction. Quoted `"green_flag"` and `"red_flag"` remain ordinary strings. Conversely, `nocap` and `cap` are usable only outside function bodies. These spellings all represent the same two runtime Boolean values; their scope restriction applies to literal syntax, not to passing, returning, or reading Boolean values through variables.

44. **Else-if keyword:** `iyak` means else-if and produces `TOK_ELSE_IF`. It extends an `iyk` conditional with another condition. The intended shape is `iyak (condition) yk { ... }`, before an optional final `ydk` block. Exact newline rules remain to be discussed.

45. **While-style loops:** `grind` produces `TOK_WHILE` and introduces a loop in the form `grind (condition) { ... }`. The condition must evaluate to a Boolean. It is checked before each iteration; the body repeats while the condition is true. This replaces the earlier proposed generic `loop` spelling for while-style loops.

46. **For-loop syntax:** `bet` produces `TOK_FOR` and uses the range/collection iteration form `bet (name in iterable) { ... }`. `in` is a reserved keyword producing `TOK_IN`. `range` is an ordinary built-in function name producing `TOK_IDENTIFIER`, not a reserved keyword. The selected example is `bet (i in range(0, 5)) { ... }`. The comma-separated C-style initialization/condition/update header is not part of the approved initial syntax. Range boundaries, default arguments, steps, supported iterables, and loop-variable scope remain to be discussed.

47. **Range behavior:** `range(stop)` starts at zero with a step of one; `range(start, stop)` uses a step of one; `range(start, stop, step)` uses the explicit step. The start is included and the stop is excluded. Positive steps advance while the current value is less than the stop; negative steps advance while it is greater than the stop. A direction that cannot reach the stop produces an empty range. A zero step produces a runtime error. Examples: `range(5)` yields 0 through 4; `range(2, 5)` yields 2, 3, 4; `range(0, 6, 2)` yields 0, 2, 4; `range(5, 0, -1)` yields 5, 4, 3, 2, 1. Argument type requirements, representation, and overflow handling remain to be specified.

48. **Loop control:** `ick` means break and produces `TOK_BREAK`; it exits the nearest enclosing loop. `ship` means continue and produces `TOK_CONTINUE`; it skips the remainder of the current iteration and proceeds to the next iteration of the nearest enclosing loop. For `grind`, that means rechecking the condition; for `bet`, it means requesting the next iterable value. These statements are valid only within a loop in the current function or top-level context; a function called from a loop cannot use them to control the caller's loop. Invalid placement produces a compile-time semantic error. These spellings replace all earlier proposed break and continue names.

49. **Input and output names:** `spill(...)` is the input function and `tea(...)` is the output function. `tea` replaces the proposed `yap` spelling. Exact input return behavior, accepted arguments, output formatting, end-of-input handling, and whether these names are reserved keywords or ordinary built-in identifiers remain to be discussed.

50. **Input returns text:** On a successful read, `spill()` returns a text string rather than automatically guessing a Boolean or numeric type. Numeric input requires an explicit conversion, for example `let age = int(spill("Your age? "))`. Conversion failure behavior, whitespace handling, and end-of-input behavior remain to be decided. The example approves the use of `int(...)` for explicit integer conversion; its full conversion rules remain open.

51. **Output formatting:** `tea(...)` accepts multiple arguments and writes their displayed values consecutively in argument order. It inserts no automatic spaces, separators, or trailing newline. Users supply spaces explicitly in strings and newlines using `\:`. Zero arguments are allowed; `tea()` writes nothing, and `tea("\:")` writes a blank line. Exact display rules for non-text values, output failure handling, and the call's no-value return contract remain to be specified.

   ```zpp
   tea("Score:", 95)          // Prints Score:95 with no trailing newline
   tea("Score: ", 95, "\:") // Prints Score: 95 followed by a newline
   tea()                     // Writes nothing
   tea("\:")                // Writes a blank line
   ```

52. **Optional input prompt:** `spill()` reads input without displaying a prompt. `spill(prompt)` accepts one text prompt, writes it exactly as supplied with no automatic spaces or newline, then reads input. Both forms return text on a successful read. More than one argument or a non-text prompt is invalid; argument-count validation and dynamic operand checks follow the compiler/runtime model. The prompt must be flushed before waiting for interactive input so users can see it immediately. Input line-ending removal and end-of-input behavior remain to be decided.

   ```zpp
   let name = spill("Your name? ")
   let answer = spill()
   ```

53. **Wait for non-blank input:** `spill()` waits for a submitted line containing at least one non-whitespace character. Empty lines and lines containing only whitespace, including spaces or tabs, do not return a value; the function continues reading. The line's ending newline is removed from accepted input, but its other characters, including leading, internal, and trailing spaces, are preserved. Blankness checking must not trim or otherwise modify accepted text. End-of-input is handled separately from a blank submitted line according to Decision 54.

54. **Input exhaustion:** If `spill()` reaches end-of-input before obtaining a non-blank line, it raises a runtime error such as `spill() reached end of input`. It must not return empty text or `ghost`, and it must not retry indefinitely after end-of-input. A final non-blank line without a trailing newline is still valid input. The error should include the source location of the call.

55. **Built-in identifiers:** `spill`, `tea`, `range`, and `int` are ordinary built-in function names, not reserved keywords. The lexer returns `TOK_IDENTIFIER` with the name's spelling for each, and the normal function-call grammar parses their calls. Name resolution supplies the corresponding built-in function. Built-in names are protected according to Decision 56. Future optional type annotations must be designed consistently with `int` being an identifier rather than a reserved type keyword.

56. **Protected built-in bindings:** User declarations cannot replace or shadow built-in names in any scope. This includes variable declarations, function declarations, parameters, and loop-variable bindings. Assignments cannot overwrite built-in bindings either. Violations produce a compile-time semantic error identifying the protected name, such as `'tea' is a built-in name`. The lexer continues to recognize these names as `TOK_IDENTIFIER`; symbol resolution and binding checks enforce the restriction.

57. **Non-nesting block comments:** Block comments do not nest. Once `**` opens a comment, the next `**` closes it, regardless of the text between the delimiters. Quotes and `//` inside a block comment have no special meaning. An end-of-file before the closing marker produces an unterminated-block-comment lexical error.

58. **Newlines in block comments:** Physical newlines inside block comments preserve the same statement-boundary behavior as newlines outside comments. If a pending statement needs termination and the scanner is not inside parentheses or brackets, a newline in the comment produces a significant `TOK_NEWLINE`. Newlines inside parentheses or brackets remain suppressed. Blank/comment-only lines do not create unnecessary newline tokens. The scanner stays in its block-comment state until the closing `**` even when it returns a significant newline token, and all comment text still updates source locations. A block comment on one line introduces no newline of its own.

59. **Final statement at end-of-file:** A complete final statement is valid even without a physical trailing newline. At end-of-file, if an ordinary statement terminator is pending and no open delimiter or unterminated literal/comment prevents completion, the scanner supplies one synthetic `TOK_NEWLINE`, then returns Bison's end-of-input value `0`. It must not repeatedly emit synthetic newlines or add one when no statement needs termination. Unterminated strings, block comments, or delimiters remain errors; a synthetic newline does not make incomplete syntax valid.

60. **Conditional header and branch newlines:** Conditional headers and their braces may use one line or multiple lines. Optional newlines are allowed between `iyk` or `iyak` and its parenthesized condition, between the closing parenthesis and `yk`, between `yk` and the opening block brace, between a branch's closing brace and its following `iyak` or `ydk`, and between `ydk` and its opening block brace. The Bison grammar accepts these newlines in the relevant positions; the lexer must not globally discard statement-terminating newlines to support this layout. Braces remain required, and `yk` remains required after an `iyk` or `iyak` condition.

   ```zpp
   iyk (ready)
   yk
   {
       tea("Ready")
   }
   ydk
   {
       tea("Not ready")
   }
   ```

61. **Final statement before a closing brace:** A closing block brace may terminate the final simple statement in its block without a preceding physical newline. This allows `cook answer() { ngl 42 }` and `iyk (ready) yk { tea("Ready") }`. The parser recognizes the closing brace as the block boundary; it must not require an artificial source newline before it. Multiple simple statements still require newline separation, so `tea("A") tea("B")` is invalid. An incomplete statement before `}` remains a syntax error.

62. **Function and loop brace placement:** The opening brace of a `cook`, `grind`, or `bet` block may appear on the header line or after intervening newlines. The Bison grammar accepts optional newlines between the completed header's closing parenthesis and its opening brace. Braces remain required, and ordinary statements inside the block still follow the existing termination rules.

   ```zpp
   cook answer()
   {
       ngl 42
   }

   bet (i in range(3))
   {
       tea(i, "\:")
   }
   ```

63. **Trailing commas:** One optional trailing comma is allowed after the last element of a non-empty function-call argument list, function parameter list, or list literal. Examples include `tea("Hello", name,)`, `cook add(a, b,) { ngl a + b }`, and `[80, 90, 100,]`. The comma is the existing `TOK_COMMA`; the Bison grammar handles the optional final comma. A leading comma, repeated commas, or a comma without any element is not valid trailing-comma syntax. This approval does not change the individual functions' argument-count requirements.

64. **Empty lists and parameter lists:** An empty list literal `[]` is valid and requires no type annotation under dynamic typing. A function may have no parameters, as in `cook greet() { ... }`, and a zero-argument call uses `greet()`. These forms use the existing punctuation tokens. Individual callables still enforce their argument-count requirements; an empty call is valid only when the callable accepts zero arguments. Empty forms contain no comma.

65. **Mixed-type lists:** List literals may contain elements of different runtime types, as in `[42, "hello", nocap, ghost]` outside a function. Each element retains its own runtime type; the runtime must not coerce all elements to one common type. Boolean literal spelling still follows its scope restriction, so inside a function use `green_flag` and `red_flag` where appropriate. List mutation, indexing rules, storage representation, and iteration behavior remain to be specified.

66. **Class-style object model:** Z++ will add object-oriented behavior modeled on C++ classes. A class-like definition is called a `club` in Z++. The keyword `club` and its grammar are not yet in the implemented lexer or parser. The exact syntax of declarations, construction, fields, and methods remains open.

67. **Access modifiers:** Clubs will support `public`, `private`, and `protected` access. They use C++-style section labels, such as `public:`, that set the visibility of following declarations until the next access label. Inheritance access follows Decision 73. These words and the colon punctuation have not yet been added to the lexer.

68. **Member terminology:** A `member` is Z++'s name for an object: an individual instance created from a `club`. Fields and methods declared inside a club remain distinct from the member instance.

69. **Member creation:** Use the existing `let` declaration to bind a newly created member. The selected basic form is `let alex = Player()`, where `Player` is a club name. `member` is terminology, not an additional declaration keyword. Constructor signatures, argument passing, and member access remain to be designed.

70. **Default club visibility:** A field or method declared in a `club` before any access label is `private`, following the default of a C++ `class`. C++-style `public:`, `private:`, and `protected:` labels change visibility for subsequent declarations within the same club.

71. **Multiple inheritance:** The user's selection of the “C++ version” means a club may inherit from multiple parent clubs, as well as from a single parent. Clubs use the C++-style inheritance header `club Gamer : public Player, public Streamer { ... }`. A colon introduces the comma-separated parent list, and each parent has its own inheritance access label. Decisions 72 and 73 define inheritance access. Conflicting inherited names, repeated ancestors (diamond inheritance), and virtual inheritance remain to be designed. This decision does not adopt every C++ object-model rule automatically.

72. **Default inheritance access:** A parent club listed without an inheritance access label uses private inheritance. For example, `club Gamer : Player { ... }` has the same inheritance access as `club Gamer : private Player { ... }`. This default applies independently to each parent in a multiple-inheritance list and is separate from the default visibility of fields and methods inside a club.

73. **Inheritance access rules:** Follow the C++ access mapping for inherited declarations. Public inheritance preserves the parent's public declarations as public and protected declarations as protected. Protected inheritance makes both groups protected. Private inheritance makes both groups private. The parent's private fields and methods are inaccessible directly from the child in every mode; methods of the parent retain access to their own private declarations. Instance access, name lookup, and any future friend mechanism still need separate rules.

74. **Club field and method declarations:** Declare fields with `let` and methods with `cook`, retaining Z++'s existing variable and function declaration style. Example declarations inside a club are `let score = 0` and `cook greet() { tea("Hello", "\:") }`. Fields and methods obey the club's current access section, and ordinary declarations keep their normal newline separation. Field initialization timing, method receivers, name resolution, and constructors remain to be designed.

75. **Constructor syntax:** A constructor declared inside a club uses the club's own name followed by its parameter list and brace-delimited body, without `cook`. For example, `Player() { tea("Member created", "\:") }` is a constructor declaration inside `club Player`. A creation expression such as `Player()` automatically invokes the matching constructor and creates a member. Constructor access, parameters, overloads, default construction, parent construction, and initialization order still need rules.

76. **Constructor return restriction:** Any `ngl` statement inside a constructor is a compile-time error, whether it includes an expression or is bare. The constructor initializes the newly created member and completes at its closing brace. On successful construction, the member-creation expression supplies the new member; the constructor does not return a user-selected value. Error propagation and failed-construction cleanup remain to be designed.

77. **Current-member receiver:** Use `ts` as the name for the current member inside its constructors and instance methods. It replaces the proposed `this` spelling. The selected access form is `ts->score`, for example `ts->score = starting_score` in a constructor. This receiver syntax does not by itself define a general pointer or manual-memory feature. Receiver binding, allowed contexts, and access through other member variables remain to be specified. `ts` and `->` have not yet been added to the lexer.

78. **Dot access through member expressions:** Access a member's fields and methods with dot syntax, such as `alex.score = 20` and `alex.greet()`, after a declaration such as `let alex = Player(10)`. Access control applies to lookup: public declarations may be used by outside code, while private and protected declarations require the appropriate club context. `ts->field` remains the selected current-member spelling inside constructors and methods. Exact lookup, receiver, and dynamic access-error rules remain to be specified. Dot punctuation has not yet been added to the lexer.

79. **Implicit default constructor:** If a club declares no constructor, provide an automatic public constructor accepting zero arguments. Construction uses the club's field initializers; their evaluation order and interaction with parent construction still need rules. Declaring any explicit constructor suppresses this automatic constructor, so only the declared constructors are available for that club. For example, a club with a field `let score = 0` and no explicit constructor can be instantiated with `let alex = Player()`.

80. **Constructor overloading by argument count:** A club may declare multiple constructors with different numbers of explicit parameters. A construction call selects the constructor whose parameter count exactly matches the supplied argument count. For example, `Player()`, `Player(score)`, and `Player(score, name)` are distinct constructor signatures. Two constructor declarations in the same club with the same parameter count are a compile-time error, regardless of their parameter names; runtime argument types do not distinguish overloads. This selects fixed-arity overloads rather than the proposed single-constructor/default-parameter approach. Access checks and the diagnostic phase for a call with no matching constructor remain to be specified.

81. **Method overloading by argument count:** A club may declare multiple methods with the same name when their explicit parameter counts differ. For example, `cook greet() { tea("Hello") }` and `cook greet(name) { tea("Hello ", name) }` are separate overloads. A call selects by method name and supplied argument count; runtime argument types do not distinguish overloads. Two methods declared in the same club with the same name and parameter count are a compile-time error. Matching signatures inherited from parents require separate overriding, hiding, and ambiguity rules, which remain open. This decision applies to club methods and does not yet define overloading for standalone functions.

82. **Explicit method overriding:** Support a C++-style virtual/override mechanism using `meta` and `remix`. `meta` before `cook` marks a method as overridable, as in `meta cook greet() { tea("Hello") }`. `remix` after the parameter list checks that the child method overrides a compatible inherited overridable method, as in `cook greet() remix { tea("Yo") }`. With the current overload model, the matching signature uses the method name and explicit parameter count. The spellings `virtual`, `override`, and the earlier suggestion `remixable` are not approved Z++ keywords. Dispatch, hiding, access-related details, and multiple-parent ambiguity still need rules. Neither `meta` nor `remix` has been added to the lexer yet.

83. **Optional override marker:** `remix` is optional. A child method with a compatible signature still overrides an inherited `meta` method when `remix` is omitted. When present, `remix` validates that a compatible inherited overridable method exists; otherwise the declaration is a compile-time error. Omitting `remix` does not require repeating `meta` merely to override the inherited method. Method dispatch and ambiguity rules remain to be specified.

84. **Inherited overridable status:** An override of a `meta` method remains overridable by further descendant clubs, even if that override omits both `meta` and `remix`. For example, in a `Player` -> `Gamer` -> `EliteGamer` inheritance chain, overriding a `meta` method in `Gamer` preserves its overridable status for `EliteGamer`. Signature compatibility continues to use method name and explicit parameter count. Dispatch and multiple-parent ambiguity remain separate open rules.

85. **Per-member field initialization:** Evaluate a club's instance-field initializer expressions separately for each newly created member, before executing that club's constructor body. In particular, a field declared as `let items = []` creates a separate list for each new member rather than one list shared by every instance. This also applies when the automatic zero-argument constructor is used. Parent construction order, ordering among fields, initializer scope, and reference-sharing behavior for other initializer expressions remain to be specified.

86. **Ordinary construction order:** For ordinary non-virtual inheritance, construct each direct parent club in the order listed in the club's inheritance header. Each parent follows its own construction sequence. After parent construction, initialize the current club's fields in their declaration order, then run the current club's constructor body. This order also governs automatic default construction. Shared ancestors, virtual inheritance, parent argument syntax, and failed-construction cleanup remain separate decisions.

87. **Parent-constructor initializer lists:** Use C++-style constructor initializer-list syntax to supply parent-constructor arguments. For example, inside `club Gamer : public Player`, the constructor `Gamer(score) : Player(score) { ... }` constructs the parent part using `Player(score)` before the `Gamer` body runs. Multiple parent-constructor entries are comma-separated after the colon. Actual construction order follows Decision 86, rather than the written order of initializer-list entries. Rules for omitted parents, duplicate or invalid entries, field entries, access checks, and initializer-expression scope remain open.

88. **Omitted-parent default construction:** A direct parent omitted from a constructor's initializer list is initialized using its accessible zero-argument constructor. If that constructor does not exist or is inaccessible from the child club, the child construction is a compile-time error. The same requirement applies when a child uses an automatic zero-argument constructor. This does not silently skip parent initialization or supply argument values. Constructor visibility details and the exact diagnostic point for an invalid automatic constructor remain to be specified.

89. **Member value copying:** Use C++-style value-copy behavior when assigning a member value to another variable. For example, after `let alex = Player(10)`, `let sam = alex`, and `sam.score = 20` (with a public `score` field), `alex.score` remains 10 and `sam` is a separate member. This selects copying rather than making both variables aliases of the same member. Copy rules for inherited state, nested members, list fields, identity, custom copy operations, parameter passing, and return values remain to be specified; this decision does not imply an unrestricted deep-copy algorithm.

90. **Copying list fields:** Copying a member also copies its list-field values into separate list containers, preserving their current contents. For a public `items` field, after `let sam = alex`, assigning `sam.items[0]` does not replace `alex.items[0]`. This specifies list-container independence; recursive copying of mutable elements such as nested lists or nested members, shared-reference fields, and cycles still need rules.

91. **Member arguments passed by value:** Passing a member as an explicit argument to a function supplies a value copy to the corresponding parameter by default. Changes to that parameter's own fields do not change the caller's original member. For example, `cook update(player) { player.score = 99 }` called with `alex` changes the parameter copy, leaving `alex.score` unchanged (assuming access is permitted). The member-copy rules, including separate list-field containers, apply to this copy. Decision 92 handles the implicit `ts` receiver; reference-parameter syntax remains to be specified.

92. **Method receiver refers to the actual member:** In an instance-method call such as `alex.set_score(20)`, the implicit `ts` receiver refers to `alex` itself. Assigning `ts->score = value` inside that method changes the field in the actual receiving member. The receiver is not a parameter value copy. This is distinct from Decision 91's rule for explicit member-valued arguments. Receiver rebinding and reference parameters remain to be specified; Decision 93 handles member-valued returns, including returning the receiver.

93. **Member return values:** A member-valued `ngl` produces a value copy. For example, `cook snapshot() { ngl ts }` inside a club returns an independent member value; after `let sam = alex.snapshot()`, changes to `sam`'s own fields do not change `alex`'s fields. Existing member-copy rules, including separate list-field containers, apply. Constructor return restrictions remain unchanged: `ngl` is forbidden in constructors. Recursive aggregate copying, reference-valued returns, and permitted copy-elision optimizations remain to be specified.

94. **Reference-parameter spelling:** Support explicit reference parameters using `$` before the parameter name, replacing the proposed `&` marker. For example, `cook update($player) { player.score = 99 }` called as `update(alex)` updates the original receiving argument's member field, assuming access is permitted. Inside the body, the parameter name is used without `$`; the call site does not need a reference marker. Unmarked member-valued parameters retain their ordinary value-copy behavior. Whole-parameter assignment, eligible argument targets, support for non-member values, lifetime/escape rules, and interactions with overload matching remain open. `$` has not yet been added to the lexer.

95. **Reference parameters alias caller storage:** A reference parameter aliases the caller's argument storage rather than holding a member value copy. Assigning a whole value through the parameter writes to that caller storage; it does not rebind the parameter to a different target. For example, `cook reset($player) { player = Player(0) }` called with `reset(alex)` replaces the value held by `alex` with a member whose score is 0. Field updates through the parameter likewise affect the member stored in the target. Normal value-assignment rules still apply to member values being written. Eligible non-variable targets, permitted value categories, lifetime, and escape behavior remain open.

96. **Writable reference arguments:** A `$` parameter may bind to an existing writable variable, an accessible writable field of a stored member, or an existing writable list element. For example, `update(alex)`, `update(team.leader)`, and `update(players[0])` may bind such targets, subject to visibility and valid indexing. Literals, temporary construction results such as `Player(10)`, and other non-writable expressions cannot bind. The target must belong to existing storage rather than a temporary base expression. Protected built-in bindings remain non-writable. Compile-time versus runtime checks and target lifetime/stability still need implementation rules.

97. **Reference parameters accept all value categories:** A `$` parameter may alias writable storage holding any supported runtime value category, including numbers, text, Booleans, null, lists, and club members. Writes follow the normal dynamic-typing rules, so assigning through the parameter may change the type stored in its caller's target. For example, `cook set_zero($value) { value = 0 }` sets the caller's target to integer zero. The fixed argument-count overload rules continue to apply: `$` changes argument passing and does not add a new overload-selection key. Reference-target stability, lifetime, and escape rules remain open.

98. **Fixed declared member fields:** A member has only instance fields declared by its club or inherited from parent clubs. Assignment does not add new fields dynamically. For example, `alex.nickname = "Sam"` is invalid unless a `nickname` field is declared and accessible. Declared field values remain dynamically typed and may change their runtime type through valid assignment. Inherited-name ambiguity, field hiding, duplicate declarations, and compile-time versus runtime missing-field diagnostics remain to be specified.

99. **Qualified inherited access and ambiguity:** If inherited-name lookup is ambiguous between parent clubs, report an access error rather than selecting a parent automatically. Support C++-style parent qualification with `::`, such as `alex.Player::level` and `alex.Streamer::level`, to select a particular inherited field. Qualification also applies to inherited methods, subject to overload and dispatch rules still to be finalized. Access restrictions continue to apply. Repeated ancestor paths, hiding by child declarations, and the diagnostic phase for dynamically typed receivers remain open. `::` has not yet been added to the lexer.

100. **C++-style diamond inheritance:** Follow C++'s ordinary and virtual inheritance distinction. Distinct ordinary inheritance occurrences of an ancestor produce separate ancestor parts in the most-derived member. Virtual inheritance shares a single ancestor part of the given club across virtual paths in that member. A mixed graph may contain both the shared virtual part and separate ordinary parts; virtual inheritance does not merge ordinary occurrences automatically. This follows the user's instruction to handle diamonds like C++. The virtual-inheritance marker spelling, virtual-base construction order and responsibility, inherited lookup details, and final-overrider conflicts remain to be designed. Reference: [C++ draft, multiple base classes](https://eel.is/c++draft/class.mi).

101. **Virtual-inheritance spelling:** Use `meta` in the parent specification to mark virtual inheritance, as in `club Left : meta public Root {}` and `club Right : meta public Root {}`. With `club Child : public Left, public Right {}`, a Child member has one shared virtual Root part. This reuses `meta` in a distinct grammar context from overridable method declarations. The approved marker order is `meta` followed by the inheritance access label and parent club name. Omitted access labels retain the private default from Decision 72. Virtual-base construction responsibility, initializer-list checks, and lookup/dispatch rules remain to be specified.

102. **Most-derived construction of virtual ancestors:** The most-derived club's constructor chooses the arguments for each shared virtual ancestor and constructs that ancestor exactly once, before ordinary direct-parent construction. A constructor initializer list may therefore name an indirect virtual ancestor, as in `Child(value) : Root(value), Left(), Right() { ... }` when Root is the shared virtual ancestor. While constructing Child, Root initializer entries in the Left and Right constructors are skipped rather than constructing Root again; when Left is created as a complete member, its own Root initializer runs. This follows the approved C++ model. Ordering among multiple virtual ancestors, omitted virtual-ancestor entries, initializer-list validation, and cleanup still need explicit rules. Reference: [C++ draft, initializing bases and members](https://eel.is/c++draft/class.base.init).

103. **Field entries in constructor initializer lists:** A constructor initializer list may initialize fields declared directly in its own club, using syntax such as `Player(value) : score(value) {}` for a field declared as `let score = 0`. An explicit field entry supplies that field's initial value and skips its declaration initializer, including any side effects of that skipped expression. Fields still initialize in declaration order, regardless of initializer-list entry order. A field not explicitly listed uses its declaration initializer. Rules for duplicate or invalid entries, declaration-initializer requirements, initializer-expression scope, and access to not-yet-initialized fields remain open.

104. **Destructor support and spelling:** Clubs may declare a cleanup destructor using `~ClubName()` with a brace-delimited body and without `cook`, for example `~Player() { tea("Player cleaned up", "\:") }` inside `club Player`. The destructor runs when the member's lifetime ends. The existing `~` spelling remains logical NOT in expression contexts; the destructor declaration is distinguished by its club-declaration grammar context. Exact lifetime-ending events, destruction order, access rules, return restrictions, virtual destructors, and failed-construction cleanup remain to be decided. Destructor parsing and runtime behavior are not implemented yet.

105. **Automatic cleanup of local members on scope exit:** A local member is destroyed when execution leaves its owning brace-delimited scope, whether through normal completion or a control-flow exit such as `ngl`, `ick`, or `ship`. Only scopes actually exited by that control-flow operation are cleaned up; members in enclosing scopes that remain active are not destroyed. For example, the local member in `cook play() { let alex = Player() }` is cleaned up when the function body ends. Cleanup applies to successfully constructed local members. A `$` reference parameter aliases caller storage and does not own or destroy the caller's member merely because the called function returns. Destruction order, replacement of dynamically typed stored values, temporaries, aggregate ownership, and failed-construction/error cleanup remain to be specified. This rule is planned, not implemented.

106. **Reverse construction order for local cleanup:** When an exited scope owns multiple live local members, destroy them in reverse order of their successful construction. For example, if `alex` is constructed before `sam` in the same scope, scope-exit cleanup destroys `sam` before `alex`. This applies to the normal and control-flow scope exits approved in Decision 105. It does not yet define cleanup order within an individual member, or the lifecycle of a value replaced through assignment; those require separate rules. This rule is planned, not implemented.

107. **Destructor body runs before owned-part cleanup:** During destruction of a member or parent part, run that club's destructor body before cleaning up its own fields and parent parts. Those fields and parent parts remain available to the destructor body through `ts`, subject to normal access restrictions. After the body completes, automatic cleanup of those owned parts proceeds; its ordering remains to be decided. This rule does not yet define virtual method dispatch during destruction, destructor failures, or whether references may escape the destructor. This rule is planned, not implemented.

108. **Field destruction order:** After a club's destructor body and its body-local cleanup finish, destroy its own field values in reverse declaration order, before its ordinary parent parts. Member-valued fields run their own destructors; list values recursively release their owned elements. This records the user's latest explicit approval.

109. **Parent and shared-ancestor destruction:** Destroy ordinary direct parent parts in reverse inheritance-header order, each following its own body/field/parent cleanup. Only the complete member's cleanup destroys shared virtual ancestors, once each, after all ordinary parent parts and in reverse virtual-construction order. Intermediate parent destructors must not destroy a shared ancestor again. Destruction follows the structural order established for initialization, not initializer-list spelling. See [C++ draft: destructors](https://eel.is/c++draft/class.dtor).

110. **Destructor declaration contract:** Permit at most one destructor per club, named exactly `~ClubName()`, with no parameters and no `cook`. Any `ngl` inside it is a compile-time error, including bare `ngl`; completion is at the closing brace. An omitted destructor supplies an automatic public empty body, while still cleaning up owned fields and parents. For the initial Z++ OOP version, an explicitly declared destructor must be public; private/protected destructors and explicit destructor calls are deliberately excluded to keep automatic ownership safe and predictable.

111. **Safe complete-member destruction and lifecycle dispatch:** Automatic destruction always starts from the stored complete member's actual club, including through `$` aliases. It never destroys only a parent slice. Destructor cleanup is automatically polymorphic; optional `meta ~ClubName()` documents that fact but is not required. `remix` is reserved for ordinary methods, not destructors. During constructor/destructor execution, calls on the member being initialized/destroyed dispatch only within the currently active club and its ancestors, not into not-yet-initialized or already-destroyed descendants. Ordinary calls on other live members are unaffected. This lifecycle dispatch borrows the [C++ construction/destruction rule](https://eel.is/c++draft/class.cdtor); automatic polymorphic cleanup without a required marker is a Z++ safety choice.

112. **Construction failures and runtime-error cleanup:** Track successful initialization steps. If construction fails, clean up completed fields and parent parts in reverse completion order, including completed virtual ancestors once, but do not run the destructor body of the part whose constructor failed. A managed runtime error unwinds active scopes and releases owned values. If a destructor fails, stop that body, continue remaining automatic cleanup, report secondary cleanup errors without replacing the primary error, and terminate execution with failure. No catch/throw syntax is added. Cleanup is not guaranteed after an operating-system kill, a process crash, or an unrecoverable allocation failure.

113. **Lifetimes beyond local variables:** Value parameters own their copies until the call ends; `$` parameters do not own their targets. Top-level stored values are cleaned up in reverse storage-registration order when execution ends. Unowned expression temporaries live until the containing statement/condition evaluation ends and are released in reverse creation order. A fresh temporary transferred into a binding, field, list slot, or return-result owner is not also destroyed as an abandoned temporary. Evaluate and preserve a returned value before cleaning up the callee. No optimization may remove an observable copy's destructor behavior.

114. **Replacement assignment:** Resolve a writable target once, prepare the right-hand value, and validate lifetime/borrow restrictions before replacing the old value. Successful replacement destroys the old owned member, even when the new runtime type is different. If preparing the value fails, replacement does not destroy the old value, although other right-hand-side effects are not rolled back. Direct assignment of a storage location to itself is a no-op. Failure while destroying the old value aborts the assignment and triggers managed cleanup; it does not resume ordinary execution. Replacing a value does not change its owning scope-slot cleanup position.

115. **Recursive value ownership and copying:** Extend Decisions 89–93 to a finite owned-value tree: copying members copies their complete actual club, all ordinary parent parts, each shared virtual ancestor once, and recursively copies nested members and list elements. Lists use the same value-copy rule at storage, ordinary parameter, and return boundaries; list cleanup releases elements from last to first. Immutable text may share an internal buffer without sharing mutable behavior. Copies do not rerun constructors or field initializers, but own independent cleanup. Reading/navigating a field for lookup does not itself create an owning copy. Copying/escaping a member currently under construction or destruction is an initialization/lifetime error, preventing incomplete copies and resurrection. No reference fields, first-class reference values, cyclic ownership, custom copy/move operations, parent slicing, or user-defined assignment operators are included initially.

116. **Reference lifetime and escape:** `$` is exclusively a parameter-passing marker. A reference aliases a stable caller storage cell for the duration of the call and may be forwarded to another `$` parameter. Reading, returning, or storing its value performs normal value copying; it cannot store or return the alias itself. No closures or detached bound-method values may capture a receiver/reference initially. `ts` cannot be rebound or used as a `$` argument itself, though accessible writable fields such as `ts->score` can be reference arguments. References never become dangling raw C pointers.

117. **Borrow stability:** While a field/list-element reference is active, prevent replacing/destroying its owning ancestor member/list or structurally changing a containing list. Writes to the referenced cell itself remain allowed and follow Decision 114; whole-variable references may change the variable's runtime type. Multiple aliases of the same stable cell are allowed. An active method receiver prevents replacement/destruction of that member or its owning ancestors, but permits ordinary field changes. Violations are runtime borrow errors; release borrow guards on normal and error exits. The runtime must validate owner identity and lifetime on every reference use rather than retaining raw addresses into reallocatable arrays.

118. **Club declaration and inheritance validation:** Clubs are top-level named declarations collected before body checking. Their names are immutable callable constructor bindings, cannot collide with top-level declarations/protected built-ins, and cannot be shadowed. Unknown parents, inheritance cycles, or listing the same direct parent twice are compile-time errors. Repeated ancestors through distinct branches remain valid under Decisions 100–101. Duplicate own fields, a field/method name collision in the same club, or duplicate method/constructor arities are errors. Fields and methods are resolved from the complete club declaration, not executed as declaration statements.

119. **Complete virtual initialization order:** Schedule virtual ancestors using depth-first, left-to-right inheritance traversal, initializing their virtual dependencies first and each virtual club once. Then initialize ordinary direct parent parts in header order, own fields in declaration order, and the constructor body. A virtual ancestor omitted by the most-derived constructor requires an accessible zero-argument constructor. Parent virtual entries ignored in this context do not evaluate their argument expressions. The shared virtual and separate ordinary occurrences of the same club remain different parts. Reference: [C++ draft: initializing bases and members](https://eel.is/c++draft/class.base.init).

120. **Constructor access and initializer-list checks:** Constructor declarations follow their public/private/protected section. Outside code requires public construction; a child may invoke an accessible protected parent constructor, not a private one. Explicit constructors are checked for valid parent initialization at declaration analysis. An implicit zero-argument constructor that cannot initialize its dependencies is unavailable; a known call diagnoses that cause at compile time. Initializer entries may name only an own direct field, a direct parent, or a reachable virtual ancestor. Duplicate entries, ambiguous targets, inherited-field entries, and wrong constructor arities are compile-time errors. Field entries take exactly one value. Constructor delegation and inherited constructors are excluded initially.

121. **Field defaults and initializer-expression scope:** Allow a club field declaration `let name` without an initializer; its default value is `ghost`. An explicit constructor field entry still replaces that default. Declaration initializers see declaration-site globals and `ts`, not constructor parameters; constructor-list expressions also see constructor parameters. Own-field access requires explicit `ts->name`. Reads/writes of not-yet-initialized fields are errors, never indeterminate C memory. Initializers cannot call methods on the incomplete receiver or copy/escape it. Constructor-body method calls are allowed after its fields initialize, subject to lifecycle dispatch; whole-member copying is allowed only after complete construction.

122. **Lookup and hiding:** `ts->name` lookup starts at the currently executing method/constructor/destructor's declaring club. Ordinary `value.name` lookup starts at the receiver's actual runtime club. A declaration of a name in the child hides inherited declarations of that name, including other parent overload arities; there is no automatic overload merging. Otherwise merge inherited lookup by subobject identity, removing ancestor candidates dominated by a more-derived candidate and deduplicating shared virtual paths. Unrelated surviving candidates or repeated ordinary ancestor parts are ambiguous. Lookup and accessibility are checked before selecting an overload by argument count. A non-meta method executes the selected declaration directly.

123. **Qualified parent access:** `value.Parent::name` and `ts->Parent::name` select an accessible parent part and begin lookup there. Repeated ordinary ancestors may require a path such as `value.Left::Root::name`; the runtime validates that each qualification step identifies one reachable part. Explicitly qualified method calls execute the selected implementation directly, bypassing meta dispatch. Qualification never bypasses visibility and cannot silently choose between multiple remaining ordinary occurrences. No standalone parent cast or stored parent-view feature is introduced.

124. **Meta dispatch and override compatibility:** An unqualified call to a selected meta method dispatches to the unique final override for that receiver/subobject. Name plus explicit parameter count remains the overload key; an override must additionally preserve the parent's `$`/value parameter pattern. A matching name/arity with an incompatible passing pattern is a declaration error, not another overload. Override detection traverses ancestors independently of name hiding or whether the overridden method is private. A shared virtual slot with competing branch overrides requires a resolving child override or yields a compile-time error. Separate ordinary parent slots may retain different final overrides. `remix` remains optional but validates these requirements when present. See [C++ draft: virtual functions](https://eel.is/c++draft/class.virtual) for the conceptual final-overrider model; Z++ uses its own dynamic-value signature rules.

125. **Lexical access enforcement:** Access privileges belong to the currently executing declaration's club, not the caller's club. A parent method may access its own private fields on the actual child receiver; a child method cannot directly access parent-private declarations. Protected access from a descendant is allowed through its own receiver or a receiver of that descendant club/further child, not through an arbitrary unrelated parent instance. Inheritance access paths also apply. Check access to the selected declaration before dynamic dispatch; changing an override's section does not retroactively change the accessibility of an already selected parent declaration. Dynamic receivers receive the same runtime access checks as statically known ones.

126. **Static versus dynamic diagnostics:** Use compile-time errors for malformed declarations, invalid `ts`/control-flow placement, inheritance cycles, duplicate names/arities, invalid initializer targets, override conflicts, and calls whose target/access/arity is statically certain to be invalid. When a receiver or argument property is only known during execution, issue a located runtime type, access, arity, index, initialization, or borrow error. An inferred club may not be treated as permanent after dynamic reassignment. Unknown properties are not guesses or reasons to omit checks. A dynamically selected no-value method used as a value produces an error, never an implicit `ghost`.

127. **No implicit whole-member operations:** Member equality is structural value equality: same complete club and equal owned field/base state, counting shared virtual parts once. Different clubs compare unequal; numeric/text element equality uses core language rules. Ordering and arithmetic on members are runtime type errors without an explicit ordinary method. `tea(member)` displays `<ClubName member>` rather than private field contents; no automatic conversion/tostring method is invoked. No operator-overloading syntax is added.

128. **OOP syntax boundaries:** Preserve significant newlines and semicolon-free braces. A club header/body opening brace or constructor initializer-list colon may follow the completed header on a later line. Multiline inheritance/initializer lists may continue after `:` or `,` in those grammar contexts; the parser handles these newlines without globally suppressing statement termination. `ts->`, ordinary dot access, and qualification chains must stay on one physical line unless already enclosed in parentheses/brackets. Ordinary field/method declarations remain newline-separated, access labels need no separate terminator, and the club closing brace needs no trailing semicolon. The Boolean literal scope rule treats method/constructor/destructor bodies and constructor-list expressions as function scope; declaration field initializers are outside function scope.

129. **OOP version boundary:** The designed OOP milestone includes clubs, access sections, constructors/destructors, value-owned fields, multiple/virtual inheritance, meta methods, checked remix overrides, qualification, and `$` parameters. Static members, friends, abstract/pure methods, templates, nested/local clubs, pointer casts, new/delete, manual destructor calls, custom copy/move operations, default/variadic parameters, and bound-method closures are deliberately deferred, not unresolved requirements for this milestone. This is a C++-inspired dynamic language, not C++ compatibility.

130. **Implementation layering:** Flex recognizes the added spellings; Bison builds OOP AST nodes; semantic passes collect club metadata, validate inheritance, calculate subobject/virtual layouts, and resolve known accesses. C runtime modules implement tagged values, owned storage cells, borrow guards, call frames, copying, construction, dispatch, and cleanup. Build and verify the AST interpreter first. TAC lowering must later represent member access, checked calls, copying, and cleanup explicitly rather than discarding lifecycle behavior. No execution or access-control business logic belongs in lexer rules.

131. **Verification requirements:** Add positive/negative tests for each added token and AST form, visibility, duplicate arities, field defaults/order, parent and virtual construction, hiding and qualification, compatible/incompatible overrides, final-overrider conflicts, recursive copy independence, `$` write-through and invalidation prevention, scope exits, temporary/return ownership, replacement, destructor ordering, failed construction, and secondary cleanup errors. Deterministic event-log assertions must check exact order and exactly-once destruction. Preserve the existing lexer cases, check compiler warnings, and run ownership code under available sanitizers before claiming OOP support.

132. **Design status and remaining core work:** This completes the OOP design milestone under the user's delegated decision authority. The readable normative summary is [OOP_DESIGN.md](OOP_DESIGN.md); the decision log preserves how choices were made. No OOP lexer/parser/runtime implementation or Git push is performed by this documentation milestone. Unrelated core numeric, arithmetic, iteration, and general function-flow details listed below still need a separate specification pass; they are not silently declared complete.

133. **Approved OOP token contract:** Add seven keyword tokens: `club` -> `TOK_CLUB`, `public` -> `TOK_PUBLIC`, `private` -> `TOK_PRIVATE`, `protected` -> `TOK_PROTECTED`, `meta` -> `TOK_META`, `remix` -> `TOK_REMIX`, and `ts` -> `TOK_SELF`. Add five punctuation/operator tokens: `:` -> `TOK_COLON`, `.` -> `TOK_DOT`, `->` -> `TOK_ARROW`, `::` -> `TOK_SCOPE`, and `$` -> `TOK_REF`. Reuse `TOK_NOT` for the destructor's `~`; do not add a destructor token. `member` stays terminology, not a keyword. These additions extend 49 named kinds to 61 and were implemented on 5 October 2026 by updating the scanner/header/viewer-name/test consumers together. Numeric scanning still distinguishes `3.14` from member-access dots, and longest-match rules distinguish `::`/`:` and `->`/`-`/`>`. The retained provisional malformed-number policy rejects `.5`, `5.`, and numeric-looking dot runs; parenthesized numeric receivers expose a separate member-access dot as documented in [LEXER.md](LEXER.md).

## Dynamic type details awaiting confirmation

These recommendations are recorded here but should not be treated as final language rules until approved.

1. Begin with the runtime value categories Boolean, integer, floating-point, character, text, null, and callable.
2. Represent every runtime value with a tagged union so the interpreter can identify its current type safely.
3. Use a signed 64-bit representation for ordinary integer values unless later requirements justify multiple integer widths.
4. Use an IEEE-style 64-bit binary floating-point representation for ordinary decimal-looking numeric literals.
5. Decide whether a separate character value is needed; both quote styles currently produce text strings. If characters are added, define an unambiguous literal syntax or conversion function.
6. Represent text as a length-aware UTF-8 string rather than an untracked raw C pointer.
7. Treat optional type annotations as runtime contracts rather than permanently fixing every variable's type.
8. Represent `ghost` internally with a dedicated null value tag instead of exposing a `nullptr_t` type to Z++ programmers.
9. Add pointer values and manual memory operations only after the safe dynamic runtime is complete and tested.
10. Define explicit conversion functions for conversions that can lose information or fail.

## Open decisions

1. Whether optional type annotations belong in the first release and, if so, whether they are enforced at runtime.
2. Additional newline placement within function and loop headers, beyond the approved delimiter-based continuation and brace-placement rules.
3. Whether to add string interpolation and, if so, its syntax. The five ordinary string escapes are already confirmed.
4. Range argument types and overflow handling, supported iterables, and loop-variable scope for `bet` for-loops.
5. Whether the first collection type is a dynamic list, a fixed-size array, or both.
6. Whether an expression may continue after a trailing operator without surrounding parentheses in a later version.
7. Core arithmetic promotion, equality across scalar types, overflow/conversion behavior, and full precedence/associativity.
8. General function-flow rules, including partial returns and callable variables; OOP calls retain the existing no-value restrictions and runtime fallback from Decision 126.
9. Detailed general collection APIs, index bounds/negative-index policy, and iteration behavior. OOP-related ownership and reference stability are settled in Decisions 115–117.

The previously open OOP items are resolved by Decisions 108–133, or explicitly deferred by Decision 129. Earlier historical entries saying those details remain open should be read with these later decisions.

## Decision entry format

Append future decisions using this format:

```text
Decision: <short decision>
Status: Confirmed | Replaced | Experimental
Reason: <why this choice was made>
Affected areas: Lexer | Parser | AST | Semantics | IR | Runtime | Documentation
```
