"""POSIX process-control helpers thin-wrapped over ``external_call``."""

from std.ffi import c_int, external_call
from std.memory import stack_allocation


# ── Signal numbers ──────────────────────────────────────────────────────────

comptime SIGKILL: Int = 9

comptime SIGTERM: Int = 15

comptime SIGINT: Int = 2


@always_inline
def fork() -> Int:
    """Thin wrapper around POSIX ``fork(2)``."""
    return Int(external_call["fork", c_int]())


@always_inline
def waitpid(pid: Int):
    """Thin wrapper around POSIX ``waitpid(2)`` with ``status=NULL`` and ``options=0``.
    """
    # A status pointer rather than NULL, as dista declares waitpid: Mojo
    # allows one signature per C symbol in a program.
    var status = stack_allocation[1, c_int]()
    status[] = 0
    _ = external_call["waitpid", c_int](c_int(pid), status, c_int(0))


@always_inline
def kill(pid: Int, sig: Int) -> Int:
    """Thin wrapper around POSIX ``kill(2)``."""
    if pid <= 0:
        return -1
    return Int(external_call["kill", c_int](c_int(pid), c_int(sig)))


@always_inline
def exit(code: Int = 0):
    """Thin wrapper around POSIX ``_exit(2)``."""
    # Returns nothing, as dista declares it: one signature per C symbol.
    external_call["_exit", NoneType](c_int(code))


@always_inline
def usleep(microseconds: Int):
    """Thin wrapper around POSIX ``usleep(3)``."""
    _ = external_call["usleep", c_int](c_int(microseconds))


@always_inline
def getpid() -> Int:
    """Thin wrapper around POSIX ``getpid(2)``."""
    return Int(external_call["getpid", c_int]())
