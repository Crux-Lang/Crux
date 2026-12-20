"""GDB pretty-printers for Crux native ELF64 binaries.

Usage inside GDB:
    source extras/debuggers/gdb_crux.py

Supported Crux ABI representations:
  - CruxStr    : NUL-terminated UTF-8 pointer or length-prefixed buffer (len at ptr - 8)
  - CruxSlice  : 16-byte struct { ptr: u64, len: i64 }
  - CruxOption : 16-byte struct { tag: i64 (0=none, 1=some), val: i64 }
  - CruxResult : 16-byte struct { tag: i64 (0=ok, 1=err), payload: i64 }
  - CruxExtent : 32-byte header { base: u64, pos: i64, cap: i64, flags: i64 }
"""

try:
    import gdb  # type: ignore
except ImportError:
    gdb = None


def format_crux_option(tag: int, val: int) -> str:
    return "none" if tag == 0 else f"some({val})"


def format_crux_result(tag: int, payload: int) -> str:
    return f"ok({payload})" if tag == 0 else f"err({payload})"


def format_crux_slice(ptr: int, length: int) -> str:
    return f"Slice(ptr=0x{ptr:x}, len={length})"


def format_crux_extent(base: int, pos: int, cap: int, flags: int) -> str:
    return f"Extent(base=0x{base:x}, used={pos}/{cap}B, flags=0x{flags:x})"


def format_crux_str_bytes(raw: bytes, max_len: int = 128) -> str:
    clipped = raw[:max_len]
    text = clipped.decode("utf-8", errors="replace")
    suffix = "..." if len(raw) > max_len else ""
    escaped = text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return f'"{escaped}{suffix}" (len={len(raw)})'


if gdb is not None:
    class CruxOptionPrinter:
        def __init__(self, val):
            self.val = val

        def to_string(self):
            return format_crux_option(int(self.val["tag"]), int(self.val["val"]))

    class CruxResultPrinter:
        def __init__(self, val):
            self.val = val

        def to_string(self):
            return format_crux_result(int(self.val["tag"]), int(self.val["payload"]))

    class CruxSlicePrinter:
        def __init__(self, val):
            self.val = val

        def to_string(self):
            return format_crux_slice(int(self.val["ptr"]), int(self.val["len"]))

    class CruxExtentPrinter:
        def __init__(self, val):
            self.val = val

        def to_string(self):
            return format_crux_extent(
                int(self.val["base"]),
                int(self.val["pos"]),
                int(self.val["cap"]),
                int(self.val["flags"]),
            )

    def crux_lookup_printer(val):
        tname = str(val.type.strip_typedefs().name or "")
        if tname == "CruxOption":
            return CruxOptionPrinter(val)
        if tname == "CruxResult":
            return CruxResultPrinter(val)
        if tname == "CruxSlice":
            return CruxSlicePrinter(val)
        if tname == "CruxExtent":
            return CruxExtentPrinter(val)
        return None

    gdb.pretty_printers.append(crux_lookup_printer)
