# flare_mlake

[![Used by](https://mojourney.dev/badge/magmalake/flare_mlake/used-by.svg)](https://mojourney.dev/repos/magmalake/flare_mlake#used-by) [![Mojo version](https://mojourney.dev/badge/magmalake/flare_mlake/mojo.svg)](https://mojourney.dev/repos/magmalake/flare_mlake)

**This is not a new networking library. It is a packaged build of
[flare](https://github.com/ehsanmok/flare) by
[Ehsan M. Kermani](https://github.com/ehsanmok), redistributed so that
[magmalake](https://github.com/magmalake) can depend on it.**

Essentially all of the code here — TCP, UDP, TLS, DNS, HTTP/1.1, HTTP/2, HTTP/3,
QUIC, QPACK, WebSocket, gRPC, the reactor, io_uring, the SIMD parsers, the
conformance suite — is upstream's work. flare is a serious piece of engineering
and the credit for it belongs entirely to its author and contributors.

**If you are looking for the project, go upstream:
<https://github.com/ehsanmok/flare>.** Star it there, file issues there, send
pull requests there. This repository is a distribution channel, not a home for
development.

## Why this exists

When this repository started, nothing published flare to a conda channel, so
`pixi` could not resolve it. Since v0.14.0 upstream publishes `flare` to
[mojo-forge](https://prefix.dev/channels/mojo-forge) for linux-64 and
osx-arm64. Two things still keep magmalake on this build: there is no
linux-aarch64 package there, which the arm64 servers need, and the source
deltas below, without which flare does not link beside threads.mojo and dista.

## What differs from upstream

As little as possible. The intent is that this stays a thin layer that could be
deleted at any time.

**Five source deltas**, each small and each worth sending upstream:

- **C functions are declared as threads.mojo, dista and morca declare them**:
  `pthread_create`/`pthread_join` in `flare/runtime/_thread.mojo`, the socket
  calls and `fcntl` in `flare/net/_libc.mojo` and `_libc_cloexec.mojo`,
  `waitpid` and `_exit` in `flare/utils/posix_proc.mojo`. Mojo allows one
  signature per C symbol in a program, so a binary that uses flare beside
  those libraries would not link otherwise.
- **macOS defaults to one shared listener** in `flare/runtime/scheduler.mojo`.
  BSD's `SO_REUSEPORT` does not spread connections across listeners, so the
  per-worker shape runs a multi-worker server on one core.
  `FLARE_REUSEPORT_WORKERS=1` restores it.
- **The FFI shims are also found next to the executable**
  (`flare/utils/_dlopen.mojo`, called from `find_flare_lib` in
  `flare/utils/dylib.mojo`): after `$CONDA_PREFIX/lib`, the executable's
  directory and its `../lib`, then the binary's rpath. The module is the one
  every magmalake tin that loads a library shares, and a missing shim's
  Error says to set `CONDA_PREFIX`.
- **`tests/tools/proto_gen.py` decodes `repeated string`/`bytes` one element
  per field.** They are never packed; decoding them as a packed block fails on
  any real message.
- **Tests for the above** (`tests/test_dylib.mojo`, `tests/net/test_libc_abi.mojo`,
  `tests/net/test_fcntl_decl.mojo`), and `tests/runtime/test_scheduler.mojo`
  asks for per-worker listeners where it checks them.

**Built for Mojo `1.3.0`**, the one toolchain every magmalake tin uses: the
workspace pins `mojo` exactly on the `max` channel, where upstream takes any
`>=1.3.0`, and the recipe pins `mojo-compiler` exactly (a `.mojoc` loads only in
the compiler that built it).

The four upstream pull requests this distribution used to carry (#11, #14,
#15, #16) have all merged upstream.

**Packaging changes** needed to publish and to consume from magmalake. These are
listed in [CHANGELOG.md](CHANGELOG.md) as they are made.

## The import name is still `flare`

The *package* is `flare_mlake`; the *module* is `flare`, unchanged:

```mojo
from flare.http import HttpClient
from flare.grpc import ...
```

This is deliberate. Renaming the module would touch every file, make every
future merge from upstream painful, and turn the eventual switch to an official
flare package into a source-wide rename. As it stands, that switch is a one-line
change to a dependency.

## This repository should not outlive its usefulness

Once upstream's package covers linux-aarch64 and the deltas above are merged
there, magmalake should depend on it and this repository should be archived. It
exists to fill a packaging gap, and it stops being useful when the gap closes.

## License

MIT, © 2025 Ehsan M. Kermani. See [LICENSE](LICENSE), which is unchanged from
upstream. The redistribution and the packaging deltas are offered under the same
terms.

Upstream's own README is preserved verbatim as
[README.upstream.md](README.upstream.md).
