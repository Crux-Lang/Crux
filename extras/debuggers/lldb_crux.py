"""LLDB summary providers for Crux native ELF64/Mach-O binaries.

Usage inside LLDB:
    command script import extras/debuggers/lldb_crux.py
"""

try:
    import lldb  # type: ignore
except ImportError:
    lldb = None


def summarize_option(tag: int, val: int) -> str:
    return "none" if tag == 0 else f"some({val})"


def summarize_result(tag: int, payload: int) -> str:
    return f"ok({payload})" if tag == 0 else f"err({payload})"


def summarize_slice(ptr: int, length: int) -> str:
    return f"Slice[len={length} @ 0x{ptr:x}]"


def summarize_extent(base: int, pos: int, cap: int, flags: int) -> str:
    pct = (pos * 100 // cap) if cap > 0 else 0
    return f"Extent[{pos}/{cap}B ({pct}%) base=0x{base:x} flags=0x{flags:x}]"


def summarize_str(raw: bytes, max_len: int = 128) -> str:
    body = raw[:max_len].decode("utf-8", errors="replace").replace("\n", "\\n")
    ellipsis = "..." if len(raw) > max_len else ""
    return f'"{body}{ellipsis}" (len={len(raw)})'


def _child_int(valobj, name: str) -> int:
    child = valobj.GetChildMemberWithName(name)
    return child.GetValueAsSigned(0) if child and child.IsValid() else 0


def crux_option_summary(valobj, _internal_dict):
    return summarize_option(_child_int(valobj, "tag"), _child_int(valobj, "val"))


def crux_result_summary(valobj, _internal_dict):
    return summarize_result(_child_int(valobj, "tag"), _child_int(valobj, "payload"))


def crux_slice_summary(valobj, _internal_dict):
    return summarize_slice(_child_int(valobj, "ptr"), _child_int(valobj, "len"))


def crux_extent_summary(valobj, _internal_dict):
    return summarize_extent(
        _child_int(valobj, "base"),
        _child_int(valobj, "pos"),
        _child_int(valobj, "cap"),
        _child_int(valobj, "flags"),
    )


def __lldb_init_module(debugger, _internal_dict):
    mod = __name__
    for ty, fn in [
        ("CruxOption", "crux_option_summary"),
        ("CruxResult", "crux_result_summary"),
        ("CruxSlice", "crux_slice_summary"),
        ("CruxExtent", "crux_extent_summary"),
    ]:
        debugger.HandleCommand(f"type summary add -F {mod}.{fn} {ty}")
