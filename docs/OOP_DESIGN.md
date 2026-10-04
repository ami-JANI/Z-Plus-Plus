# Z++ Object-Oriented Design

Status: **design finalized; tokenization implemented; parsing and execution pending**. The compiler uses C, Flex, and Bison. As of 5 October 2026, the scanner recognizes all 12 OOP additions and has 61 named token kinds. Access control, inheritance, dispatch, ownership and cleanup are not yet implemented.

This is the consolidated OOP specification for the next language milestone, not a claim of C++ compatibility. It combines user-approved choices with the remaining decisions delegated on 4 October 2026. The discussion history is in [DESIGN_DECISIONS.md](DESIGN_DECISIONS.md), Decisions 66–133. Later resolving entries supersede historical statements that a detail was still open. Core numeric and collection-operation details outside this milestone remain separately tracked.

## 1. Vocabulary and declarations

| Concept | Z++ form | Rule |
|---|---|---|
| Class-like definition | `club Player { ... }` | Top-level named declaration |
| Object/instance | Member | Terminology, not a keyword |
| Creation | `let alex = Player(10)` | Calls a matching accessible constructor |
| Field | `let score = 0` | Fixed declared field; value remains dynamically typed |
| Field without default | `let score` | Initially `ghost`, unless explicitly initialized |
| Method | `cook add(amount) { ... }` | Instance method |
| Access sections | `public:`, `private:`, `protected:` | Default visibility is private |
| Current receiver | `ts->score` | Actual receiver, not a copy |
| External access | `alex.score`, `alex.add(1)` | Checked lookup and visibility |
| Constructor | `Player(initial) : score(initial) { ... }` | No `cook`; no `ngl` |
| Destructor | `~Player() { ... }` | Public, zero parameters, no `cook` or `ngl` |
| Overridable method | `meta cook status() { ... }` | Dispatches to a compatible final override |
| Override check | `cook status() remix { ... }` | Optional marker; invalid override is an error |
| Reference parameter | `cook update($player) { ... }` | Aliases caller storage for this call |
| Parent qualification | `alex.Player::status()` | Explicit selected parent implementation |

Clubs, functions, and global bindings cannot have colliding names; club names cannot be shadowed. Protected built-in names remain protected. Reject duplicate own fields and own field/method name collisions. Fields and methods are instance declarations, not executable statements in the club body. There are no nested/local clubs in this milestone.

Preserve braces, significant newlines, and no semicolons. Headers may put the opening brace on a later line. Constructor lists may start with a colon on the next line. Within inheritance/constructor lists, the parser permits continuation after `:` and `,`; this does not suppress ordinary statement-ending newlines. Access labels introduce sections without needing a separate terminator. Access chains stay on one physical line unless inside parentheses/brackets.

Use `green_flag`/`red_flag` in methods, constructors, destructors, and constructor-list expressions. Declaration field initializers use `nocap`/`cap`, because they are outside function bodies. Values themselves have no scope restriction.

## 2. Construction and overloads

Constructor overload selection uses explicit argument count. Method overload selection uses name and explicit argument count. Duplicate matching declarations in one club are compile-time errors; runtime argument types and `$` markers cannot create additional overloads.

A club with no constructor declaration receives an automatic public zero-argument constructor. Any explicit constructor suppresses it. Constructor visibility follows the surrounding access section. Outside creation requires public access; children may use protected parent construction, never parent-private construction.

An initializer list can name an own field, a direct parent, or a reachable virtual ancestor. Reject duplicates, unknown/ambiguous targets, inherited-field entries, and wrong arities. Field entries contain exactly one expression. An explicit field entry skips the declaration default and its side effects.

Omitted parents/virtual ancestors require accessible zero-argument constructors. Validate explicit constructor definitions; mark an unusable implicit constructor unavailable and explain why when it is called. There is no inherited or delegating constructor syntax initially.

```text
Construct complete member
  -> shared virtual ancestors: depth-first, left-to-right dependencies, once each
  -> ordinary direct parents: inheritance-header order
  -> own fields: declaration order
  -> own constructor body
```

The most-derived constructor alone supplies shared virtual ancestor arguments. Intermediate virtual entries are skipped, including their argument-expression side effects. Each ordinary parent follows its own parent/field/body sequence without reconstructing shared virtual parts.

Field declaration initializers see declaration-site globals and `ts`, not constructor parameters. Constructor-list expressions also see constructor parameters. Explicit `ts->field` avoids confusion with a same-named parameter. Accessing not-yet-initialized storage is an initialization error. Initializers cannot call methods on the incomplete receiver or copy/escape it. Constructor bodies may call receiver methods after fields initialize, but a complete-member copy is unavailable until construction completes.

## 3. Inheritance, access, and lookup

```zpp
club Gamer : public Player, protected Streamer {
    // Club declarations
}

club Left : meta public Root {}
club Right : meta public Root {}
club Child : public Left, public Right {}
```

Omitted inheritance access is private. Reject unknown parents, cycles, and duplicate direct parents. Ordinary diamond paths retain separate ancestor parts. `meta` inheritance shares one virtual ancestor part; it does not merge ordinary occurrences in a mixed graph.

| Inheritance mode | Parent public declarations become | Parent protected declarations become |
|---|---|---|
| Public | Public | Protected |
| Protected | Protected | Protected |
| Private | Private | Private |

Parent-private state is accessible only to parent declarations. Privileges belong to the executing declaration, not the caller. Protected descendant access requires its own receiver or a receiver of that descendant/further child, not an arbitrary parent instance. Qualification cannot bypass access restrictions.

Lookup starts at the executing declaration's club for `ts->name`, and the actual receiver club for ordinary `value.name`. An own declaration hides all inherited declarations with that name, even overloads of other arities. Otherwise merge inherited candidates, respect more-derived dominance, and deduplicate paths to the same virtual part. Unrelated candidates or distinct ordinary occurrences stay ambiguous. Determine lookup/access before arity selection; never silently choose a branch.

Use `alex.Parent::field` to select a parent. A repeated ordinary ancestor may need a path such as `alex.Left::Root::field`. Every step must identify an accessible reachable part; remaining ambiguity is an error. `ts->Parent::method()` is the corresponding receiver spelling. Qualified calls bypass meta dispatch and invoke the selected implementation directly.

## 4. Method dispatch

Non-meta calls execute the selected declaration. Unqualified meta calls use the unique final override for the receiver and selected parent slot. Overrides remain overridable through further descendants, and `remix` is optional.

An override must match name, arity, and the `$`/value parameter pattern. A same-name/arity passing-mode mismatch is a declaration error. Detect overrides across ancestors independently of lookup hiding and access visibility. Competing overrides of a shared virtual slot require a resolving child override. Separate ordinary parent slots may have different final overrides.

During construction/destruction, dispatch on that receiver is limited to the active club and its ancestors; it cannot enter incomplete/destroyed descendants. This restriction does not affect calls on other fully live members. Check access to the selected declaration before dispatch; the final override's section does not retroactively change that selected declaration's visibility.

## 5. Owned values and copying

| Operation | Ownership behavior |
|---|---|
| `let sam = alex` | Independent complete-member copy |
| Ordinary member/list argument | Independent value copy owned by the call |
| `ngl member_value` | Independent result prepared before local cleanup |
| Method receiver `ts` | Borrow actual receiver; no copy |
| `$player` parameter | Borrow caller storage; no copy |
| Field/element navigation | Locate actual storage; do not manufacture a copy merely for lookup |
| Transfer fresh temporary into an owner | Owner takes it; no extra abandoned-temporary destruction |

Owned values form a finite tree of complete members/lists. A member copy preserves its actual club, ordinary parent parts, and each shared virtual ancestor once. Recursively copy fields, nested members, and list elements. Mutable state is not shared by ordinary copies. Immutable text buffers may be shared internally.

Copying does not call constructors or rerun declaration initializers. Each completed copy owns its own destructor lifecycle. No parent slicing, reference fields, cyclic ownership, custom copy/move hooks, or first-class aliases are supported initially. Reading through a reference and then storing/returning that value copies it; it does not preserve the alias.

Assignment resolves its writable target once, prepares the new value, and checks borrow safety before destroying/replacing the old value. Changing a member variable to another runtime type still destroys its previous member value. Failure preparing the replacement leaves the old value owned, but does not undo unrelated side effects. Direct self-assignment is a no-op. Failure in old-value destruction aborts assignment and unwinds; execution does not continue with a partly replaced value. A replacement retains the owning storage slot's cleanup position.

Member equality compares the same complete club and owned state structurally; differing clubs are unequal. Core scalar equality rules apply to field values. Members have no implicit arithmetic, ordering, or numeric conversion. `tea(member)` prints `<ClubName member>`, never private field contents or an automatically invoked conversion method.

## 6. `$` references and receiver safety

A reference argument must identify an existing writable variable, accessible field of stored member, or existing list element. Reject literals, temporary members, protected bindings, and storage rooted in a temporary.

References alias stable storage cells only for the call duration. Multiple references to the same cell and forwarding into another `$` parameter are allowed. A write through a reference can change that cell's runtime type. The alias cannot escape into a field/list/return or closure; only its copied value can.

The current receiver `ts` cannot be rebound or passed as `$ts`. Writable fields such as `ts->score` may be reference arguments. Normal instance methods mutate the actual receiver.

An active field/element reference prevents replacing/destroying an owning ancestor and structurally modifying a containing list. Updating its target cell remains allowed unless that would invalidate another descendant borrow. An active receiver similarly prevents replacing/destroying itself or owning ancestors, while permitting field changes. Report a runtime borrow error and release all guards on normal/error exits. Track cell IDs, owner lifetimes, and guards; never leave raw references into movable C buffers.

## 7. Destruction and failure behavior

```text
Destroy complete member
  -> own destructor body, then that body's local cleanup
  -> own fields: reverse declaration order
  -> ordinary parent parts: reverse header order
  -> shared virtual ancestors: reverse construction order, once each
```

Each parent part repeats its body/field/ordinary-parent steps, but does not destroy shared virtual ancestors. List cleanup releases elements from last to first; nested members follow their own lifecycle. Primitive/text values need runtime release, not user destructor calls.

At most one public, zero-argument destructor exists per club. Missing one supplies an empty public body and automatic owned-part cleanup. No `ngl` is allowed in destructor bodies. Complete-member cleanup always uses the actual club, even through `$`. Optional `meta ~ClubName()` is documentary; polymorphic cleanup is automatic. `remix` is not a destructor marker. Manual destructor calls are invalid.

| Lifetime-ending event | Cleanup |
|---|---|
| Normal block exit | Local owned values in reverse registration order |
| `ngl`, `ick`, `ship` | Only scopes actually exited |
| Call completion | Value parameters/local values; not referenced caller values |
| Statement/condition completion | Untransferred temporaries in reverse creation order |
| Assignment replacement | Release old owned value before installing new value |
| Program completion | Top-level owned values in reverse registration order |
| Managed runtime failure | Unwind active ownership records |

Registration begins when an owning storage slot is successfully initialized; later replacement keeps its position. Bindings, fields, and elements are distinct owners. Return preparation precedes callee teardown. Optimizations must preserve observable destructor events and may not elide existing-storage copies simply because values appear unused.

Construction failure releases only successfully initialized parts in reverse completion order. It does not run the destructor body of a part whose constructor failed. Destructor failure stops that body but automatic owned-part cleanup continues. Preserve the first error, report secondary cleanup failures, and end execution unsuccessfully. No language-level exception handlers are introduced. Process kills/crashes and unrecoverable allocation failures cannot promise cleanup.

Copying or escaping a member currently under construction/destruction is an initialization/lifetime error; destructors may still access live fields. Runtime lifecycle state prevents resurrection and double destruction.

## 8. Planned diagnostics and implemented tokens

Declaration errors, invalid lifecycle return/receiver syntax, inheritance/override conflicts, and statically certain invalid access/calls are compile-time errors. Dynamic receivers/arguments require runtime checks for type, access, arity, initialization, indexing, and borrowing. Dynamic reassignment invalidates any assumption that a binding permanently holds one club. A dynamically selected no-value method used as a value fails; it does not become `ghost`.

All errors retain source spans and useful explanations. Language errors must not become C undefined behavior.

| Implemented spelling | Token |
|---|---|
| `club` | `TOK_CLUB` |
| `public`, `private`, `protected` | `TOK_PUBLIC`, `TOK_PRIVATE`, `TOK_PROTECTED` |
| `meta`, `remix` | `TOK_META`, `TOK_REMIX` |
| `ts` | `TOK_SELF` |
| `:`, `.`, `->`, `::`, `$` | `TOK_COLON`, `TOK_DOT`, `TOK_ARROW`, `TOK_SCOPE`, `TOK_REF` |
| Destructor `~` | Existing `TOK_NOT`, distinguished by parser context |

Twelve additions bring the implemented named-token count from 49 to 61. The Bison contract, scanner, token viewer names and tests were updated together on 5 October 2026. Numeric fractions remain distinct from member-access dots, and longest-match handling distinguishes arrows and scope punctuation. `member`, `class`, `virtual`, `override`, and `this` remain identifiers. The 159-case suite tests tokenization only; see [LEXER.md](LEXER.md) for the retained numeric-dot edge policy.

## 9. Planned example—not executable yet

```zpp
club Player {
private:
    let score = 0

public:
    Player(initial) : score(initial) {}

    cook add(amount) {
        ts->score += amount
    }

    meta cook status() {
        ngl ts->score
    }

    ~Player() {
        tea("Player cleaned up", "\:")
    }
}

club Gamer : public Player {
public:
    Gamer(initial) : Player(initial) {}

    cook status() remix {
        ngl ts->Player::status() + 1
    }

    ~Gamer() {
        tea("Gamer cleaned up", "\:")
    }
}

cook update($player) {
    player.add(5)
}

cook demo() {
    let alex = Gamer(10)
    let sam = alex
    update(sam)
    tea(alex.status(), " ", sam.status(), "\:")
}

demo()
```

Expected future behavior: print `11 16`, then clean up `sam` before `alex`, with each Gamer destructor body before its Player destructor body. Copying `sam` does not rerun constructors. These are specification expectations, not tested execution results.

## 10. Implementation order and acceptance gates

| Step | Work | Must pass before proceeding |
|---|---|---|
| 1 — complete | Add the 12 tokens and scanner/viewer support | 159 lexer cases pass, including spelling/boundary and OOP token sequences |
| 2 | Build core parser/AST, then club/field/method/lifecycle nodes | Positive/negative grammar tests; AST snapshots; documented conflicts |
| 3 | Collect club metadata, validate inheritance and layouts | Duplicate/cycle tests; ordinary/virtual diamond identities |
| 4 | Implement core tagged values, stable storage, copy/release | Nested copy independence; ownership failure tests; memory checks |
| 5 | Construct fields/parents, execute methods with access checks | Defaults, initializer suppression/order, access and arity tests |
| 6 | Add meta/remix dispatch and qualified lookup | Hiding, passing-pattern checks, final-overrider conflict tests |
| 7 | Add `$`/receiver borrows and deterministic cleanup | Write-through, invalidation rejection, return/temporary/replacement tests |
| 8 | Add cleanup-aware TAC after interpreter behavior is stable | Interpreter/IR differential tests; optimizer preserves lifecycle events |

Use deterministic event logs to assert exact construction/destruction order and exactly-once cleanup, including virtual diamonds and failed constructors. Test destructor failures during existing error unwinding. Keep compiler warnings enabled and use available sanitizers on ownership code. Test uninitialized access and dynamic access errors without invalid C memory access. These tests are planned; only the existing lexer suite currently exists.

Deferred: static declarations, friends, abstract/pure methods, templates, nested clubs, bound-method closures, default/variadic parameters, parent casts, pointers/new/delete, manual destruction, custom copy/move hooks, and operator overloading. These are intentionally excluded from this milestone, not features silently assumed to exist.

### C++ reference concepts and intentional differences

The structural construction/destruction order follows the [C++ initialization](https://eel.is/c++draft/class.base.init) and [destructor](https://eel.is/c++draft/class.dtor) concepts. The [virtual-function](https://eel.is/c++draft/class.virtual) model informs final-overrider checks; [construction/destruction dispatch](https://eel.is/c++draft/class.cdtor) informs lifecycle restrictions. Source code is not copied.

Z++ deliberately differs: dynamic field values, arity-based overloads, recursive owned-value copying, public-only destructors, always-safe complete-member cleanup, call-scoped `$` references, and runtime diagnostics instead of undefined memory behavior. C++ compatibility is not a goal.
