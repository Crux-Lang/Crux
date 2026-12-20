# Crux Compiler Architecture

Notes on how `compiler/` is structured, why certain design choices were made, and where the current implementation takes shortcuts.

## Pipeline overview

Compilation runs as a straight pass sequence from `compiler/main.rx`:

1. **Lexer (`compiler/lex/`)** — UTF-8 validation (rejects NUL bytes and BiDi overrides), unit suffixes (`KB`, `ms`, etc.), string interpolation, and integer literals up to 1024 bits. Identifiers are interned into integer IDs (`lex/intern.rx`) so downstream passes compare integers instead of strings.
2. **Parser (`compiler/parse/`)** — Hand-written recursive-descent parser for the 39-keyword grammar, building a flat CST (`parse/cst.rx`).
3. **Module & semantic analysis (`compiler/sema/`)** — Resolves `summon` imports, detects cycles and name collisions (`sema/imports.rx`), lays out structs topologically (`sema/skeleton/`), runs typechecking and `when` exhaustiveness (`sema/check/`, `sema/exhaust.rx`), checks extent lifetimes and `secret`/`taint` flow (`sema/safety.rx`), and verifies transitive `with` capability ceilings (`sema/caps.rx`).
4. **Compile-time evaluation (`compiler/ctfe.rx`)** — Deterministic interpreter for `const` initializers and `bake` functions with explicit step/depth/memory budgets.
5. **SSA lowering (`compiler/ssa/lower/`)** — Lowers CST directly to a flat IR where mutable locals start as stack allocas (`OpAlloca`). Generic calls are monomorphized here (`ssa/lower/module.rx`), and zero-capture function thunks are placed in static global slots (`ssa/lower/closure.rx`).
6. **Optimizer (`compiler/opt/`)** — Skipped under `--dev`. Under `--release`: memory-slice forwarding (`memslice.rx`), Braun-style alloca-to-SSA promotion (`promote.rx`), branchless if-conversion for `secret` conditionals (`ifconv.rx`), intra-block store forwarding (`storefwd.rx`), constant folding / GVN / algebraic simplification (`fold.rx`, `simplify.rx`), known-bits analysis (`known.rx`), bounds-check elimination (`bce.rx`), LICM (`licm.rx`), inlining and tail-call rewrite (`inliner.rx`), reachability, and identical code folding (`icf.rx`).
7. **Codegen (`compiler/codegen/`)** — Two x86-64 backends (`dev.rx` for fast unoptimized builds, `release/` for linear-scan register allocation), plus direct emitters for AArch64, ARM32, Thumb-2, RISC-V 64/32, i386, Wasm32 WASI, and C99.
8. **Linking & debug info (`compiler/link/`, `compiler/dwarf.rx`)** — Emits ELF64, ELF32, PE64, PE32, Mach-O 64, Wasm32, raw boot images (UEFI, Multiboot, ARM64 Image, OpenSBI), and ELF64 Split DWARF v5 (`.dwo`) directly without calling an external linker.

## Why `bootstrap/` is kept separate

`bootstrap/` (`crux-boot`) compiles a smaller Stage-0 subset (no generics, no full `struct` value semantics, Linux x86-64 and C99 only) and produces the first compiler binary that compiles `compiler/`. Keeping `bootstrap/` frozen at Stage-0 means changes to Stage-1 language features cannot break the bootstrap seed, and the trusted base stays around 24k LOC instead of dragging in the optimizer and 20 backends.

## Trade-offs and current limitations

- **Linear-scan register allocation (`codegen/release/regalloc.rx`)** — Linear scan is much simpler to debug and compiles fast, at the cost of extra spills in register-heavy loops compared to graph coloring. Values live across calls prefer callee-saved registers; floating-point temporaries stay in XMM registers inside leaf functions.
- **Stack-alloca lowering before SSA promotion** — Lowering locals to `OpAlloca` first means `--dev` needs no phi construction at all, while `--release` runs `promote.rx` before optimization. The downside is slightly higher IR node count during lowering.
- **Shared machine-code buffer (`codegen/mc.rx`)** — The native backends all emit into one shared code/relocation/patch buffer (`mc.rx`). That avoids duplicating patching logic across architectures, though it means codegen itself is currently single-threaded per module.
- **Compile-time `secret` checks vs. hardware reality** — The typechecker blocks secret-dependent branches, divisions, array indices, and loop bounds, and the optimizer verifies `OpWipe` instructions survive every pass. Compile-time checks cannot protect against hardware side channels outside the generated code (SMT hyperthread contention, speculative execution, or unverified FFI).
- **Direct Linux syscalls in `lib/rt/`** — Threading (`clone3`/`futex`), `IoRing`, sockets, and guard stacks call Linux syscalls directly with no `libc` dependency. Porting `lib/rt/` to non-Linux OSes requires adding per-OS syscall wrappers in `lib/rt/os/`.
- **Token-level linter (`tools/lint.rx`)** — `crux-tools lint` intentionally skips full module resolution and typechecking so it works on standalone files quickly. As a result, its unused-`mut` check uses a conservative heuristic for user-defined struct and array parameters.

## Deliberate non-goals

- **No garbage collector** — Scoped `with extent` arenas handle bulk temporary allocations in O(1) without GC pauses or runtime write barriers.
- **No implicit integer/float conversions** — Narrowing and signed/unsigned conversions must be written explicitly (`.to_i64()`, `.to_u8()`, etc.).
- **No preprocessor or macro system** — Compile-time work uses `const`, `bake`, generics, and offline codegen (`crux-tools rxd-codegen`).
- **No wildcard imports (`[*]`) or `summon type` / `summon lazy`** — Imports either qualify a module or list explicit symbols; the compiler infers declaration-only dependencies and strips dead functions automatically.
- **No top-level module constructors** — Importing a module never runs code before `main()`.
- **No C toolchain or LLVM dependency** — Building `crux-boot`, `crux`, and `crux-tools` requires only the existing seed binary (`scripts/rebuild.sh` verifies `gen2 == gen3` bit-for-bit).

## Core vs. `contrib/`

The main tree (`compiler/`, `lib/`, `tools/`) holds the compiler, runtime, stdlib, and 20 core 32/64-bit targets. Experimental 8/16-bit MCU backends (`avr`, `msp430`) and specialized modules (`codel`, `crdt`, `dfir`, `plate`, `tarpit`) live in [`contrib/`](../contrib/README.md) so they do not bloat the core toolchain or CI surface.
