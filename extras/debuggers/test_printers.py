"""Unit tests for the Crux GDB and LLDB pretty-printer formatters."""

import unittest

import gdb_crux
import lldb_crux


class GdbPrinterTests(unittest.TestCase):
    def test_option(self):
        self.assertEqual(gdb_crux.format_crux_option(0, 0), "none")
        self.assertEqual(gdb_crux.format_crux_option(1, 42), "some(42)")

    def test_result(self):
        self.assertEqual(gdb_crux.format_crux_result(0, 7), "ok(7)")
        self.assertEqual(gdb_crux.format_crux_result(1, 1001), "err(1001)")

    def test_slice_and_extent(self):
        self.assertEqual(gdb_crux.format_crux_slice(0x401000, 16), "Slice(ptr=0x401000, len=16)")
        self.assertEqual(
            gdb_crux.format_crux_extent(0x700000, 256, 4096, 1),
            "Extent(base=0x700000, used=256/4096B, flags=0x1)",
        )

    def test_string_escaping_and_truncation(self):
        self.assertEqual(gdb_crux.format_crux_str_bytes(b"hello\ncrux"), '"hello\\ncrux" (len=10)')
        clipped = gdb_crux.format_crux_str_bytes(b"abcdef", max_len=3)
        self.assertEqual(clipped, '"abc..." (len=6)')


class LldbSummaryTests(unittest.TestCase):
    def test_option(self):
        self.assertEqual(lldb_crux.summarize_option(0, 0), "none")
        self.assertEqual(lldb_crux.summarize_option(1, -9), "some(-9)")

    def test_result(self):
        self.assertEqual(lldb_crux.summarize_result(0, 123), "ok(123)")
        self.assertEqual(lldb_crux.summarize_result(1, 2001), "err(2001)")

    def test_slice_and_extent(self):
        self.assertEqual(lldb_crux.summarize_slice(0x200000, 32), "Slice[len=32 @ 0x200000]")
        self.assertEqual(
            lldb_crux.summarize_extent(0x800000, 1024, 4096, 3),
            "Extent[1024/4096B (25%) base=0x800000 flags=0x3]",
        )
        self.assertEqual(lldb_crux.summarize_extent(0x800000, 0, 0, 0), "Extent[0/0B (0%) base=0x800000 flags=0x0]")

    def test_string(self):
        self.assertEqual(lldb_crux.summarize_str(b"crux-lldb"), '"crux-lldb" (len=9)')


if __name__ == "__main__":
    unittest.main()
