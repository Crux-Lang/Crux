# Crux Contrib (Optional & Experimental Modules)

Modules here are outside the core v0.1 compiler and standard library surface. They compile and pass their own test suite, and can be imported directly or split into standalone packages as the ecosystem matures.

## Contents

- `codel.rx` — RFC 8289 Controlled Delay (CoDel) queue admission limiter
- `crdt.rx` — State-based CRDTs (`GCounter`, `PNCounter`, `LWWRegister`, `ORSet`)
- `dfir.rx` — BLAKE3 hash-chained forensic audit log
- `plate.rx` — Copy-on-write transactional key-value store backed by RXD plates
- `tarpit.rx` — Token-bucket rate limiter with exponential backoff
- `mcu/avr.rx` — Experimental 8-bit AVR ELF32 backend
- `mcu/msp430.rx` — Experimental 16-bit MSP430 ELF32 backend

## Running Contrib Tests

```bash
./bin/crux build --release -o /tmp/contrib_tests contrib/tests/run_all.rx && /tmp/contrib_tests
```
