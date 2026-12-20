# Third-Party Code and Host Tools

## Core toolchain

The core Crux compiler, runtime, and standard library are self-hosted with no bundled third-party C libraries, LLVM dependencies, or external runtime crates.

## Companion tools and host build utilities

External companion packages (such as editor integrations) and host tools used optionally during cross-verification or packaging (such as system C compilers, emulators, or test runners) remain outside the compiled Crux output and carry their own respective licenses.

Whenever any third-party library, font, icon, or external package is added to the repository, record its name, copyright holder, and SPDX license identifier here before release.
