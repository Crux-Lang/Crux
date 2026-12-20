# Crux (`v0.1.0` — Experimental)

> **Status: Experimental (`0.1.0`).** Crux is an early-stage systems language under active development. The self-hosted compiler, optimizer, native backends, and test suites work end-to-end, but language edges, standard library APIs, and binary metadata formats may still change before `1.0`. It is not yet intended for production workloads.

Crux is a self-hosting systems programming language written in Crux (`.rx` / `.rxd`) with no C dependencies and no `libc`.

The compiler emits native machine code directly (ELF, PE, Mach-O, Wasm32 WASI, C99, and bare-metal boot images), uses scoped `with extent` arenas instead of a garbage collector, checks `secret`/`taint` information flow at compile time, and tracks OS capabilities across `summon` module imports.

> **Why `bin/` is tracked in Git:** Because the repository contains zero C files, `bin/` ships the small (~5 MB total) verified seed binaries (`crux-boot`, `crux`, `crux-tools`) plus `SHA256SUMS.txt` and `BLAKE3SUMS.txt` so anyone can run `bash scripts/rebuild.sh` and reproduce bit-identical binaries from source without GCC, Clang, or LLVM.

## Download & Install

Prebuilt binaries for Linux, macOS, and Windows (plus portable C99 sources for FreeBSD/OpenBSD/other OSes) are published on [GitHub Releases](https://github.com/Crux-Lang/Crux/releases/tag/v0.1.0). Both installers verify every file against `SHA256SUMS.txt` before installing.

**Linux (`x86_64`, `aarch64`, `riscv64`), macOS (Apple Silicon & Intel), and POSIX:**

```sh
curl -fsSL https://raw.githubusercontent.com/Crux-Lang/Crux/main/scripts/install.sh | sh
```

**Windows (`x86_64`, PowerShell):**

```powershell
irm https://raw.githubusercontent.com/Crux-Lang/Crux/main/scripts/install.ps1 | iex
```

**Direct downloads (`v0.1.0`):**

| Platform | Compiler | Toolchain |
|---|---|---|
| Linux x86_64 | [crux-linux-x86_64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-linux-x86_64) | [crux-tools-linux-x86_64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-tools-linux-x86_64) |
| Linux ARM64 | [crux-linux-aarch64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-linux-aarch64) | [crux-tools-linux-aarch64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-tools-linux-aarch64) |
| Linux RISC-V 64 | [crux-linux-riscv64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-linux-riscv64) | [crux-tools-linux-riscv64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-tools-linux-riscv64) |
| macOS Apple Silicon | [crux-darwin-aarch64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-darwin-aarch64) | [crux-tools-darwin-aarch64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-tools-darwin-aarch64) |
| macOS Intel | [crux-darwin-x86_64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-darwin-x86_64) | [crux-tools-darwin-x86_64](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-tools-darwin-x86_64) |
| Windows x86_64 | [crux-windows-x86_64.exe](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-windows-x86_64.exe) | [crux-tools-windows-x86_64.exe](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-tools-windows-x86_64.exe) |
| Other OSes (portable C99) | [crux-portable.c](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-portable.c) | [crux-tools-portable.c](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/crux-tools-portable.c) |

Verify checksums with [SHA256SUMS.txt](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/SHA256SUMS.txt) or [BLAKE3SUMS.txt](https://github.com/Crux-Lang/Crux/releases/download/v0.1.0/BLAKE3SUMS.txt).

## Example

Runnable programs live in [`examples/`](./examples/) (`http_router.rx`, `json_config.rx`, `kv_store.rx`, `cap_audit.rx`):

```crux
summon std/collections/map [StdIMap, stdImapNew]

enum LedgerErr { AccountMissing, InsufficientFunds }

struct Ledger {
    balances: StdIMap,
    txCount:  i64
}

fn Ledger.requireBalance(id: i64) -> i64 ! LedgerErr {
    let found: i64? = .balances.get(id)
    if found == none {
        fail LedgerErr.AccountMissing
    }
    return found
}

mut fn Ledger.transfer(fromId: i64, toId: i64, amount: i64) -> i64 ! LedgerErr {
    after { .txCount += 1 }
    let src: i64 = .requireBalance(fromId)?
    let dst: i64 = .requireBalance(toId)?
    if src < amount { fail LedgerErr.InsufficientFunds }
    .balances.set(fromId, src - amount)
    .balances.set(toId, dst + amount)
    return src - amount
}
```

## Tree Layout

- `bin/` — prebuilt self-hosted binaries (`crux`, `crux-boot`, `crux-tools`) and SHA-256 / BLAKE3 sums
- `bootstrap/` — Stage-0 subset compiler (`crux-boot`), low-level core runtime, BLAKE3, RXD, and binary verifiers
- `compiler/` — Stage-1 compiler, SSA optimizer, native/Wasm/C99 backends, Split DWARF v5, and `crux lsp`
- `lib/` — zero-`libc` runtime (`rt/`) and standard library (`std/`)
- `tools/` — `crux-tools` CLI (`fmt`, `lint`, `doc`, `rxd-*`, package lock/resolver/SBOM, `eval`)
- `examples/` — small runnable Crux programs
- `contrib/` — optional modules (`codel`, `crdt`, `dfir`, `plate`, `tarpit`) and experimental 8/16-bit MCU targets (`avr`, `msp430`)
- `extras/` — GDB and LLDB pretty-printers (`debuggers/`); the VS Code extension lives separately at [Crux-Lang/vscode-crux](https://github.com/Crux-Lang/vscode-crux)
- `docs/` — [SPEC.md](./docs/SPEC.md), [DESIGN.md](./docs/DESIGN.md), [GUIDE.md](./docs/GUIDE.md)
- `scripts/` — self-hosted rebuild and packaging scripts

## Building and Testing

Everything runs from the repo root using the seed binaries in `bin/` (no GCC, Clang, or LLVM needed):

```bash
# Rebuild crux-boot, crux, and crux-tools (verifies gen2 == gen3 bit-for-bit)
bash scripts/rebuild.sh

# Run built-in compiler self-check
./bin/crux selfcheck

# Build and run an example
./bin/crux build --release -o /tmp/http_router examples/http_router.rx && /tmp/http_router
```

Run the test suites:

```bash
./bin/crux-boot compile --target=x86_64-linux-none /tmp/boot_tests bootstrap/tests/run_all.rx
/tmp/boot_tests bootstrap ./bin/crux-boot

./bin/crux build --release -o /tmp/comp_tests compiler/tests/run_all.rx && /tmp/comp_tests
./bin/crux build --release -o /tmp/lib_tests lib/tests/run_all.rx && /tmp/lib_tests
./bin/crux build --release -o /tmp/tools_tests tools/tests/run_all.rx && /tmp/tools_tests
./bin/crux build --release -o /tmp/contrib_tests contrib/tests/run_all.rx && /tmp/contrib_tests

CRUX_BIN=./bin/crux node scripts/test_lsp.mjs
```

## Common Commands

```bash
./bin/crux run <src.rx> [-- args...]
./bin/crux build [--dev|--release] [--target=<triple>] -o <out> <src.rx>
./bin/crux check <src.rx>
./bin/crux summon <tree|why|audit|unused|conflicts|graph> <entry.rx>
./bin/crux verify-seal <bin>
./bin/crux dwo <entry.rx> <out.dwo>
./bin/crux lsp

./bin/crux-tools fmt <file.rx>
./bin/crux-tools lint <file.rx>
./bin/crux-tools doc <file.rx>
./bin/crux-tools lock-check [--forbid=<caps>] <lock.rxd>
./bin/crux-tools resolve [--upgrade] <manifest.rxd>
./bin/crux-tools sbom [--spdx] "@pkg/name" "0.1.0" [lock.rxd]
```

See [docs/GUIDE.md](./docs/GUIDE.md) for the full CLI list, [docs/SPEC.md](./docs/SPEC.md) for language rules, [docs/DESIGN.md](./docs/DESIGN.md) for compiler internals, and [CONTRIBUTING.md](./CONTRIBUTING.md) before opening a PR.

## License

Crux is open-source software dual-licensed under [MIT](./LICENSE-MIT) or [Apache-2.0](./LICENSE-APACHE), at your option. Documentation is `CC-BY-4.0` and small snippets are `CC0-1.0` (see [legal/README.md](./legal/README.md) and [NOTICE](./NOTICE)).
