# Crux Language & CLI Guide

Quick start and CLI reference for `crux` and `crux-tools`. See [SPEC.md](./SPEC.md) for language rules and [DESIGN.md](./DESIGN.md) for compiler internals.

## 1. Repository Layout

- `bin/` — self-hosted binaries (`crux`, `crux-boot`, `crux-tools`) and checksums
- `bootstrap/` — Stage-0 x86-64/C99 bootstrap compiler, low-level runtime, BLAKE3, RXD, verifiers
- `compiler/` — Stage-1 compiler, SSA optimizer, 20 native/Wasm/C99 targets, Split DWARF v5, LSP
- `lib/rt/` and `lib/std/` — zero-`libc` runtime and standard library
- `tools/` — formatter, linter, docgen, RXD tools, package resolver/lockfile/SBOM, REPL
- `examples/` — runnable Crux programs (`http_router`, `json_config`, `kv_store`, `cap_audit`)
- `contrib/` — optional modules (`codel`, `crdt`, `dfir`, `plate`, `tarpit`) and experimental MCU backends (`avr`, `msp430`)
- `extras/` — GDB and LLDB pretty-printers (`debuggers/`); VS Code extension is maintained separately at [Crux-Lang/vscode-crux](https://github.com/Crux-Lang/vscode-crux)
- `scripts/`, `docs/`, `legal/`, `.github/` — build/release scripts, docs, licensing, CI

## 2. Quick Example

```crux
summon std/fmt/json [JsonObj, jsonObjNew, jsonValidate, jsonFindI64]

enum ConfigErr { InvalidJson, PortOutOfRange }

struct ServerConfig {
    port:    i64,
    workers: i64
}

fn loadConfig(raw: Ptr, len: ByteLen) -> ServerConfig ! ConfigErr {
    ensure jsonValidate(raw, len) else { fail ConfigErr.InvalidJson }
    let port: i64 = jsonFindI64(raw, len, "port") ?? 8080
    if port < 1 or port > 65535 { fail ConfigErr.PortOutOfRange }
    let workers: i64 = jsonFindI64(raw, len, "workers") ?? 4
    return ServerConfig { port: port, workers: workers }
}

fn main() -> i64 with io.stdout {
    with extent scratch(1MB) {
        mut doc: JsonObj = jsonObjNew()
        doc.i64("port", 8443)
        doc.i64("workers", 8)
        let payload: Ptr = doc.finish()
        let cfg: ServerConfig = loadConfig(payload, doc.len) catch {
            ServerConfig { port: 8080, workers: 4 }
        }
        say("port:", cfg.port, "workers:", cfg.workers)
    }
    return 0
}
```

## 3. Installing, Building & Testing

Install verified prebuilt binaries from [GitHub Releases](https://github.com/Crux-Lang/Crux/releases/tag/v0.1.0):

```sh
# Linux (x86_64 / aarch64 / riscv64), macOS (Apple Silicon / Intel), or POSIX portable fallback
curl -fsSL https://raw.githubusercontent.com/Crux-Lang/Crux/main/scripts/install.sh | sh
```

```powershell
# Windows x86_64 (PowerShell)
irm https://raw.githubusercontent.com/Crux-Lang/Crux/main/scripts/install.ps1 | iex
```

Or build from source at the repository root (no GCC, Clang, or LLVM needed):

```bash
# 1. Full 3-generation self-hosted rebuild (crux-boot, crux, crux-tools)
bash scripts/rebuild.sh

# 2. All native test suites + examples
TMP=$(mktemp -d)
./bin/crux-boot compile --target=x86_64-linux-none "$TMP/boot_tests" bootstrap/tests/run_all.rx
"$TMP/boot_tests" bootstrap ./bin/crux-boot
./bin/crux build --release -o "$TMP/comp_tests" compiler/tests/run_all.rx && "$TMP/comp_tests"
./bin/crux build --release -o "$TMP/lib_tests" lib/tests/run_all.rx && "$TMP/lib_tests"
./bin/crux build --release -o "$TMP/tools_tests" tools/tests/run_all.rx && "$TMP/tools_tests"
./bin/crux build --release -o "$TMP/contrib_tests" contrib/tests/run_all.rx && "$TMP/contrib_tests"
for f in examples/*.rx; do ./bin/crux build --release -o "$TMP/ex" "$f" && "$TMP/ex"; done

# 3. Host extras & live LSP E2E checks
CRUX_BIN=./bin/crux node scripts/test_lsp.mjs
python3 -B -m unittest discover -s extras/debuggers -v
rm -rf "$TMP"
```

## 4. CLI Reference

### Compiler (`./bin/crux`)
- `crux version | selfcheck | --explain <CODE|LABEL>` — Print version, run built-in self-check, or explain a diagnostic code or plain-English label.
- `crux check [--parallel | --json | --save-cache <out.rxdb> <src.rx> | --verify-cache <in.rxdb>] <file.rx>` — Lex, parse, typecheck, verify extent/security/capability rules, and export/verify RXD query cache plates.
- `crux run [--dev|--release|-O0|-O2] [--target=<target>] [--feature=<f>] <src.rx> [-- args...]` — Compile to a temporary native binary for the host OS/architecture, run it directly (including `say(...)` output), and clean up automatically.
- `crux build [--dev|--release|-O0|-O2] [--target=<target>] [--feature=<f>] [--json] -o <out> <src.rx>` — Build a native binary (`crux dev` and `crux release` are aliases; defaults to the current host OS/architecture).
- `crux summon <tree|why|audit|unused|conflicts|graph> [--target=<t>] [--feature=<f>] [--format svg|dot] <entry.rx> [module]` — Inspect module dependency trees, inclusion chains, capability ceilings, unused imports, conflicts/cycles, and SVG/DOT graphs.
- `crux compile --target=<target> <out> <src.rx>` — Cross-compile to any of the 20 core targets (`x86_64/aarch64/riscv64/i386/armv7/riscv32` Linux, `aarch64-android-none`, `aarch64-macos-none`, `x86_64-darwin-none`, `x86_64/aarch64/i386` Windows, `x86_64-freebsd-none`, `x86_64-openbsd-none`, `x86_64-uefi-none`, `i386-multiboot-none`, `aarch64-image-none`, `riscv64-opensbi-none`, `thumbv7m-none-eabi`, `wasm32-wasi`, and `c99`). Experimental 8/16-bit MCU emitters (`avr`, `msp430`) live in `contrib/mcu/`.
- `crux boot --mode=full <compiler_dir>` — Run the self-hosting verification gate.
- `crux keygen <seed> | sign <bin> <seed> <out.sig> | verify [--require-signed <pub> <sig>] <bin> | blake3 <file>` — RFC 8032 Ed25519 signing, witness verification, and BLAKE3-256 hashing.
- `crux verify-seal <bin> | relink <app> <prov> <out> | seal-cache <dir> <bin> | seal-run <dir> <b3>` — Whole-binary integrity verification, capability-checked relinking, and sealed `memfd` cache execution (legacy aliases `eia-check`, `eia-relink`, `eia-bind`, `eia-run` remain accepted).
- `crux dwo <src.rx> <out.dwo>` — Compile and emit a standard ELF64 Split DWARF v5 `.dwo` object (`.debug_info.dwo`, `.debug_abbrev.dwo`, `.debug_str.dwo`, `.debug_line.dwo`, `.shstrtab`) with real compiled addresses and multi-file decoded line tables.
- `crux check-rxd <file.rxd> | rxd-compile <in.rxd> <out.rxdb> | rxd-inspect <file.rxdb>` — Validate, compile, and inspect RXD v1 manifests.
- `crux lsp` — Unified JSON-RPC 2.0 Language Server over stdio (diagnostics, symbols, hover, definition, completion, formatting, semantic tokens, code actions, OS capability audit).

### Developer Toolchain (`./bin/crux-tools`)
- `crux-tools fmt <file.rx>` — Format Crux source to stdout.
- `crux-tools lint [--dead] <file.rx>` — Static security and style linter.
- `crux-tools doc <file.rx>` — Extract Markdown API documentation.
- `crux-tools rxd-codegen <pfx> <file.rxd>` / `rxd-reverse <file.rxdb>` — Generate zero-copy `.rx` accessors or serialize `.rxdb` back to `.rxd`.
- `crux-tools sbom [--spdx] <name> <ver> [lock.rxd]` / `vendor [--offline] <dir> [lock.rxd]` — Load an optional `crux.lock.rxd` and emit a CycloneDX 1.5 or SPDX 2.3 JSON SBOM, or an offline `vendor.rxd` manifest.
- `crux-tools lock-check [--forbid=<caps>] [--edge=<parent:child[:caps]>] <lock.rxd> [b3_hex]` / `semver <ver> <range>` / `resolve [--upgrade] <manifest.rxd|graph>` — Enforce RXD lockfile seals, embedded `edges:`, and capability policies; check SemVer ranges; or solve transitive dependency graphs.
- `crux-tools eval <expr>` — Evaluate an expression in the REPL evaluator.
