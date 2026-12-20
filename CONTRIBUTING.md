# Contributing to Crux

## Ground Rules

CI ([.github/workflows/ci.yml](./.github/workflows/ci.yml)) checks these on every pull request:

- Keep `bootstrap/`, `compiler/`, `lib/`, `tools/`, and `examples/` strictly `.rx` and `.rxd` files (no `.c`, `.h`, or `.hex0` anywhere in the repo).
- `bash scripts/rebuild.sh` must reach a bit-identical 3-generation fixpoint (`gen2 == gen3`) for `crux-boot` and `crux`, and pass W128/UEIA seal verification.
- `crux-tools lint` must exit clean across `compiler/`, `lib/`, `tools/`, `contrib/`, and `examples/`, and `crux summon unused` must report `0 unused imports` on `compiler/main.rx`, `tools/main.rx`, and `examples/*.rx`.
- Do not commit local absolute paths (`/home/<user>/...`) or Python `__pycache__/` directories.

## Style

- Use short lowercase file names; avoid single-file subdirectories (`lib/std/fs.rx`, not `lib/std/fs/fs.rx`).
- Use `camelCase` for functions, locals, and parameters; `PascalCase` for types and constants.
- Prefer `struct`, `enum`, `when`, `T?`, and `T ! E` in Stage-1 code (`compiler/`, `lib/`, `tools/`, `examples/`), and keep side-effecting helpers as void functions rather than returning dummy `0` values.
- Keep lines <= 120 characters, one statement per line, explicit braces. Never name an identifier or file after one of the 39 keywords in [docs/SPEC.md](./docs/SPEC.md).
- Use `say(...)` in user-facing programs and `examples/`; use `put_str(...)` / `put_int(...)` inside the compiler, runtime, and zero-`libc` tests that link directly against `bootstrap/core/`.

### Bootstrap Boundary (`bootstrap/`)

`bootstrap/` compiles with `crux-boot` (the Stage-0 subset) and exports low-level `snake_case` primitives from `bootstrap/core/` (`mem_*`, `str_*`, `extent_*`, `blake3_*`, `os_*`, `put_str`, `put_int`, `read_whole_file`, `map_*`, `ABI_*`, `EXT_FLAG_*`). Leave those names stable and avoid adding new `snake_case` identifiers in Stage-1 trees.

## Local Checks Before Opening a PR

Use `feat/<topic>`, `fix/<topic>`, `refactor/<topic>`, or `docs/<topic>` branches and sign off commits (`git commit -s`).

```bash
# Pure-Crux tree check
test "$(find bootstrap compiler lib tools examples -type f ! -name '*.rx' ! -name '*.rxd' | wc -l)" -eq 0
test "$(find bootstrap compiler lib tools contrib examples extras scripts .github -type f \( -name '*.c' -o -name '*.h' -o -name '*.hex0' \) | wc -l)" -eq 0

# Self-hosted rebuild + dev fixpoint
bash scripts/rebuild.sh
./bin/crux build --dev -o /tmp/s2_dev compiler/main.rx
/tmp/s2_dev build --dev -o /tmp/s3_dev compiler/main.rx
cmp /tmp/s2_dev /tmp/s3_dev

# Native test suites + examples
./bin/crux-boot compile --target=x86_64-linux-none /tmp/boot_tests bootstrap/tests/run_all.rx
/tmp/boot_tests bootstrap ./bin/crux-boot
./bin/crux build --release -o /tmp/comp_tests compiler/tests/run_all.rx && /tmp/comp_tests
./bin/crux build --release -o /tmp/lib_tests lib/tests/run_all.rx && /tmp/lib_tests
./bin/crux build --release -o /tmp/tools_tests tools/tests/run_all.rx && /tmp/tools_tests
./bin/crux build --release -o /tmp/contrib_tests contrib/tests/run_all.rx && /tmp/contrib_tests
for f in examples/*.rx; do ./bin/crux build --release -o /tmp/ex_bin "$f" && /tmp/ex_bin; done

# Unused imports, lint, and host extras
./bin/crux summon unused compiler/main.rx
./bin/crux summon unused tools/main.rx
for f in examples/*.rx; do ./bin/crux-tools lint "$f"; done
CRUX_BIN=./bin/crux node scripts/test_lsp.mjs
python3 -B -m unittest discover -s extras/debuggers -v
node --check scripts/test_lsp.mjs
```

## Licensing

Contributions are accepted under [legal/CONTRIBUTION-TERMS.md](./legal/CONTRIBUTION-TERMS.md) (`MIT OR Apache-2.0` for code, `CC-BY-4.0` for docs, `CC0-1.0` for small snippets).
