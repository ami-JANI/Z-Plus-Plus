# What to Do to Make a `.l` File

1. **List the tokens Z++ needs.** Completed for the agreed initial feature set: see the consolidated token inventory below. It covers keywords, identifiers, literals, operators, punctuation, comments, and invalid input. Open edge cases are explicitly listed before implementation.

2. **Create the lexer file.** Store the handwritten Flex source at `src/lexer/zpp_lexer.l`. Generated files such as `lex.yy.c` should go into the build directory.

3. **Create the three Flex sections.** A `.l` file contains a definitions section, a rules section, and an additional C code section, separated by `%%` lines.

4. **Configure the scanner.** Use Flex options suitable for a compiler, including a reentrant scanner, Bison integration, location tracking, and disabling unused default functions. The intended starting options are `reentrant`, `bison-bridge`, `bison-locations`, `noyywrap`, `nounput`, and `noinput`.

5. **Include the parser-generated token header.** Include the header produced by Bison so the lexer returns the exact token identifiers expected by the parser. CMake must generate the Bison header before compiling the Flex output.

6. **Define reusable regular expressions.** Add named patterns for digits, identifier starts, identifier continuations, whitespace, integer literals, floating-point literals, and strings. Both quote styles produce text; no separate character-literal token is currently approved. Keep these definitions above the first `%%`.

7. **Add keyword rules before the identifier rule.** Flex selects the longest match and then the earliest rule for equal-length matches. Rules for `cook`, `iyk`, `yk`, `iyak`, `ydk`, and the other reserved spellings must therefore appear before the general identifier pattern. A longer name such as `cooker` remains one identifier.

8. **Recognize literals and store their values.** Convert integer and floating-point text using checked conversion functions. Decode character and string escapes safely. Store token values through Bison's semantic-value interface instead of global variables.

9. **Recognize operators and comment markers.** Define the agreed multi-character spellings such as `==`, `!=`, `<=`, `>=`, `++`, `||`, and `+=` alongside their single-character operators. Flex's longest-match rule selects the longer spelling; rule order resolves equal-length matches. Recognize `//` and `**` as comment markers in ordinary source, while strings and comment states have their own rules.

10. **Handle punctuation, whitespace, and comments.** Return punctuation needed by the grammar, ignore insignificant whitespace, and support the chosen line-comment and block-comment formats. Comments must still update source locations.

11. **Track filenames, lines, and columns.** Every token should carry a source span. Update counters for normal text, physical newlines, tabs, and comments. Decoding `\:` inside a string changes its value, not the physical source line number.

12. **Report lexical errors clearly.** Detect invalid characters, malformed numeric literals, invalid escapes, unterminated strings, and unterminated comments. Report the offending source span and continue only when recovery is safe.

13. **Add an explicit end-of-file rule.** Return the parser's end-of-input value and detect unfinished lexer states before finishing.

14. **Generate the scanner.** During early experiments, run `flex src/lexer/zpp_lexer.l`. In the real project, make CMake generate and compile the scanner automatically.

15. **Test the lexer independently.** Add tests for every keyword, literal category, operator, comment style, whitespace case, invalid character, malformed literal, and source location. Provide a command such as `zpp tokens example.zpp` to inspect the token stream.

16. **Connect the lexer to Bison only after token tests pass.** Pass the scanner and compiler context explicitly into the pure Bison parser. Do not use the lexer to perform semantic analysis, execute code, or construct unrelated compiler state.

---

# Step 1 — Consolidated Z++ Token Inventory

This is the current lexer/parser contract derived from the agreed decisions. It defines **49 named token kinds**, plus Bison's end-of-input value `0`. Token names are symbolic C identifiers; Bison assigns their numeric codes. The lexer is now implemented at `src/lexer/zpp_lexer.l`; the language parser is not implemented yet. See [LEXER.md](LEXER.md) for building, testing, and the provisional numeric edge policy.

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

There are currently no approved tokens for static type annotations, bitwise operators, member access, pipelines, pointer syntax, or string interpolation. Spellings proposed earlier in the README are roadmap ideas, not additions to this inventory.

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

This section is the living decision log for Z++. New decisions should be appended with their status and reasoning so the language specification, lexer, parser, and implementation remain consistent.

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
   yap("Hello\:World")
   yap("Name\;Score")
   yap("It's working")
   yap('He said "hello"')
   ```

26. **Backslash and quote escaping:** `\\` decodes to one literal backslash, `\"` decodes to a double quote, and `\'` decodes to a single quote. Quote escaping follows the familiar C++ convention, while both Z++ quote styles still produce text strings. An unescaped matching quote closes the string; the opposite quote may appear directly. The custom `\:` and `\;` escapes remain the agreed newline and tab spellings.

   ```zpp
   yap("He said \"hello\"")
   yap('It\'s working')
   yap("C:\\Users\\Alex")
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

37. **Assignments in conditions:** Assignment expressions are allowed inside conditions. An assignment expression evaluates to its assigned value, so `vibecheck (ready = nocap)` assigns a Boolean and uses that Boolean as the condition. Conditions require Boolean values with no implicit truthiness: `vibecheck (score = 10)` performs the assignment but then produces a runtime type error because its result is an integer. The `=` operator remains assignment, while `==` remains equality comparison. Assignment placement within compound conditions remains to be specified.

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
       yap("Hello", name)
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

## Decision entry format

Append future decisions using this format:

```text
Decision: <short decision>
Status: Confirmed | Replaced | Experimental
Reason: <why this choice was made>
Affected areas: Lexer | Parser | AST | Semantics | IR | Runtime | Documentation
```
