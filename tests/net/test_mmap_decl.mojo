# Flare's mmap and munmap, linked beside the libc package's, which
# memory-region (and so every Iceberg pipeline) uses.
#
# Two different declarations of one C function in a program don't compile
# on Linux ("failed to legalize operation 'pop.external_call'"), so this
# file only builds while flare calls them as `libc` declares them.

import libc
from std.ffi import c_int
from std.sys.info import CompilationTarget
from std.testing import TestSuite, assert_equal, assert_true

from flare.runtime.io_uring_driver import libc_mmap, libc_munmap

comptime PROT_READ_WRITE = 3
comptime MAP_PRIVATE = 2
comptime MAP_ANON = 0x1000 if CompilationTarget.is_macos() else 0x20


def test_both_declarations_link_and_agree() raises:
    var size = 1 << 16
    var a = libc.mmap(
        UInt(size), c_int(PROT_READ_WRITE), c_int(MAP_PRIVATE | MAP_ANON), -1, 0
    )
    assert_true(Int(a) != -1 and Int(a) != 0)
    var p = libc_mmap(size, PROT_READ_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0)
    assert_true(Int(p) != -1 and Int(p) != 0)
    p[] = 42
    assert_equal(Int(p[]), 42)
    assert_equal(libc_munmap(p, size), 0)
    assert_equal(Int(libc.munmap(a, UInt(size))), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
