# Crux Language Specification (v0.1)

This document defines the syntax, static semantics, memory model, and security guarantees of the Crux programming language as implemented by the Stage-1 compiler (`compiler/`).

---

## 1. Lexical Structure

- **Encoding:** Source files must be valid UTF-8 with no NUL (`0x00`) bytes and no Unicode bidirectional override or invisible Trojan Source control characters (`E-LEX-001`–`E-LEX-003`).
- **Comments:** Line comments start with `//`. Block comments `/* ... */` nest arbitrarily (`E-LEX-004`). Doc comments start with `///`.
- **Statement Termination:** Statements are newline-delimited; semicolons (`;`) are not statement terminators.
- **Literals:**
  - Integers: decimal, `0x` hex, `0b` binary, with `_` separators and values up to `u1024` (`E-LEX-006`).
  - Unit suffixes: `B`, `KB`, `MB`, `GB`, `TB`, `ns`, `us`, `ms`, `s`, `m`, `h` (`E-LEX-008`).
  - Floats: IEEE-754 decimal literals (`f64`, `f32`).
  - Strings: UTF-8 length-prefixed (`str`) with inline `{expr}` interpolation; literal braces escape as `{{` and `}}`.
- **39 Hard Keywords:**
  - Bindings & values: `let` `mut` `const` `pass` `true` `false` `none`
  - Types & memory: `struct` `enum` `spec` `alias` `extent`
  - Functions & modules: `fn` `return` `share` `summon` `from` `as`
  - Control flow: `if` `else` `when` `for` `of` `while` `break` `continue`
  - Effects & concurrency: `with` `after` `spawn` `bake`
  - Errors & security: `fail` `catch` `panic` `unchecked` `secret` `taint`
  - Logical operators: `and` `or` `not`
  - Contextual keyword: `ensure`

---

## 2. Types & Conversions

- **Primitives:** `bool`, `str`, `f32`, `f64`, `void`, `never`, and exact-width signed/unsigned integers `i1..i1024` and `u0..u1024`.
- **No Implicit Narrowing or Mixed-Sign Coercions:** Conversions between distinct integer widths, signedness, or floating-point types are explicit via conversion methods (`x.to_i64()`, `x.to_u8()`, `x.to_f64()`).
- **Composite Types:**
  - `struct Name { field: Type, ... }` — value records laid out by `packFields` in topological order; nested struct fields are stored inline (recursive infinite-size structs fail with `E-TYP-011`).
  - `enum Name { A, B(T), ... }` — tagged sum types checked for exhaustiveness in `when`.
  - `[T; N]` fixed arrays, `[T]` slices, `(T1, T2, ...)` tuples, `fn(A) -> R` function types.
  - `spec Name { fn method(...) -> R }` — nominal interface contracts checked against conforming structs (`struct S : Spec`).
  - `alias NewName = ExistingType` — transparent type aliases.
- **Methods:** Declared as `fn Type.method(...)` (read-only receiver) or `mut fn Type.method(...)` (mutable receiver). Receiver fields are accessed with `.field`.

---

## 3. Optionals, Fallibles & Cleanup

- **Optionals (`T?`):**
  - Constructed via `some(x)`, `none`, or implicit lifting into a `T?` context.
  - Unwrapped via `x ?? fallback`, `when x { some(v) => ..., none => ... }`, or flow-sensitive narrowing (`if x != none { ... }` and diverging `if x == none { return / fail ... }`).
  - Accessing an unnarrowed `T?` as `T` is a compile-time error (`E-TYP-009`).
- **Fallible Returns (`T ! E`):**
  - Functions declare error types with `-> T ! E` and abort along the error path via `fail errVal` (`E-ERR-003`).
  - Callers must explicitly handle every `T ! E` result (`E-TYP-008`), either by propagating with postfix `?` (`E-TYP-007`) or recovering with `expr catch err { ... }` / `expr catch fallback`.
- **Deferred Cleanup (`after`):**
  - `after { ... }` runs unconditionally on scope exit (normal return or error return).
  - `after fail { ... }` runs only when exiting via `fail` or `?`.
- **Guard Clauses (`ensure`):**
  - `ensure cond else { <diverging> }` enforces early validation; the `else` block must diverge (`E-SYN-007`).

---

## 4. Scoped Extent Memory & Ownership

- **Scoped Extents:** `with extent name(cap) { ... }` creates a lexically scoped allocation arena reclaimed in O(1) on block exit. `with secret extent name(cap) { ... }` marks the backing pages for mandatory constant-time zeroization on exit.
- **Static Escape & Aliasing Checks:**
  - Values allocated in an inner extent cannot escape to an outer scope (`E-EOP-002`).
  - Overlapping mutable borrows at call sites are rejected (`E-EOP-003`).
  - Explicit ownership transfer via `pass x` invalidates further reads of `x` (`E-EOP-004`).
  - Escaping closures cannot capture stack-borrowed locals (`E-EOP-005`).
  - `spawn` requires an enclosing structured `with` concurrency scope (`E-EOP-006`).
  - Raw memory/syscall intrinsics require an explicit `unchecked { ... }` block (`E-EOP-007`).

---

## 5. `summon` Module & Capability System

Crux uses a single import keyword, `summon`, with explicit visibility (`share` exports; unshared declarations are module-private, `E-RES-006`).

```crux
summon std/math                                // whole module (qualified as math.*)
summon std/net/http => http                    // module alias
summon std/net/http [HttpReq, httpTryParse]    // selective import
summon std/fmt/json [parse => parseJson]       // symbol alias
summon std/crypto { . [CryptoErr], blake3 [blake3Hex] }  // grouped + parent `.`
summon ./local [helper]                        // file-relative import
share summon ./internal/parser [parseModule]   // controlled public re-export
```

- **Rules:**
  - Wildcard imports (`[*]`) are forbidden (`E-MOD-004`).
  - Relative `../` paths cannot escape above the project root (`E-MOD-005`).
  - Module graphs must be acyclic (`E-MOD-002`); conflicting bindings fail (`E-MOD-001`).
  - Conditional imports use `summon when target(os: linux, arch: x86_64) { ... }` or `feature(...)`.
- **Capability Ceilings (`with`):**
  - Atomic permissions: `fs.read`, `fs.write`, `fs.delete`, `net.connect`, `net.listen`, `io.stdout`, `io.stdin`, `env.read`, `process.spawn`, `clock.read`, `raw` (plus bundles `fs`, `net`, `io`).
  - Built-in I/O helpers: `say(...)` writes space-separated values followed by a newline (`with io.stdout`); `ask(...)` optionally prints prompt values without a trailing newline (`with io.stdout`) and reads a line from stdin (`with io.stdin`) returning `str` by default, a parsed integer when the expected type is an integer (`let n: i64 = ask("n: ")`), or `none` / `some(n)` when the expected type is an optional integer (`let n: i64? = ask("n: ")`).
  - Core built-ins: `assert(cond)` / `assert(cond, msg)` aborts on false, `sizeof(T)` / `alignof(T)` evaluate ABI layout at compile time, `rand(min, max)` generates an integer in `[min, max]` using OS entropy, and `==` / `!=` / `when` compare `str` values by content.
  - Effects propagate transitively across direct calls and function pointers. Calling a function or dependency whose required capabilities exceed the enclosing `with` ceiling fails with a call-chain diagnostic (`E-MOD-003`).

---

## 6. Information-Flow Security (`secret` & `taint`)

- **`secret T`:**
  - Rejects secret-dependent branches (`E-SEC-001`), secret-dependent division/modulo (`E-SEC-002`), secret indexing (`E-SEC-005`), secret loop/allocation bounds (`E-SEC-006`), and unapproved leaks to public sinks (`E-SEC-003`).
  - Constant-time selection uses `ct_select(cond, a, b)` (lowered to branchless conditional moves); explicit declassification uses `release_secret(x)`.
  - Every `OpWipe` instruction emitted for secret extents is verified preserved across the entire optimizer pipeline.
- **`taint T`:**
  - Untrusted values cannot reach trusted sinks without passing through `bless_clean(x)` (`E-SEC-004`).
  - `crux-tools lint` additionally flags unguarded `bless_clean` calls (`L-SEC-001`).

---

## 7. Compile-Time Evaluation (`const` & `bake`)

- `const` initializers and `bake { ... }` blocks run in a deterministic, side-effect-free compile-time evaluator (`compiler/ctfe.rx`) with bounded step/memory budgets and strict isolation from OS capabilities (`E-CE1-001`–`E-CE7-001`).
