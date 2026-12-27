# Flare's fcntl, linked beside the libc package's.
#
# Two different declarations of one C function in a program don't compile
# on Linux ("failed to legalize operation 'pop.external_call'"), so this
# file only builds while flare calls it as `libc` declares it: two fixed
# arguments, then the variadic one.

import libc
from std.ffi import c_int
from std.testing import TestSuite, assert_equal, assert_true

from flare.net._libc import _fcntl2
from flare.net._libc_cloexec import F_GETFD, FD_CLOEXEC, _set_cloexec

comptime F_GETFL: c_int = 3


def test_both_declarations_link_and_agree() raises:
    var fds = Array[c_int, 2](fill=-1)
    assert_equal(libc.pipe(fds.unsafe_ptr()), 0)
    assert_equal(_fcntl2(fds[0], F_GETFL, 0), libc.fcntl(fds[0], F_GETFL, 0))
    _set_cloexec(fds[0])
    assert_true((libc.fcntl(fds[0], F_GETFD, 0) & FD_CLOEXEC) != 0)
    _ = libc.close(fds[0])
    _ = libc.close(fds[1])


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
