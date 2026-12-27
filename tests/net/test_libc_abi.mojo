"""Flare calls C beside a program's own calls through the libc package.

Mojo allows one signature per C symbol in a program, so a binary importing
flare and another library that calls the same functions compiles only if both
declare them alike. This file calls them through `libc`, as dista, objectstore
and the rest do, in the same program as flare's own wrappers, so it builds
only while the two agree.
"""

import libc
from std.ffi import c_int, c_uint
from std.sys.info import CompilationTarget
from std.testing import TestSuite, assert_equal, assert_true

from flare.net import SocketAddr
from flare.net._libc import (
    _close,
    _connect,
    _getaddrinfo,
    _getsockopt,
    _poll,
    _recv,
    _send,
    _setsockopt,
)
from flare.tcp import TcpListener, TcpStream
from flare.utils import exit, fork, waitpid


def _sol_socket() -> c_int:
    return 0xFFFF if CompilationTarget.is_macos() else 1


def _so_reuseaddr() -> c_int:
    return 0x0004 if CompilationTarget.is_macos() else 2


def _so_error() -> c_int:
    return 0x1007 if CompilationTarget.is_macos() else 4


# ── Tests ────────────────────────────────────────────────────────────────────


def test_flare_and_libc_link_together() raises:
    var l = TcpListener.bind(SocketAddr.localhost(0))
    var c = TcpStream.connect(SocketAddr.localhost(l.local_addr().port))
    var s = l.accept()
    var cfd = c._socket.fd
    var sfd = s._socket.fd

    # flare sends, libc receives; then the other way round.
    var one = List[UInt8](length=1, fill=7)
    assert_equal(Int(_send(cfd, one.unsafe_ptr(), 1, 0)), 1)
    assert_equal(one[0], 7)  # keeps `one` alive across the send
    var pfd = List[Int32](length=2, fill=0)
    pfd[0] = sfd
    pfd[1] = 1  # events = POLLIN, revents = 0
    assert_equal(libc.poll(pfd.unsafe_ptr(), 1, 5000), 1)
    assert_equal(pfd[0], sfd)  # keeps `pfd` alive across the poll
    var got = List[UInt8](length=1, fill=0)
    assert_equal(libc.recv(sfd, got.unsafe_ptr(), 1, 0), 1)
    assert_equal(got[0], 7)
    assert_equal(libc.send(sfd, got.unsafe_ptr(), 1, 0), 1)
    assert_equal(got[0], 7)
    pfd[0] = cfd
    pfd[1] = 1
    assert_equal(
        Int(_poll(pfd.unsafe_ptr().unsafe_bitcast[UInt8](), c_uint(1), 5000)), 1
    )
    var back = List[UInt8](length=1, fill=0)
    assert_equal(Int(_recv(cfd, back.unsafe_ptr(), 1, 0)), 1)
    assert_equal(back[0], 7)

    # setsockopt / getsockopt, each way.
    var v = List[c_int](length=1, fill=1)
    assert_equal(
        Int(
            _setsockopt(
                cfd,
                _sol_socket(),
                _so_reuseaddr(),
                v.unsafe_ptr().unsafe_bitcast[UInt8](),
                c_uint(4),
            )
        ),
        0,
    )
    assert_equal(
        libc.setsockopt(cfd, _sol_socket(), _so_reuseaddr(), v.unsafe_ptr(), 4),
        0,
    )
    v[0] = 99
    var vlen = List[c_uint](length=1, fill=4)
    assert_equal(
        Int(
            _getsockopt(
                cfd,
                _sol_socket(),
                _so_error(),
                v.unsafe_ptr().unsafe_bitcast[UInt8](),
                vlen.unsafe_ptr(),
            )
        ),
        0,
    )
    assert_equal(v[0], 0)
    v[0] = 99
    var dlen = List[Int32](length=1, fill=4)
    assert_equal(
        libc.getsockopt(
            cfd,
            _sol_socket(),
            _so_error(),
            v.unsafe_ptr(),
            dlen.unsafe_ptr(),
        ),
        0,
    )
    assert_equal(v[0], 0)
    assert_equal(vlen[0], 4)  # keeps both length cells alive
    assert_equal(dlen[0], 4)

    # The rest fail on a bad fd, through either declaration.
    var addr = List[UInt8](length=16, fill=0)
    assert_equal(Int(_connect(-1, addr.unsafe_ptr(), c_uint(16))), -1)
    assert_equal(libc.connect(-1, addr.unsafe_ptr(), 16), -1)
    assert_equal(addr[0], 0)
    assert_equal(Int(libc.accept(-1)), -1)
    assert_equal(Int(_close(-1)), -1)
    assert_equal(libc.close(-1), -1)
    # Both ends stay open until here: a value dies after its last use, which
    # can be before a call that was passed its `fd` runs.
    c.close()
    s.close()
    l.close()


def test_getaddrinfo_both_declarations() raises:
    var hints = List[UInt8](length=48, fill=0)
    var slot = List[Int](length=1, fill=0)
    var rc = _getaddrinfo(
        "127.0.0.1",
        hints.unsafe_ptr(),
        slot.unsafe_ptr().unsafe_bitcast[UInt8](),
    )
    assert_equal(Int(rc), 0)
    assert_true(slot[0] != 0)
    libc.freeaddrinfo(
        Pointer[NoneType, MutUnsafeUntrackedOrigin](unsafe_from_address=slot[0])
    )
    slot[0] = 0
    var host = String("127.0.0.1")
    rc = libc.getaddrinfo(
        host.as_c_string_span(), hints.unsafe_ptr(), slot.unsafe_ptr()
    )
    assert_equal(Int(rc), 0)
    assert_true(slot[0] != 0)
    libc.freeaddrinfo(
        Pointer[NoneType, MutUnsafeUntrackedOrigin](unsafe_from_address=slot[0])
    )
    assert_equal(hints[0], 0)  # keeps `hints` alive across the calls


def test_fork_exit_waitpid_both_declarations() raises:
    # flare's exit, reaped through libc's waitpid.
    var pid = fork()
    if pid == 0:
        exit(3)
    assert_true(pid > 0)
    var status: c_int = 0
    _ = libc.waitpid(c_int(pid), Pointer(to=status), 0)
    assert_equal((status >> 8) & 0xFF, 3)  # WEXITSTATUS
    # libc's _exit, reaped through flare's waitpid.
    pid = fork()
    if pid == 0:
        libc._exit(0)
    assert_true(pid > 0)
    waitpid(pid)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
