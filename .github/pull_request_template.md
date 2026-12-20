## Summary

What does this PR change and why?

Related issue: Closes #

## Track(s) Touched

- [ ] `compiler/`
- [ ] `bootstrap/`
- [ ] `lib/`
- [ ] `tools/`
- [ ] `extras/` (VS Code, debuggers)
- [ ] `docs/`, `scripts/`, or `.github/`

## Verification Checklist

- [ ] `0` non-`.rx`/`.rxd` files inside `bootstrap/`, `compiler/`, `lib/`, `tools/` and `0` `.c`/`.h`/`.hex0` files added
- [ ] Touched `.rx` files in `compiler/`, `lib/`, and `tools/` follow `camelCase` / `PascalCase` style
- [ ] `bash scripts/rebuild.sh` completes with bit-identical `gen2 == gen3` fixpoint
- [ ] Relevant native test suites pass (`boot_tests`, `comp_tests`, `lib_tests`, `tools_tests`)
- [ ] Host extras checks pass (if `extras/` or `scripts/` changed)

## Contributor Sign-off

By opening this PR, I confirm compliance with [legal/CONTRIBUTION-TERMS.md](../legal/CONTRIBUTION-TERMS.md) (`MIT OR Apache-2.0`) and have included `Signed-off-by:` in my commits.
