# Roadmap: Networking (`lib/net`, `lib/net/addr`, `lib/net/sim`) and the `NetSys` Basis Extension

Rune can already talk to a network, through the Basis Library's optional
`Socket`, `INetSock` and `NetHostDB` and Rune's own `INet6Sock`
([socket.sml](../../../lib/basis/socket.sml),
[inet6sock_sig.sml](../../../lib/basis/inet6sock_sig.sml)). Those are
faithful to the specification, and that is all they are meant to be. They are
not a foundation that the future HTTP, DNS and BitTorrent clients and servers
can be built on:

- **Every byte is copied, often twice.** `recvArr` mallocs a C buffer, makes a
  heap string from it and copies that into the array. `sendArr` builds a vector
  one interpreted call per byte (`Word8ArraySlice.vector` is `V.tabulate`,
  [mono_array_slice_fn.sml:62](../../../lib/basis/mono_array_slice_fn.sml)).
- **Non-blocking I/O costs three extra system calls per call.** The `NB` forms
  do `F_GETFL`, `F_SETFL`, the call, then `F_SETFL` again, with a `posix_const`
  lookup by name each time ([socket.sml:101-110](../../../lib/basis/socket.sml)).
- **Name resolution is IPv4-only, blocking and silent.** It is
  `gethostbyname`: no `getaddrinfo`, no AAAA records, no reason for a failure,
  and no deadline ([sys_posix.c:1326-1349](../../../runtime/sys/sys_posix.c)).
- **There is no scalable readiness.** `OS.IO.poll` rebuilds its lists, and
  runs `fstat` and `isatty` on every descriptor, on every call. There is no
  epoll; Windows re-scans mixed sets every 10 ms.
- **There is no way to express a dual-stack program.** The Basis's
  `'af sock_addr` fixes the family statically, but a client learns at run time
  whether DNS gave it IPv4 or IPv6.
- **Process-level hazards.** POSIX sockets are not close-on-exec, so every
  `Subprocess` child inherits them. A `write()` to a socket whose peer has gone
  raises SIGPIPE and kills the process; only `send`/`sendto` pass
  `MSG_NOSIGNAL`.
- **No timeouts, no concurrency.** There are no deadlines on any operation. The
  runtime is single-threaded with no threads, fibers or continuations, so
  concurrency today means one `poll` loop per program (`lib/zmtp`,
  `lib/test/runner`, `src/lsp`, `src/dap`, each with its own).

This roadmap specifies a networking stack that is complete today on the
current single-threaded runtime and whose *only* moving part, when the
[concurrent runtime](../concurrent-runtime/concurrent-runtime.md) lands with
green threads and io_uring / Windows completion ports, is one backend behind
one seam:

- **`NetSys` (`lib/basis`, `Status: extension`, `host=no`, `M1`, `M4`,
  `M6`-`M7`, `M9`).** A thin, total, allocation-free-on-the-hot-path Basis
  extension over new primitives:
  - Sockets are created non-blocking and close-on-exec. On Windows they are
    already overlapped and non-inheritable, so they can later be attached to an
    IOCP.
  - Reads go into a `Word8Array` in place; writes come from `Word8Vector` /
    `Word8Array` slices and gather lists.
  - Addresses use one canonical encoding at the primitive boundary, so SML
    never sees a `sockaddr`.
  - Results carry their own error code (io_uring's convention), with no global
    `errno`, so the calls are reentrant.
  - Socket options are named by Rune's own ids, translated per platform.
  - Waiting is a single-handle wait, and a persistent poller (epoll on Linux,
    `poll(2)` on other POSIX systems, `WSAPoll` on Windows). Ctrl-C interrupts
    both.
  - `getaddrinfo` / `getnameinfo` (`GetAddrInfoW`), interface enumeration
    (`getifaddrs` / `GetAdaptersAddresses`), `recvmsg` / `sendmsg` with
    ancillary data, batched datagrams with GSO/GRO, and `sendfile` /
    `TransmitFile`.
- **`lib/net/addr` (Tier A, all six hosts, `M2`).** Pure network addresses as
  values:
  - `IpAddr`: IPv4 and IPv6, strict RFC 4291 / RFC 5952 text, and the IANA
    special-purpose registries.
  - `IpPrefix`: CIDR (RFC 4632).
  - `IpTrie` and `IpSet`: longest-prefix match and prefix sets.
  - `SockAddr`: IP and port with IPv6 flow and zone, or a Unix path.
  - `HostPort`: `host:port` text, including `[v6%zone]:port`.
  - `MacAddr`.

  The future DNS, HTTP, X.509 and BitTorrent *codecs* can stay host-portable on
  top of it.
- **`lib/net` (Rune-only, `M3`-`M9`).** Direct-style networking:
  - `Tcp`, `Udp`, `UnixSocket` and `NetConn`.
  - `NetResolver`, the system resolver as a replaceable value, plus RFC 8305
    Happy Eyeballs.
  - `NetInterface`, `SockOpt` (typed option keys) and `NetDeadline`
    (per-direction deadlines on a monotonic clock).
  - `NetError`: one exception and a datatype of failure kinds.
  - `NetStream`: a byte stream as a value, with bounded buffered readers and
    writers and `BinIO` / `TextIO` adapters. A future `lib/tls` and the test
    doubles plug in here.
  - `NetBuffer`: stable buffer pools, the hook for io_uring registered buffers.
  - `NetCompat`: Basis `Socket` interop and systemd socket activation.
  - `NetLoop`: a completion-style event loop that gives concurrency on today's
    runtime.
  - All of it goes through **`NetDriver`, the one seam that decides how to
    wait**.
- **`lib/net/sim` (Rune-only, `M8`).** `SimNet`, a deterministic simulated
  network: virtual clock, latency, loss, reordering, partitions, seeded. It
  provides a `NetDriver` and a `NetLoop`, so protocol libraries are tested
  without sockets and without flakiness. It also comes with **the driver
  conformance suite** that every present and future driver must pass.
- **The retrofit contract (`D13`, `M10`).** Nine rules (`R1`-`R9`) keep the
  concurrent runtime's arrival a backend swap:
  - an operation-shaped seam;
  - a buffer contract that is valid for completion I/O;
  - per-direction connection state;
  - reentrant C;
  - handles born retrofit-ready;
  - time owned by the driver;
  - a lint that keeps `NetSys` out of everything but the drivers.

  `M10` also includes an io_uring / IOCP *rehearsal* against the real kernel
  and the Windows 11 host, and a requirements section handed to the
  concurrent-runtime roadmap.

Written on 2026-12-13 against `9efdc7cf11`, in the `tidy-sailor` worktree.

What it rests on:

- **Codebase audit:** `lib/basis/{socket,runenet,netdb,inetsock,inet6sock,inet6sock_sig,osio,runtime_sig,shm_sig,pty_sig,library.build,word8array,mono_array_slice_fn,runebytes}.sml`,
  `src/isa/prims.sml` (the socket and netdb primitives, lines 471-560),
  `runtime/prims.c` (1547-1770, 2494-2525), `runtime/sys/sys.h` (101-120,
  239-277), `sys_posix.c`, `sys_win.c`, `sys_none.c`, `docs/runtime.md` (*What
  C can hold*, *The system layer*, the interrupt), `docs/build.md` (*A
  library's header*, *Virtual libraries*), `docs/doc-comments.md`, the
  `basis.socket` / `basis.netdb` / `basis.inet6sock` / `basis.shm` /
  `basis.pty` rows of `docs/language.md`, `lib/zmtp`, `lib/jsonrpc`,
  `lib/terminal`, `lib/test/property/basis`, `tests/runner/{libhosts,tools,exampleprojects,protocolchecks}.sml`,
  `tests/basis/deviations.txt` (694-760, 889-898), `tests/lib/deviations.txt`,
  and the [sqlite roadmap](sqlite.md)'s `Shm` extension as the precedent for
  a Basis extension made for a library.
- **Reference implementations** (under `/home/ruud/reference`):
  - Go: `src/internal/poll/fd_unix.go` (try, then park on `EAGAIN`, read at
    lines 141-171), `fd_windows.go`, `src/runtime/netpoll_epoll.go`,
    `src/net/dial.go`.
  - tokio: `tokio/src/net/tcp/stream.rs`.
  - libuv: `src/unix/linux.c`. Its io_uring ring carries file operations and
    `EPOLL_CTL` batching only; sockets stay on epoll. `src/win/tcp.c` is the
    IOCP side.
  - JDK: `sun/nio/ch/Poller.java`, the poller under virtual threads.
  - GHC: `libraries/base/src/GHC/Event{,/Windows}`, the epoll and WinIO
    managers.
  - SML/NJ CML: `libraries/cml/src/Sockets/cml-socket-sig.sml`, events for
    accept and receive.
  - MLton: `basis-library/net/*.sig`.
- **Machine checks done for this roadmap:**
  - Linux 6.18 (WSL2) with `io_uring_disabled = 0`; `::1` is present on
    loopback.
  - `unshare -rn` followed by `tc qdisc add dev lo root netem delay 10ms loss 1%`
    works unprivileged here, which is the fault-injection tier of `M11`.
  - `ping_group_range` is `1 0`, so unprivileged ICMP sockets are off by
    default (relevant to the optional `M12`).
  - Python 3.12.3 with `ipaddress`, `socket` and `asyncio` is available as an
    interoperability and differential oracle.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap: the audit, `D1`-`D16`, the retrofit contract `R1`-`R9`, the draft signatures, experiments `E1`-`E7`, the `M0`-`M13` DAG | `9efdc7cf11` | done |
| M1 | `NetSys` core: primitives `net_socket` ... `net_wait` in `src/isa/prims.sml` (`make isa`), `runtime/sys/{sys.h,sys_posix.c,sys_win.c,sys_none.c}`, `runtime/prims.c`, the canonical address encoding, in-place byte-array I/O (a `Word8Array` view the seal hides), Rune option ids, `lib/basis/{netsys_sig,netsys,seal_netsys}.sml`, host shims, `docs/bytecode.md`, `basis.netsys` row and `tests/lang/basis.netsys_*`, fixes `F1` and `F2` | M0 | done |
| M2 | `lib/net/addr` (Tier A): `IpAddr`, `IpPrefix`, `IpTrie`, `IpSet`, `SockAddr`, `HostPort`, `MacAddr`; RFC vectors, properties, a Python `ipaddress` / IANA CSV differential; `tests/runner/libhosts.sml` | M0 | done |
| M3 | `lib/net` core: `NetError`, `NetDeadline`, `SockOpt`, `NetDriver` with the sync driver, `NetConn`, `Tcp` (connect, listen and accept, dual-stack, deadlines), `Udp` basics, `UnixSocket`, `NetCompat`; loopback suites on Linux and Windows | M1, M2 | done |
| M4 | Names: `NetSys` resolve / nameInfo / interfaces; `NetResolver` (system, custom, static, the `localhost` rule), `NetInterface`, zone names, RFC 8305 Happy Eyeballs in `Tcp.connectHost` | M3 | done |
| M5 | `NetStream`: streams as values, bounded `Reader` and `Writer`, `limit`, `copy`, the `BinIO` / `TextIO` adapters, scripted test doubles | M3 | done |
| M6 | `NetSys.Poller` (epoll / `poll(2)` / `WSAPoll`) and `NetLoop`, the completion-style event loop (timers, accept, connect, read, write, datagrams, watching foreign descriptors); multi-handle listeners | M3 | done |
| M7 | Datagrams in full: `recvmsg` / `sendmsg` with ancillary data (`PKTINFO`, ECN/TOS, TTL, truncation), multicast (ASM and SSM), broadcast, don't-fragment and PMTU, batched I/O (`recvmmsg` / `sendmmsg`, `UDP_SEGMENT` / `UDP_GRO`) | M3, M6 | done |
| M8 | `lib/net/sim` (`SimNet`) and the **driver conformance suite**, run on the sync and simulated drivers | M4, M6 | done |
| M9 | Performance: `NetBuffer` pools, `sendFile` (`sendfile` / `TransmitFile`), fix `F5` (`Word8ArraySlice.vector` as one copy), budgets for system calls and allocation, benchmarks `E1`/`E2`; the Basis `Socket`, `INetSock`, `INet6Sock` and `NetHostDB` rebased on `NetSys` and the old primitives retired; fixes `F3`-`F8` | M5, M6, M7 | done |
| M10 | Retrofit readiness: the `R1` lint, the conformance suite as a gate, the requirements section (with `E3`/`E4` handed over) added to the concurrent-runtime roadmap | M8, M9 | done |
| M11 | External oracles and fault injection: Python peers in `bin/rune-protocol-check`, the netem namespace tier (`E6`), the Windows and portability matrix for `lib/net` | M4, M7, M8 | done |
| M12 | `Icmp`: echo over unprivileged datagram ICMP sockets (Linux) and `IcmpSendEcho2` (Windows) | M7 | done |
| M13 | Examples (`examples/net/`, `RuneOnly`), `runedoc` docs, Makefile and runner wiring, AGENTS.md Rune-only list, `docs/plans/weak-points.md`, sign-off | M10, M11 | done |

Gates: **G1 "first bytes"** (M1-M3: TCP, UDP and Unix echo on `lib/net` on
Linux, on Windows, and on the 32-bit and big-endian portability VMs), **G2
"feature complete"** (M4-M7), **G3 "retrofit ready"** (M8-M10), **G4 release**
(M11-M13).

```mermaid
flowchart TD
  M0["M0: Roadmap & draft signatures"]
  M1["M1: NetSys core (sockets, addresses, in-place I/O, wait)"]
  M2["M2: lib/net/addr (portable addresses)"]
  M3["M3: lib/net core (driver, Tcp, Udp, UnixSocket)"]
  M4["M4: Resolver, interfaces, Happy Eyeballs"]
  M5["M5: NetStream, Reader/Writer, BinIO/TextIO"]
  M6["M6: Poller & NetLoop"]
  M7["M7: Datagrams in full (msg, multicast, batch)"]
  M8["M8: lib/net/sim & driver conformance suite"]
  M9["M9: Buffers, sendFile, budgets, benchmarks"]
  M10["M10: Retrofit readiness & io_uring/IOCP rehearsal"]
  M11["M11: Python oracles, netem tier, matrix"]
  M12["M12: Icmp"]
  M13["M13: Examples, docs, wiring, sign-off"]

  M0 --> M1
  M0 --> M2
  M1 --> M3
  M2 --> M3
  M3 --> M4
  M3 --> M5
  M3 --> M6
  M3 --> M7
  M6 --> M7
  M4 --> M8
  M6 --> M8
  M5 --> M9
  M6 --> M9
  M7 --> M9
  M8 --> M10
  M9 --> M10
  M4 --> M11
  M7 --> M11
  M8 --> M11
  M7 -.-> M12
  M10 --> M13
  M11 --> M13
  M12 -.-> M13
```

M1 and M2 are independent (runtime vs pure SML); M4, M5, M6 run in parallel
once M3 lands.

---

## What Rune has today (audit)

### The primitives and the system layer

| Fact | Where |
|---|---|
| 23 socket and netdb primitives, all `effects = anything`; addresses are `sockaddr` bytes in strings | `src/isa/prims.sml:471-560` |
| `socket_recv` mallocs `n` bytes, receives, copies into a fresh heap string and frees | `runtime/prims.c:1603-1617` |
| `socket_send` sends from the heap string directly; the copy is in SML (`Word8VectorSlice.vector` is `string_extract`; `Word8ArraySlice.vector` is a per-element `tabulate`) | `prims.c:1582`; `mono_array_slice_fn.sml:62` |
| No primitive reads into or writes from a `Word8Array` in place; only `bytes_*` take a `bytearray` | `prims.sml:773-786` |
| The GC allows a primitive to pass a pointer into a byte array for the length of a call that does not allocate; large objects (8 KiB and up) never move; `vm_pin`/`vm_unpin` exist in C but no primitive uses them | `docs/runtime.md:719-736`; `runtime/heap.c:324-355` |
| `Word8Array` is sealed opaquely where it is declared, so even the Basis cannot hand one to a primitive | `lib/basis/word8array.sml:9` |
| Results come back through static buffers (`address[128]`, `strings[8192]`); failures go through a global `sys_errno` | `sys_posix.c:863, 1122`; `prims.c:821` |
| POSIX `socket()` and `accept()` have no `SOCK_CLOEXEC` / `SOCK_NONBLOCK`; `sys_spawn_with` closes nothing | `sys_posix.c:1128, 1143, 699-730` |
| `MSG_NOSIGNAL` on `send`/`sendto` only (defined to 0 where missing); SIGPIPE is not ignored | `sys_posix.c:1145-1156` |
| `sys_poll` loops on `EINTR` with the full timeout and never looks at the interrupt flag, so `p_os_poll`'s interrupt branch is dead on POSIX, contrary to `docs/runtime.md:860-862` | `sys_posix.c:458`; `prims.c:2511-2517` |
| The `poll` timeout `(int)((us+999)/1000)` overflows past ~24.8 days | `sys_posix.c:445-466` |
| Windows: sockets are numbered in a table from `SOCKET_BASE 0x40000000`, created by `WSASocketW(..., WSA_FLAG_OVERLAPPED \| WSA_FLAG_NO_HANDLE_INHERIT)`, UDP connection-reset reporting off, WSA errors mapped to POSIX numbers, `WSAPoll` for sockets, `accept` forces blocking, `SO_REUSEADDR` only remembered | `sys_win.c:271-364, 1222-1344, 2248-2549` |
| `sys_posix.c` already has `#if defined(__linux__)` and `__APPLE__` blocks; the targets tested are Linux (x86-64, aarch64, i386, ppc64 under qemu) and Windows: no BSD or macOS | `sys_posix.c:806-832`; `.github/workflows` |
| `sys_none.c` fails every socket call with `ENOSYS`; the xc1 host shims do the same | `sys_none.c:191-223`; `tests/basis/host/rune-prim.sml:1523-1553` |
| A monotonic clock exists (`CLOCK_MONOTONIC` / `QueryPerformanceCounter`) as `Runtime.clock`, in microseconds; `Time.now` and `Timer` are wall-clock | `runtime_sig.sml:369-378`; `timer.sml:43` |
| An image restores no sockets; the Windows fork emulation hands sockets to the child | `docs/runtime.md:1223-1237` |

### The libraries

- **No common byte-stream or transport type exists.** `lib/zmtp` is the only
  library that opens sockets. It is IPv4-only, uses string-ref buffers and an
  `NB` + `Socket.select` loop with `Time.now` deadlines
  (`lib/zmtp/zmtp.sml:201-283`), and it is Tier A (in
  `tests/runner/libhosts.sml:57-58`, with Jupyter).
- **The protocol libraries are already "sans-I/O" readers.** `ZmtpWire.feed`,
  `Framing.feed` (`lib/jsonrpc`) and the LSP and DAP values take bytes and
  return frames, which is the shape this roadmap recommends to the future
  protocol roadmaps (`D12`).
- **Bytes travel as `string` in the protocol libraries, and as `Word8Vector`
  in binary, digest, compress and encoding.** In Rune a `Word8Vector.vector`
  *is* a string (`word8vector.sml:36-37`; `Byte.bytesToString` is the
  identity), so the two cost nothing to convert.
- **Neighbours `lib/net` uses or is used by:**
  - `lib/random`, for `net/sim`.
  - `lib/test/unit` and `lib/test/property`.
  - `lib/binary`'s `ByteBuf`, for future codecs.
  - `lib/uri` (`host = RegName | IPv4 of string | IPv6 of string`), which
    future HTTP turns into a `HostPort`.
  - `lib/idna` (`Idna.toAscii` before a name is resolved).
  - `lib/digest`, which has **no SHA-1**. BitTorrent v1 info-hashes and the
    WebSocket handshake will need it; that is handed to those roadmaps.
- **No priority queue.** `lib/collections` has none (lib-refactor1 D10), so
  `NetLoop`'s timer heap is its own.
- **Rune-only status is mechanical.** A library is Rune-only by being absent
  from `LibHosts.tests`, with `gate = RuneOnly` on its examples.
- **Virtual libraries exist but do not fit the default seam.** They
  (`docs/build.md`, *Virtual libraries*) make a program name an implementation
  and call through `RuneDynamic.take`, which is why `D13` does not use them.

---

## Literature and implementations

| System | Model | What `lib/net` takes from it |
|---|---|---|
| **Go** (`internal/poll`, netpoller) | Blocking API on goroutines; the socket is non-blocking underneath; `EAGAIN` parks the goroutine until epoll/kqueue says it is ready; IOCP with overlapped operations on Windows; `SetReadDeadline` / `SetWriteDeadline` per connection; a pure-Go resolver beside the cgo one; Happy Eyeballs in `net.Dialer` | The sync driver *is* `fd_unix.go`'s loop, with "park" being a one-handle `poll` today and a fiber park tomorrow (`D3`). Per-direction deadlines (`D6`). Resolver as a replaceable value (`D9`). Close wakes pending operations (`R4`). |
| **Java Loom** (JEP 444, `sun.nio.ch.Poller`) | Virtual threads; blocking socket calls on them become park + poller | Confirms `D3` at scale: a blocking-looking API stays the right API after green threads arrive. |
| **GHC** (`GHC.Event`, WinIO) | Green threads; `threadWaitRead` over epoll/kqueue; an IOCP manager since 9.0; large byte arrays implicitly pinned | Same as Go; pinning for large buffers matches Rune's large-object space (`D4`). |
| **OCaml 5 Eio** | Direct style via effects; `eio_linux` on io_uring with off-heap `Cstruct` buffers; `eio_posix` on poll; flows as source/sink | Backend-swappable direct style; a stable buffer type for completion I/O (`NetBuffer`, `D4`). |
| **tokio / mio** | Readiness (`readable()`, `try_read`) over epoll/kqueue; Windows readiness emulated through AFD | Readiness-shaped public APIs force AFD-style hacks on Windows. `lib/net`'s public operations are completion-shaped and readiness stays inside a backend (`D4`, `D5`). |
| **tokio-uring** | Owned buffers (`BufResult`): the kernel holds the buffer until completion; cancellation leaks it to the driver | The buffer contract `R3`: when an operation returns, the system no longer holds its buffer; on a timeout nothing was transferred, and a completion that races the cancellation wins. |
| **libuv** | Completion-style callbacks (`uv_read_start`, `uv_write`) over epoll on Unix and IOCP on Windows; io_uring for files and `EPOLL_CTL` batching, sockets left on epoll | `NetLoop` is completion-style for the same reason libuv is (`D5`). libuv's choice is evidence that io_uring must *earn* its place for sockets: `R9` keeps the readiness path permanently and `E3` measures. |
| **.NET** | `Socket.ReceiveAsync(Memory<byte>)`, pinned via the Pinned Object Heap; IOCP on Windows, epoll on Linux | A long-lived pinned pool for I/O buffers (`NetBuffer.pool`). |
| **SML/NJ CML** | `CML_SOCKET`: `acceptEvt`, `recvVecEvt`, ... as first-class events over the Basis `SOCKET` | Events as a model a concurrency library can build *on top* of `lib/net` once fibers exist; out of scope here, but the operation-shaped seam supports it. |
| **MLton, Poly/ML, MLKit** | The Basis `Socket` only; host bugs are recorded (`MLKit` has no `acceptNB`; Poly/ML's `recvVecNB` blocks) | Confirms that a portable socket library on the Basis is not a viable base for the I/O part (`D1`). |
| **Erlang** `gen_tcp` / `socket` | Active and passive modes; `{active, once}` flow control | `NetLoop.read` delivers one completion per request (passive, flow-controlled). An "active" multishot read is added only where io_uring's multishot receive makes it pay. |
| **Python** h11, hyper, quinn-proto | "Sans-I/O" protocol cores driven by thin I/O layers | `D12`: the recommended shape for `lib/http`, `lib/dns` and `lib/bittorrent`. |

---

## Architectural decisions (`D1`-`D16`)

### D1: Three libraries and one Basis extension

```mermaid
flowchart LR
  basis["lib/basis: NetSys (extension, host=no) + Socket/INetSock/INet6Sock (unchanged)"]
  addr["lib/net/addr (Tier A, Basis only): IpAddr, IpPrefix, IpTrie, IpSet, SockAddr, HostPort, MacAddr"]
  net["lib/net (Rune-only): NetDriver, Tcp, Udp, UnixSocket, NetConn, NetStream, NetLoop, ..."]
  sim["lib/net/sim (Rune-only): SimNet + driver conformance"]
  future["future: lib/dns, lib/http, lib/tls, lib/bittorrent (codecs over net/addr; I/O over net)"]
  rnd["lib/random"]

  basis --> net
  addr --> net
  net --> sim
  addr --> sim
  rnd --> sim
  addr --> future
  net -.-> future
```

| Candidate | Verdict | Rationale |
|---|---|---|
| Extend the Basis `Socket` / `INetSock` | **Rejected** | Sealed to the specification (`AGENTS.md`: "a program sees of a basis structure what its signature names"); the family is a phantom type fixed statically; the `NB` semantics ("switch the descriptor for the call") are documented behaviour. The Basis structures keep their specified behaviour; their *implementation* is rebased on `NetSys` in `M9` (owner decision Q4). |
| One portable library over the Basis `Socket` | **Rejected** | No `getaddrinfo`, no IPv6 resolution, copies on every call, three extra system calls per non-blocking call, no deadlines, and host socket bugs (`tests/lib/deviations.txt:43-50`). A library may not use `_prim`, so it can never get better than the Basis. |
| One Rune-only `lib/net` including the addresses | **Rejected** | Would make every future pure codec that names an address (DNS RRs, HTTP `Host` and `Forwarded`, X.509 `iPAddress`, BitTorrent compact peers) Rune-only for no reason. |
| **`lib/net/addr` (portable) + `lib/net` (Rune-only) + `lib/net/sim` (Rune-only) + `NetSys` (Basis extension)** | **Selected** | Pure values stay on six hosts; I/O gets the primitives it needs; simulation needs `lib/random` and stays out of the base. Nesting follows `lib/test/property/basis` inside `lib/test/property`. |

- **Names.** Every exported structure is either distinctively networking
  (`Tcp`, `Udp`, `UnixSocket`, `SockOpt`, `IpAddr`, `IpPrefix`, `IpTrie`,
  `IpSet`, `SockAddr`, `HostPort`, `MacAddr`, `SimNet`) or prefixed with `Net`
  (`NetConn`, `NetStream`, `NetLoop`, `NetDeadline`, `NetError`, `NetDriver`,
  `NetBuffer`, `NetResolver`, `NetInterface`, `NetCompat`). This follows
  `Json`/`JsonDoc` and `Zmtp`/`ZmtpWire`, and avoids clashes on generic names
  such as `Stream` and `Loop`.
- **Areas.** `README.md`s use `<!-- Area: Protocols -->` (the section of
  `docs/lib/README.md` that holds ZMTP and Jupyter); signatures use
  `Area: Networking`, as `lib/zmtp/zmtp_sig.sml:16` does.
- **`requires` is not transitive.** A client of `lib/net` names `net/addr` too
  (`libraries net/addr net end`).
- **Rune-only rule.** `lib/net` and `lib/net/sim` join the Rune-only list in
  AGENTS.md, as `lib/sqlite` would through `Shm`. `lib/net/addr` joins
  `tests/runner/libhosts.sml`. `lib/zmtp` and `lib/jupyter` stay on the Basis:
  they are Tier A, and moving them onto `lib/net` would make them Rune-only
  (`D16`).

### D2: `NetSys` -- thin, total, numeric, reentrant, allocation-free on the hot path

`NetSys` is to `lib/net` what `Shm` is to `lib/sqlite`
([sqlite.md](sqlite.md), Part A). It wraps every primitive `lib/net` needs,
since a library may not use `_prim` (`docs/building.md:924`). It follows these
rules:

1. **Handles are the existing socket numbers.** They are a descriptor on
   POSIX and a `SOCKET_BASE` table number on Windows, i.e. the same `int` the
   Basis `Socket` holds (`SOCK of int`). Interop is therefore free
   (`NetSys.fromSocket` / `toSocket`), and numeric handles follow `Pty` and
   `Shm` ("borrowed numeric handles").
2. **Results carry their error.** A call returns `r >= 0` (a count, a handle,
   a length) or `r < 0`, the negated portable error number: io_uring's CQE
   convention. There is no `sys_errno` round trip and no global state, which
   the concurrent runtime's many OS threads need. Windows' layer keeps its
   WSA-to-POSIX mapping (`sys_win.c:338-364`). `NetSys.again r` says "would
   block" (`EAGAIN`, `EWOULDBLOCK`, `EINPROGRESS`), and `NetSys.error r` turns
   a failure into an `OS.syserror`.
3. **One canonical address encoding at the boundary.** The system layer
   builds and parses the native `sockaddr`, so SML never sees `sin_len`,
   Windows layouts or the platform's byte order, and the format is the same
   on i386 and big-endian ppc64. All fields are big-endian:

   | Family | Bytes |
   |---|---|
   | none | `0` |
   | IPv4 | `4`, port (2), address (4): 7 bytes |
   | IPv6 | `6`, port (2), flow information (4), scope id (4), address (16): 27 bytes |
   | Unix path | `1`, length (2), path bytes, no NUL |
   | Unix abstract (Linux) | `2`, length (2), name bytes |

   `NetSys.maxAddr` is the largest. The static result buffers go: an address
   comes back into a caller-supplied `Word8Array`.
4. **Sockets are born non-blocking and close-on-exec.** On Linux this is
   `SOCK_NONBLOCK | SOCK_CLOEXEC` and `accept4`. Other POSIX systems use
   `fcntl` once, at creation. On Windows, `FIONBIO` is set on a socket that is
   already `WSA_FLAG_OVERLAPPED | WSA_FLAG_NO_HANDLE_INHERIT`, and accepted
   sockets are made non-inheritable and non-blocking. Nothing toggles modes
   per call. Every send passes `MSG_NOSIGNAL`, and `lib/net` never `write()`s
   to a socket.
5. **I/O goes in place.**
   - A receive writes into `(Word8Array.array, offset, length)`.
   - A send reads from a `Word8Vector` (a string) or a `Word8Array` at an
     offset and length.
   - Gather sends take a list of pieces with their offsets and lengths.

   None of these allocates, so passing a pointer into the heap is within *What
   C can hold*. **No primitive blocks while it holds a heap pointer.** The data
   calls are non-blocking and the waits (`net_wait`, the poller) hold no
   buffer, which a concurrent, moving collector will also need. The Basis gets
   a view of a `Word8Array` as the VM's `bytearray` the way it gets
   `Time.micros`: a member of `Word8Array` that the library sees, hidden from
   programs by a new seal file `seal_word8array.sml`.
6. **Options are named by Rune ids, not platform numbers.** `NetSys.Opt.noDelay`
   and the others are small integers that the layer translates per platform
   (level, name, value kind, such as BOOL versus int on Windows), answering
   `ENOPROTOOPT` where the platform has no such option. This removes the
   per-call `posix_const` string lookups and the silent "unknown name becomes
   0" of the Basis.
7. **Cold paths decode into records in SML; hot paths write into caller
   arrays.** Resolution, interface lists and name info come back as one
   encoded string that `NetSys` decodes into records. `accept`, `recvFrom`,
   `recvMsg` and the poller write into arrays the caller owns.
8. **Waits are interruptible.** `net_wait` and `net_poller_wait` return when
   Ctrl-C arrives and raise `SML90.Interrupt` through the VM, as
   `docs/runtime.md:857-862` promises for `OS.IO.poll`. They wait in chunks
   below the `int` millisecond limit, so a deadline weeks away works.

### D3: Direct style is the API; one seam decides how to wait

Every `lib/net` operation (`Tcp.connect`, `NetConn.read`, `Udp.recvFrom`,
`NetResolver.lookup`) **blocks the thread of control that calls it until it
completes, fails, or its deadline passes**. Today the thread of control is the
VM. On the concurrent runtime it is the fiber. That is the only difference, and
it lives in `NetDriver`:

```
NetConn.read (conn, slice)
  -> driver.recv (handle, slice, readDeadline conn)
       sync driver (today):     loop { r = NetSys.recv (nonblocking);
                                       if again r then NetSys.wait (h, readable, remaining) else return r }
       fiber driver (later):    submit IORING_OP_RECV / WSARecv with a linked timeout; park; return the result
       simulated driver (M8):   run the simulated world until the socket has bytes or the virtual deadline passes
```

This is Go's `internal/poll` loop (`fd_unix.go:165-171`), Loom's poller and
GHC's `threadWaitRead`: the three runtimes with green threads and
blocking-looking APIs converge on it, and `lib/net`'s clients need no change
when the runtime changes.

What a direct-style program cannot do today is wait on many connections at
once. That is `NetLoop`'s job (`D5`), until fibers arrive.

### D4: An operation-shaped seam and the buffer contract

The driver's vocabulary consists of *operations*, each the shape of an io_uring
SQE or an overlapped Winsock call: socket, bind, listen, accept, connect, recv,
send (gather), recvFrom, sendTo, recvMsg, sendMsg, recvBatch, sendBatch,
shutdown, close, sendFile, resolve, sleep. Each comes with a deadline, and the
`try*` forms (`D5`) never wait. **Readiness never appears in a public `lib/net`
operation.** "Wait until readable, then read" is how the sync driver implements
`recv` on epoll, and it is not something a client can depend on. The one
exception is `NetLoop.watch`, for foreign descriptors (stdin, a pipe), which
is documented as readiness.

The buffer contract (`R3`), which holds for every driver:

- **When an operation returns or raises, the system no longer holds its
  buffer.** A completion backend that times out an operation cancels it and
  waits for the cancellation's completion before it raises.
- **An operation that raises `TimedOut` transferred nothing.** If the
  cancellation lost the race and the operation completed, its result is
  returned instead. Partial writes are reported by count (`write`) or in the
  exception (`writeAll`: `transferred`).
- **Reads take a `Word8ArraySlice.slice`; writes take `Word8VectorSlice.slice`
  (and `Word8ArraySlice` for `writeArr`).** These are the Basis types programs
  already have. Today they cost no copy. A completion backend needs memory
  that does not move until the completion. That is what `vm_pin` gives: an
  array in the large-object space (8 KiB and up) is used in place; a smaller
  one is copied out, and back after a read. **`NetBuffer`'s pools hand out
  arrays at least `NetSys.stableBytes` long**, so a program that wants zero
  copies on every backend has them. The pools are also where io_uring
  registered buffers and provided-buffer rings attach later (`R6`).

### D5: `NetLoop` -- a completion-style event loop for concurrency today

```sml
val loop = NetLoop.create ()
fun serve conn =
  let val buf = Word8Array.array (16384, 0w0)
      fun again () =
        ignore (NetLoop.read (loop, conn, Word8ArraySlice.full buf, fn
            NetError.Done 0 => NetConn.close conn
          | NetError.Done n =>
              ignore (NetLoop.write (loop, conn,
                        [Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n)))],
                        fn NetError.Done () => again () | NetError.Failed _ => NetConn.close conn))
          | NetError.Failed _ => NetConn.close conn))
  in again () end
val l = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
val _ = NetLoop.acceptEach (loop, l, fn NetError.Done c => serve c | NetError.Failed _ => ())
val () = NetLoop.run loop
```

- **Completion-style, not readiness-style.** Callbacks receive results, as in
  libuv, because that shape works over epoll, `WSAPoll`, io_uring and IOCP
  alike. A readiness-shaped loop (mio's `readable()`) needs AFD emulation on
  Windows and becomes a second API once io_uring arrives.
- **Built on the driver.** A loop takes the driver that is current when it is
  created. It uses the driver's never-waiting `try*` operations, its persistent
  poller (`NetSys.Poller`: epoll, `poll(2)`, `WSAPoll`) and its clock, plus its
  own timer heap. The same `NetLoop` therefore runs on `SimNet` (`M8`), and on
  the concurrent runtime it runs on the fiber driver's poller. A native
  completion version is a later optimisation that `R2` keeps possible.
- **Each callback runs exactly once.** A cancelled operation's callback
  receives `Failed {kind = Cancelled, ...}`, as libuv's `UV_ECANCELED` does,
  so resource accounting is local.
- **Exceptions are not swallowed.** One raised by a callback propagates out of
  `NetLoop.run`; the loop stays consistent and `run` may be called again.
- **Single-threaded by contract.** A direct-style call made inside a callback
  blocks the loop, as a synchronous call in a libuv or Node callback does; with
  `NetLoop.create' {strict = true}` it raises instead (a debugging aid).
- **Interest changes only on transitions.** The loop registers a direction
  with the poller only while an operation in that direction is pending, so
  epoll sees `epoll_ctl` on transitions only. The backends are level-triggered,
  which keeps epoll, `poll(2)` and `WSAPoll` behaviourally identical. Every
  readiness event is a hint: the operation is retried until it would block.

### D6: Deadlines on a monotonic clock that the driver owns

- `NetDeadline.t` is an instant on the **driver's** clock, or `never`.
  `NetDeadline.after (Time.fromSeconds 5)`. The sync driver's clock is
  `Runtime.clock` (monotonic); `SimNet`'s is virtual. `Time.now` is never used
  for a deadline (zmtp's wall-clock deadlines are a known hazard).
- **Connections carry per-direction deadlines**, as in Go:
  `NetConn.setReadDeadline`, `setWriteDeadline`, `setDeadline`. Protocol code
  sets one deadline for a header and another for a body without threading
  timeouts through every call. Connect, accept and resolve take a deadline in
  their primed forms (`connect'`, `accept'`, `lookup`).
- A deadline in the past makes the next operation in that direction raise
  `TimedOut` at once. On the concurrent runtime, setting one wakes an
  operation that is pending (`R4`), as in Go.

### D7: Errors -- one exception, a datatype of kinds, outcomes for callbacks

```sml
datatype kind = Refused | Reset | Aborted | TimedOut | HostUnreachable | NetworkUnreachable
              | NetworkDown | AddressInUse | AddressNotAvailable | NotConnected | Closed
              | Cancelled | MessageTooLong | PermissionDenied | TooManyOpen | NoBufferSpace
              | Unsupported | NameNotFound | NameTemporary | NameFailure | UnexpectedEnd
              | LimitExceeded | Other of OS.syserror option
type error = {kind : kind, operation : string, address : SockAddr.t option, transferred : int}
exception Error of error
datatype 'a outcome = Done of 'a | Failed of error
```

- **Errors are classified by name, not by number.** The system error is
  classified by `OS.errorName` (portable: Windows already maps WSA errors to
  POSIX ones). Name-resolution errors come from the resolver's own codes
  (`EAI_NONAME`, `EAI_AGAIN`, ...). `Other` keeps the `OS.syserror`.
- **Network failures do not raise `OS.SysErr`.** Programs match on `kind`
  (retry `Refused` on the next address, treat `Reset` as an ended peer).
  `SML90.Interrupt` (Ctrl-C) passes through unchanged.
- **`Closed` is this program's own close**, guarded in SML (`D15`), never a
  reused descriptor. `UnexpectedEnd` (`readExactly` met the end of the
  stream) and `LimitExceeded` (a bounded reader's cap) are `lib/net`'s own.

### D8: Addresses are values (`lib/net/addr`)

- **`IpAddr.t`** is an abstract `eqtype` over four `Word32` words or one,
  with the version kept. `::ffff:1.2.3.4` and `1.2.3.4` are different
  addresses; `IpAddr.unmap` relates them.
- **Strict text by default.**
  - `fromString` accepts IPv4 dotted decimal with no leading zeros, following
    RFC 6943 §3.1.1 and avoiding the CVE-2021-29921 class of bug.
  - It accepts IPv6 in every form of RFC 4291 §2.2, including an embedded
    IPv4 address.
  - It does not accept zones: those belong to `SockAddr` and `HostPort`
    (RFC 4007 §11).
  - `toString` writes RFC 5952 (lower case, the longest run of zeros
    compressed, the first on a tie, never a single group; IPv4-mapped written
    dotted).
  - `fromStringLegacy` reads the `inet_aton` forms (`a`, `a.b`, `a.b.c`,
    octal, hexadecimal) that `NetHostDB.fromString` and the WHATWG URL host
    parser accept, for the future `lib/http`.
- **Classification follows the IANA IPv4 and IPv6 Special-Purpose Address
  Registries** (RFC 6890 and its updates), transcribed with the registry's
  date. It covers loopback, private-use (RFC 1918), unique-local
  (`fc00::/7`), link-local, shared (`100.64.0.0/10`), documentation
  (`192.0.2.0/24` ..., `2001:db8::/32`, `3fff::/20`), benchmarking, multicast
  with its scope, and globally reachable. This is the SSRF and DNS-rebinding
  primitive the HTTP client needs, and the peer filter BitTorrent needs.
- **Prefixes and tables.**
  - `IpPrefix`: CIDR text, containment, overlap, splitting, the range to
    prefixes of RFC 4632, and aggregation.
  - `IpTrie`: a persistent path-compressed trie with longest-prefix match,
    for routing tables, GeoIP or ASN tables and blocklists.
  - `IpSet`: union, intersection and difference.
- **Socket and authority addresses.** `SockAddr.t` is `Ip of
  {addr, port, flow, scope} | Unix of string | UnixAbstract of string`.
  `HostPort` parses `host`, `host:port`, `v4:port` and `[v6]:port`, and keeps
  a zone name as text. `SockAddr.fromStringWith` takes a function from zone
  name to index, which `NetInterface.index` supplies in `lib/net`.
- **Reverse names and MAC addresses.** `IpAddr.toReverseName` gives the
  `in-addr.arpa` / `ip6.arpa` name (RFC 1035 §3.5, RFC 3596) for future PTR
  lookups. `MacAddr` covers EUI-48 text for `NetInterface`.

### D9: Name resolution -- the system now, pluggable values for `lib/dns`

- **`NetResolver.resolver` is a value** (a record of functions), so
  `lib/dns` can later supply a pure-SML stub resolver that honours deadlines
  and runs on `NetLoop` or fibers, as Go's pure resolver sits beside the cgo
  one. `NetResolver.system` is `getaddrinfo` (`GetAddrInfoW` on Windows). It
  uses `AI_ADDRCONFIG`, keeps the system's RFC 6724 order and decodes into
  `IpAddr.t`s.
- **The system resolver blocks the program and ignores the deadline today.**
  `getaddrinfo` has no timeout and cannot be interrupted. This is documented;
  on the concurrent runtime it is offloaded to a blocking pool (`R7`), as
  libuv's thread pool, Go's cgo path and tokio's `spawn_blocking` do, and on
  Windows 8+ `GetAddrInfoExW` is asynchronous.
- **Rules applied before any resolver is asked:**
  - an IP literal resolves to itself;
  - `localhost` and names under `.localhost` resolve to loopback and are never
    sent to a resolver (RFC 6761 §6.3);
  - names are ASCII: `Idna.toAscii` is the caller's step (`lib/net` does not
    require `lib/idna`).
- **Happy Eyeballs v2 (RFC 8305) in `Tcp.connectHost`.**
  - Addresses are interleaved by family, starting with the first the resolver
    gave.
  - A new attempt starts every *connection attempt delay*: 250 ms by default,
    clamped to the RFC's 100 ms to 2 s.
  - The first attempt to connect wins and the others are closed.
  - The whole call stays under one deadline.
  - It is implemented on the driver's non-blocking connect and its poller (the
    `try*` vocabulary), so it needs no fibers today and is tested
    deterministically under `SimNet` (`M8`) and against real loss under netem
    (`E6`).
  - The *resolution delay* applies only to resolvers that answer A and AAAA
    separately (the future `lib/dns`); `getaddrinfo` answers both at once.

### D10: Readiness in the runtime -- epoll, `poll(2)`, `WSAPoll`; no kqueue

- **Linux: epoll, level-triggered, with explicit modification.** The loop
  changes interest only on transitions (`D5`).
- **Other POSIX systems: `poll(2)` over a set kept in the layer**, with no
  per-call `fstat`/`isatty` (unlike `OS.IO.poll`).
- **Windows: `WSAPoll`** over the registered sockets. Non-socket descriptors
  are re-scanned as `sys_poll` already does (every 10 ms). `WSAPoll` missed
  failed connects before Windows 10 version 2004 (the bug that kept curl and
  libuv off it): the driver reads `SO_ERROR` when a connect's deadline
  passes, and `E4` checks the Windows 11 host.
- **The portable backend can be forced** (`NetSys.Poller.create 1`), so
  `make check` exercises both the epoll and the `poll(2)` paths on Linux.
- **kqueue is not written.** No BSD or macOS target is built or tested by the
  project (`.github/workflows`; `docs/building.md`), and code without a test is
  not shipped. `poll(2)` makes `lib/net` work there; kqueue is a small follow-up
  if a target appears.
- **Pollers do not survive fork.** A POSIX `fork` child that touches its
  parent's epoll set corrupts both, so a poller records the pid that made it
  and raises `Closed` elsewhere. The Windows fork emulation does not hand
  pollers over. An image has no sockets (`docs/runtime.md:1235-1237`), and its
  handles raise `Closed` after a restore.

### D11: Byte streams as values; bounded readers; `BinIO` and `TextIO`

- **`NetStream.stream` is a value** with `read`, gather `write`,
  `shutdownWrite`, `close` and deadlines, built by `NetStream.make` from
  functions. `NetConn.toStream` gives one for TCP and Unix connections. A
  future `lib/tls` turns a stream into a stream, so HTTP is written once over
  either. Logging, byte counting, `limit` (a body of known length) and test
  doubles (`NetStream.scripted`) are streams too. This follows Go's
  `io.Reader` / `net.Conn`; a functor-level abstraction would force the
  TCP-or-TLS choice at compile time, when it is made from a URL at run time.
- **`NetStream.Reader` is bounded.** `line`, `until`, `exactly` and `peek`
  each take a maximum and raise `LimitExceeded` past it. Slowloris-style and
  memory attacks need both bounds and deadlines; jsonrpc's `Framing.bounded`
  is the precedent. `NetStream.Writer` buffers and flushes.
- **`NetStream.toBinIO` / `toTextIO`** make `BinIO` and `TextIO` streams from
  `BinPrimIO.RD` / `WR` and their text twins, so `TextIO.inputLine` reads a
  socket. A deadline that fires inside them arrives as `IO.Io {cause =
  NetError.Error _, ...}`.
- **Bytes are `Word8Vector` and slices throughout.** A protocol library that
  prefers `string` converts at no cost (`Byte.bytesToString` is the identity
  in Rune).

### D12: Guidance for the protocol roadmaps -- sans-I/O cores and deterministic simulation

This is recorded here so that `lib/http`, `lib/dns`, `lib/tls` and
`lib/bittorrent` inherit it:

1. **The protocol is a pure state machine** that takes bytes and events and
   gives bytes and events, as `ZmtpWire.feed` and `Framing.feed` already do.
   Codecs depend only on `net/addr` and stay Tier A where their own needs
   allow.
2. **Drivers are thin.**
   - A direct-style driver over `NetStream` / `Udp` gives simple clients
     (`Http.get url`) today. It becomes concurrent, unchanged, when fibers
     arrive.
   - A `NetLoop` driver gives servers and many-peer clients (a BitTorrent
     swarm, a DNS server) today, and keeps working afterwards.
3. **Tests run the real protocol code over `SimNet`** with chosen latency,
   loss, reordering and partitions, reproducibly from a seed. FoundationDB's
   and `lib/sqlite`'s `SimVfs` lesson, applied to networks.

### D13: The retrofit contract and run-time driver selection

The rules `lib/net` keeps from `M3` on, so that the concurrent runtime's
asynchronous I/O is a new driver and nothing else:

| Rule | Statement | How it is held |
|---|---|---|
| **R1** One seam | Only the driver files (`lib/net/driver_sync.sml`, later `driver_fiber.sml`) name `NetSys`'s data-path calls; `NetConn`, `Tcp`, `Udp`, `UnixSocket`, `NetStream`, `NetLoop` go through `NetDriver.t` | A lint in `tests/lib/net` (like `make test-register-jit`'s "no `x64_` name" check) |
| **R2** Operation-shaped | The driver's vocabulary is operations (`D4`); readiness is a backend's business; `try*` operations exist for `NetLoop` and Happy Eyeballs | Signature review; the conformance suite |
| **R3** Buffer contract | When an operation returns or raises, the system no longer holds its buffer; a timed-out operation transferred nothing; a completion that races cancellation wins | The conformance suite's cancellation scenarios; `E3`/`E4` against io_uring and IOCP |
| **R4** Per-direction state | A connection keeps its read state and its write state apart; one reader and one writer may run at once (full duplex); `close` is the only operation across directions, and wakes pending operations with `Closed`; a deadline set in the past wakes an operation in its direction | Data layout of `NetConn`; conformance scenarios that are trivially true today and run for real on the fiber driver |
| **R5** Reentrant C | No static result buffer and no global `errno` on any `NetSys` path (`D2`) | ASan build; code review of `sys_*` |
| **R6** Handles born ready | POSIX non-blocking and close-on-exec; Windows overlapped, non-inheritable and in the socket table; buffers from `NetBuffer` long-lived and returned explicitly, so they can be registered with io_uring (`IORING_REGISTER_BUFFERS`, provided-buffer rings) | `M1`, `M9` |
| **R7** Blocking marked | Operations that cannot be asynchronous everywhere (`getaddrinfo` on POSIX, `getifaddrs`, `sendfile` where it would block on disk) are marked in `NetDriver.t` as blocking, for the fiber driver to offload | The record's documentation; the conformance suite |
| **R8** Driver-owned time | Every deadline and timer reads the driver's clock, never `Time.now` | Grep lint beside `R1` |
| **R9** Readiness stays | The epoll / `poll(2)` / `WSAPoll` driver remains supported after io_uring and IOCP arrive: containers and distributions disable io_uring (`kernel.io_uring_disabled`, Docker's seccomp profile), libuv keeps sockets on epoll, and `runevm` on older systems stays non-concurrent | The concurrent-runtime requirements section (`M10`) |

**Driver selection happens at run time, not through a virtual library.**
`NetDriver.current ()` gives the driver for new sockets, loops and lookups:
`NetDriver.sync` today. `NetDriver.using (d, f)` binds another for the dynamic
extent of `f` (tests, `SimNet`). An object keeps the driver that made it, so a
simulated connection is never handed to `NetSys`.

When the concurrent runtime lands, the default becomes the fiber driver
*where the runtime reports that it is running one*. The same bytecode therefore
runs on the concurrent VM and on the current one, which the concurrent-runtime
brief requires both of. `using` becomes fiber-local there.

A virtual library (`docs/build.md`, *Virtual libraries*) was rejected for this
seam: it makes every program name an implementation, with
`Dynamic.Mismatch` at run time when one forgets, and its calls go through
`RuneDynamic.take`. It remains available for a site that wants to swap a whole
driver at build time.

### D14: Platforms and defaults

| Topic | Decision |
|---|---|
| Targets | **Linux** (x86-64, aarch64, i386, ppc64 big-endian under qemu) and **Windows 10/11** (Winsock 2) are tested; other POSIX systems get the `poll(2)` paths; `sys_none` answers `ENOSYS`, which `lib/net` raises as `Unsupported` |
| Dual stack | `Tcp.listen (SockAddr.ip (IpAddr.anyV6, p))` sets `IPV6_V6ONLY` to **false explicitly** on every system (Linux defaults to false through `net.ipv6.bindv6only`, Windows to true). `Tcp.listenAny p` is one dual-stack socket, or one per family where the system refuses dual stack, or IPv4 alone where there is no IPv6; a listener may hold several handles, which `accept` waits on together |
| Address reuse | `SockOpt.reuseAddress` means the POSIX meaning (rebind a port in `TIME_WAIT`) everywhere. POSIX listeners set `SO_REUSEADDR` by default; Windows never sets its `SO_REUSEADDR` (which allows a port to be stolen) and sets `SO_EXCLUSIVEADDRUSE` on listeners |
| `SO_REUSEPORT` | Linux's load-balancing form (`SockOpt.reusePort`) -- the way the concurrent runtime gets one listener per core; `Unsupported` on Windows |
| Backlog | `SOMAXCONN` |
| Ports | Tests bind port 0 and read the port back; no test uses a fixed port |
| Unix sockets | Streams on Linux and on Windows 10 1803+; datagrams and abstract names on Linux (`Unsupported` on Windows, as `rune:windows` lines of `deviations.txt` already say of Unix datagrams); peer credentials (`SO_PEERCRED`) on Linux |
| Signals | `MSG_NOSIGNAL` on every send; no `write()` on sockets |
| Children | Close-on-exec everywhere (fixes `F3` for `lib/net` sockets) |

### D15: Safety

- **Descriptor reuse.** A closed descriptor's number is reused by the system
  for the next socket or file. A stale handle that still read would read
  another connection. A `NetConn` keeps its handle in a cell that `close`
  empties, and every operation reads the cell, so a stale one raises `Closed`.
  `close` is idempotent.
- **Bounded buffering everywhere.** Readers have caps (`D11`), loops queue
  nothing unboundedly, and `readVec n` checks `n` against `Word8Vector.maxLen`
  before it allocates.
- **`EMFILE` / `ENFILE`.** Running out of descriptors on `accept` raises
  `TooManyOpen`; `NetLoop.acceptEach` backs off (exponentially from 1 ms to
  1 s) rather than spinning on a backlog it cannot drain.
- **SSRF, DNS rebinding and Slowloris helpers.** These are `IpAddr`'s
  registry classification, `NetResolver`'s literal and `localhost` rules, and
  deadlines plus bounded readers (`docs/plans/repl.md` already cites
  CVE-2018-7160).
- **No secrets.** Nothing in `lib/net` is cryptographic; `SimNet`'s
  randomness is `lib/random` (SplitMix64) and is for simulation only.

### D16: Non-goals (and their handoffs)

- **TLS** goes to a future `lib/tls`. `NetStream` is its interface; X.509 can
  build on `lib/asn1`.
- **HTTP, DNS, BitTorrent, WebSocket and QUIC** go to their own roadmaps.
  This roadmap gives them `D12`, `IpAddr` / `IpTrie`, `recvMsg` with
  `PKTINFO` (a DNS server answers from the address it was asked on), ECN, DF
  and GSO/GRO (QUIC), and `SimNet`. SHA-1 for BitTorrent and WebSocket goes to
  `lib/digest`.
- **Asynchronous file I/O, threads, fibers and atomics** belong to the
  concurrent-runtime roadmap. `M10` hands it `lib/net`'s requirements.
- **Not built:**
  - kqueue, macOS and BSD (`D10`);
  - SCTP, raw IP and packet sockets (`AF_PACKET`, BPF, pcap);
  - Bluetooth;
  - SOCKS and HTTP proxies (for the HTTP roadmap);
  - descriptor passing (`SCM_RIGHTS`), which is a small follow-up on
    `recvMsg`'s control records.
- **Unchanged libraries and programs:**
  - **`lib/zmtp`, `lib/jupyter` and the compiler's front ends** (`src/repl`,
    `src/front/engine.sml`, `src/lsp`, `src/dap`, `src/kernel`) stay on the
    Basis. They are Tier A or part of host builds, and `lib/net` is Rune-only.
  - **The Basis `Socket`, `INetSock`, `INet6Sock` and `NetHostDB`** keep their
    specified behaviour. Only the implementation rebase of `M9`
    touches them.

---

## Part A: The `NetSys` Basis extension (`M1`, `M4`, `M6`, `M7`, `M9`)

### A.1 System layer (`runtime/sys/sys.h`)

New calls, every one answered by `sys_posix.c`, `sys_win.c` and `sys_none.c`
(`ENOSYS`), as AGENTS.md requires of a primitive that needs the system:

```c
/* Networking for NetSys (docs/plans/lib/net.md). A call returns r >= 0, or
   -e where e is the portable error number (the layer's errno, WSA errors
   mapped as sys_errno maps them); no call touches sys_errno or a static
   buffer. An address is the layer's canonical encoding (D2): family byte,
   then big-endian fields; `addr`/`cap` are a caller's buffer. */
int     sys_net_socket(int domain, int kind, int protocol);          /* non-blocking, close-on-exec */
int     sys_net_socketpair(int domain, int kind, int out[2]);
int     sys_net_bind(int h, const char *addr, int n);
int     sys_net_listen(int h, int backlog);
int     sys_net_connect(int h, const char *addr, int n);             /* -EINPROGRESS: in progress */
int     sys_net_connect_result(int h);                                /* SO_ERROR as 0 or -e */
int     sys_net_accept(int h, char *addr, int cap);                   /* accept4 / accept + FIONBIO */
int64_t sys_net_recv(int h, char *buf, int64_t n, int flags);
int64_t sys_net_send(int h, const char *buf, int64_t n, int flags);   /* | MSG_NOSIGNAL */
int64_t sys_net_sendv(int h, const char *const *bufs, const int64_t *lens, int count, int flags);
int64_t sys_net_recvfrom(int h, char *buf, int64_t n, int flags, char *addr, int cap);
int64_t sys_net_sendto(int h, const char *buf, int64_t n, int flags, const char *addr, int an);
int64_t sys_net_recvmsg(int h, char *buf, int64_t n, int flags, char *meta, int cap);   /* M7 */
int64_t sys_net_sendmsg(int h, const char *const *bufs, const int64_t *lens, int count,
                        int flags, const char *meta, int mn);                           /* M7 */
int     sys_net_recvmmsg(...); int sys_net_sendmmsg(...);                               /* M7, looped where absent */
int     sys_net_shutdown(int h, int how);
int     sys_net_close(int h);                                         /* never retried on EINTR */
int     sys_net_local(int h, char *addr, int cap);
int     sys_net_peer(int h, char *addr, int cap);
int64_t sys_net_getopt(int h, int opt);                               /* Rune option ids (D2) */
int     sys_net_setopt(int h, int opt, int64_t value);
int     sys_net_setopt_bytes(int h, int opt, const char *v, int n);   /* memberships */
int     sys_net_getopt_bytes(int h, int opt, char *out, int cap);     /* TCP_INFO subset */
int     sys_net_wait(int h, int events, int64_t microseconds, volatile int *interrupt);
int     sys_net_poller_new(int portable);
int     sys_net_poller_ctl(int p, int h, int events, int token);
int     sys_net_poller_wait(int p, char *out, int cap, int64_t microseconds, volatile int *interrupt);
int     sys_net_poller_close(int p);
char   *sys_net_resolve(const char *host, const char *service, int family, int kind, int flags); /* M4, malloc'd */
char   *sys_net_nameinfo(const char *addr, int n, int flags);                                /* M4 */
char   *sys_net_interfaces(void);                                                            /* M4 */
int     sys_net_if_index(const char *name);
char   *sys_net_if_name(int index);
int64_t sys_net_sendfile(int h, int fd, int64_t offset, int64_t n);                          /* M9 */
```

The cold calls return heap-free `malloc`ed encodings, freed by the primitive
after it copies them into the VM. Nothing static is involved (`R5`).

| Area | `sys_posix.c` | `sys_win.c` |
|---|---|---|
| creation | `socket(..., SOCK_NONBLOCK\|SOCK_CLOEXEC)` where defined, else `fcntl` once | `WSASocketW(..., WSA_FLAG_OVERLAPPED\|WSA_FLAG_NO_HANDLE_INHERIT)` (existing table) + `FIONBIO` |
| accept | `accept4(..., SOCK_NONBLOCK\|SOCK_CLOEXEC)` (Linux), else `accept` + `fcntl` | `accept`, then `FIONBIO`, `SetHandleInformation(..., HANDLE_FLAG_INHERIT, 0)`, table entry |
| gather | `sendmsg` with an `iovec` array (≤ `IOV_MAX`) | `WSASend` with `WSABUF`s |
| messages | `recvmsg` / `sendmsg`, `cmsghdr` ⇄ TLV records | `WSARecvMsg` (through `SIO_GET_EXTENSION_FUNCTION_POINTER`) / `WSASendMsg`, `WSACMSGHDR` ⇄ TLV |
| batches | `recvmmsg` / `sendmmsg` (Linux), else a loop | a loop |
| wait | `poll` on one descriptor, in chunks; ends on `EINTR` when the interrupt flag is set | `WSAPoll` on one socket; the existing watcher's event for the interrupt |
| poller | `epoll` (Linux), else a `poll(2)` set kept in the layer; mode 1 forces `poll(2)` | `WSAPoll` over the set; non-sockets re-scanned |
| names | `getaddrinfo` / `getnameinfo`, `getifaddrs`, `if_nametoindex` / `if_indextoname` | `GetAddrInfoW` / `GetNameInfoW` (WTF-8 ⇄ UTF-16), `GetAdaptersAddresses`, `if_nametoindex` (`iphlpapi`, a new link library for `make windows`) |
| sendfile | `sendfile` (Linux), else `-ENOSYS` (the SML loop takes over) | `TransmitFile` (`mswsock`) |

### A.2 Primitives (`src/isa/prims.sml`, a new group "Networking (lib/basis/netsys.sml; runtime/sys)")

All have `effects = anything`. `make isa` regenerates `runtime/prims.def` and
the fingerprint; the `.rbc` layout is unchanged, so `rbcVersion` stays. Each is
described in `docs/bytecode.md` and stubbed with `ENOSYS` in
`tests/basis/host/rune-prim.sml`.

| Primitive | Type | Semantics |
|---|---|---|
| `net_socket` | `int * int * int -> int` | domain (0 inet, 1 inet6, 2 unix), kind (0 stream, 1 dgram, 2 raw, 3 seqpacket), protocol; the handle or `~e` |
| `net_socketpair` | `int * int -> int list` | `[a, b]`, or `[~e]` |
| `net_bind` / `net_connect` | `int * string -> int` | canonical address; `connect` may give `~EINPROGRESS` |
| `net_connect_result` | `int -> int` | the outcome of a connect in progress |
| `net_listen` | `int * int -> int` | |
| `net_accept` | `int * bytearray -> int` | the new handle; the peer's address written at offset 0 |
| `net_recv` | `int * bytearray * int * int * int -> int` | handle, array, offset, length, flags: the count (0 at the end) or `~e`, **in place** |
| `net_send` | `int * string * int * int * int -> int` | from a vector at offset and length, `MSG_NOSIGNAL` |
| `net_send_bytes` | `int * bytearray * int * int * int -> int` | from an array likewise |
| `net_sendv` | `int * string list * int list * int -> int` | pieces and their (offset, length) pairs, flattened |
| `net_recvfrom` | `int * bytearray * int * int * int * bytearray -> int` | with the source address into the last array |
| `net_sendto` | `int * string * int * int * int * string -> int` | to a canonical address |
| `net_recvmsg` | `int * bytearray * int * int * int * bytearray -> int` | data in place; meta = length (2), source address, TLV control records (`M7`) |
| `net_sendmsg` | `int * string list * int list * int * string -> int` | gather + meta = destination address, TLV records (`M7`) |
| `net_recvmmsg` / `net_sendmmsg` | batch forms over one array and flattened (offset, length) lists (`M7`) | the number of datagrams |
| `net_shutdown` | `int * int -> int` | 0 read, 1 write, 2 both |
| `net_close` | `int -> int` | |
| `net_local` / `net_peer` | `int * bytearray -> int` | the address's length |
| `net_getopt` / `net_setopt` | `int * int -> int` / `int * int * int -> int` | Rune option ids |
| `net_getopt_bytes` / `net_setopt_bytes` | `int * int * bytearray -> int` / `int * int * string -> int` | `TCP_INFO`; memberships |
| `net_wait` | `int * int * int -> int` | handle, events (1 read, 2 write), microseconds (−1: none): the events seen, 0 at the limit, `~e`; an interrupt raises |
| `net_poller_new` | `int -> int` | 0 the system's best, 1 portable |
| `net_poller_ctl` | `int * int * int * int -> int` | poller, handle, events (0 removes), token |
| `net_poller_wait` | `int * bytearray * int -> int` | records of 8 bytes (token, events; big-endian) up to the array's size; the count; an interrupt raises |
| `net_poller_close` | `int -> int` | |
| `net_resolve` | `string * string * int * int * int -> string` | host, service, family hint, kind hint, flags (`PASSIVE`, `NUMERICHOST`, `NUMERICSERV`, `ADDRCONFIG`, `CANONNAME`): a status and records (`M4`) |
| `net_nameinfo` | `string * int -> string` | status, host, service (`M4`) |
| `net_interfaces` | `unit -> string` | name, index, flags, MTU, hardware address, addresses with prefix lengths (`M4`) |
| `net_if_index` / `net_if_name` | `string -> int` / `int -> string` | (`M4`) |
| `net_sendfile` | `int * int * Position.int * int -> int` | socket, descriptor, offset, length (`M9`) |
| `net_stable_bytes` | `unit -> int` | the least byte-array length the collector never moves (8192 today) |

Event bits: 1 readable, 2 writable, 4 priority, 8 hang-up, 16 error. Unlike
the existing `sys_poll`, `POLLERR` and `POLLNVAL` are reported.

### A.3 Rune option ids

| Id (`NetSys.Opt.`) | Value | Linux | Windows | `SockOpt` key |
|---|---|---|---|---|
| `reuseAddr` | bool | `SO_REUSEADDR` | `SO_EXCLUSIVEADDRUSE` (inverted meaning, `D14`) | `reuseAddress` |
| `reusePort` | bool | `SO_REUSEPORT` | `ENOPROTOOPT` | `reusePort` |
| `keepAlive`, `keepIdle`, `keepInterval`, `keepCount` | bool / seconds / count | `SO_KEEPALIVE`, `TCP_KEEPIDLE`, `TCP_KEEPINTVL`, `TCP_KEEPCNT` | `SO_KEEPALIVE`, `TCP_KEEPALIVE`, `TCP_KEEPINTVL`, `TCP_KEEPCNT` (1709+), else `SIO_KEEPALIVE_VALS` | `keepAlive`, ... |
| `sndBuf`, `rcvBuf`, `broadcast`, `linger`, `error`, `type` | ints | `SOL_SOCKET` | `SOL_SOCKET` | `sendBuffer`, ..., `pendingError` |
| `bindDevice` | bytes | `SO_BINDTODEVICE` | `ENOPROTOOPT` | `bindDevice` |
| `noDelay`, `userTimeout`, `notSentLowat`, `cork`, `fastOpen`, `fastOpenConnect` | ints | `TCP_*` | `TCP_NODELAY`, `TCP_MAXRT`, -, -, `TCP_FASTOPEN`, - | `noDelay`, ... |
| `v6Only` | bool | `IPV6_V6ONLY` | `IPV6_V6ONLY` | `v6Only` |
| `ttl`, `tclass` | int, by family | `IP_TTL`/`IPV6_UNICAST_HOPS`, `IP_TOS`/`IPV6_TCLASS` | same | `ttl`, `trafficClass` |
| `dontFrag`, `mtu` | bool / int | `IP_MTU_DISCOVER`=`PROBE`/`DO`, `IPV6_DONTFRAG`, `IP_MTU` | `IP_DONTFRAGMENT`, `IPV6_DONTFRAG`, `IP_MTU` | `dontFragment`, `pathMtu` |
| `mcastTtl`, `mcastLoop`, `mcastIf` | ints | `IP_MULTICAST_*` / `IPV6_MULTICAST_*` | same | `multicast*` |
| `join`, `leave`, `joinSource`, `leaveSource` | bytes | `IP_ADD_MEMBERSHIP`/`IPV6_JOIN_GROUP`, `IP_ADD_SOURCE_MEMBERSHIP`, `MCAST_JOIN_SOURCE_GROUP` | same (`IPV6_ADD_MEMBERSHIP`) | `Udp.join` / `leave` |
| `recvPktInfo`, `recvTclass`, `recvHopLimit` | bool | `IP_PKTINFO`/`IPV6_RECVPKTINFO`, `IP_RECVTOS`/`IPV6_RECVTCLASS`, `IP_RECVTTL`/`IPV6_RECVHOPLIMIT` | `IP_PKTINFO`/`IPV6_PKTINFO`, `IP_RECVTOS`/`IPV6_RECVTCLASS`, `IP_RECVTTL`/`IPV6_HOPLIMIT` (each confirmed against the Windows SDK in `M7`; `ENOPROTOOPT` where absent) | `receive*` |
| `udpSegment`, `udpGro` | int / bool | `UDP_SEGMENT`, `UDP_GRO` | `UDP_SEND_MSG_SIZE`, `UDP_RECV_MAX_COALESCED_SIZE` (where present) | `udpSegment`, `udpGro` |
| `tcpInfo` | bytes | `TCP_INFO` (rtt, rttvar, cwnd, retransmits, ...) | `SIO_TCP_INFO` | `Tcp.info` |

### A.4 The Basis signature (`lib/basis/netsys_sig.sml`, draft)

Added to `annotate "demand" "host=no"` (`netsys_sig.sml`, `netsys.sml`) and
`annotate "seal" "host=no"` (`seal_netsys.sml`: `structure NetSys :> NET_SYS =
NetSys`) in [library.build](../../../lib/basis/library.build), beside `Shm`.
`docs/language.md` gains the row `basis.netsys`. Tests are
`tests/lang/basis.netsys_{tcp,udp,unix,addresses,options,wait,poller,resolve,interfaces}.sml`
and `tests/basis/netsys{,_sig}.sml`.

```sml
(* The system's networking calls as Rune's runtime makes them, for the
   networking library (lib/net): sockets created non-blocking and
   close-on-exec, data moved in place, addresses in one encoding whatever the
   system, options by Rune's names, and waits that the user's interrupt ends.

   A call that can fail returns an `int`: what it gives when that is not
   negative, and the negated number of an error when it is. Nothing is kept
   between calls, so nothing a call says is lost to the next.

   An address is a string of the layer's encoding: a family byte (0 none,
   4 IPv4, 6 IPv6, 1 a Unix path, 2 a Linux abstract name) followed by its
   fields, big-endian -- the port, then for IPv6 the flow and the scope, then
   the address; or the length and bytes of the path.

   Area: The operating system

   Status: extension

   Deviation: `NET_SYS/not-in-the-specification`. The specification's
   `Socket` does not move bytes in place, resolve IPv6 names, wait on many
   sockets at once or set more than a few options; this structure is Rune's
   own and does not port.

   See also: `SOCKET`, `INET6_SOCK`, `OS_IO`, `SHM`, `PTY` *)
signature NET_SYS =
sig
  (* ---- Results *)

  (* `again r` is whether a call would have had to wait: `EAGAIN`,
     `EWOULDBLOCK`, or a connect in progress.

     Example: `again 0 = false` *)
  val again : int -> bool

  (* `error r` is why the call that returned `r` failed.

     Raises: `Domain` when `r` is not negative. *)
  val error : int -> OS.syserror

  (* `check r` is `r` when it is not negative.

     Raises: `OS.SysErr` with `error r` otherwise. *)
  val check : int -> int

  (* ---- Families, kinds and protocols, as the calls number them *)
  val inet : int
  val inet6 : int
  val unix : int
  val stream : int
  val dgram : int
  val raw : int
  val seqpacket : int

  (* The most bytes an address of the layer's encoding takes. *)
  val maxAddr : int

  (* ---- Sockets *)

  (* `socket (domain, kind, protocol)` is a new socket, non-blocking and
     closed on exec, or a failure. *)
  val socket : int * int * int -> int

  (* `socketPair (domain, kind)` is two connected sockets.

     Raises: `OS.SysErr` when the system makes none. *)
  val socketPair : int * int -> int * int

  (* `bind (h, addr)` gives the socket `h` the address `addr`. *)
  val bind : int * string -> int

  (* `listen (h, backlog)` lets `h` keep `backlog` connections waiting. *)
  val listen : int * int -> int

  (* `connect (h, addr)` begins a connection; `again` of the result while it
     is in progress, which `connectResult` ends. *)
  val connect : int * string -> int

  (* `connectResult h` is 0 when the connection begun on `h` was made, or
     its failure. *)
  val connectResult : int -> int

  (* `accept (h, peer)` is a connection waiting on `h`, non-blocking and
     closed on exec, with the peer's address written at the start of `peer`. *)
  val accept : int * Word8Array.array -> int

  (* `recv (h, slice, flags)` reads into `slice` in place: the bytes read,
     0 at the end of the stream. *)
  val recv : int * Word8ArraySlice.slice * int -> int

  (* `send (h, slice, flags)` writes the bytes of `slice`: how many went. *)
  val send : int * Word8VectorSlice.slice * int -> int

  (* `sendArr (h, slice, flags)` is `send` from an array. *)
  val sendArr : int * Word8ArraySlice.slice * int -> int

  (* `sendv (h, slices, flags)` writes the slices in order as one call. *)
  val sendv : int * Word8VectorSlice.slice list * int -> int

  (* `recvFrom (h, slice, flags, from)` reads one datagram into `slice`
     and its source address into `from`. *)
  val recvFrom : int * Word8ArraySlice.slice * int * Word8Array.array -> int

  (* `sendTo (h, slice, flags, addr)` sends one datagram to `addr`. *)
  val sendTo : int * Word8VectorSlice.slice * int * string -> int

  (* `recvMsg (h, slice, flags, meta)` is `recvFrom` that also writes the
     records of control data the socket was asked for into `meta`. *)
  val recvMsg : int * Word8ArraySlice.slice * int * Word8Array.array -> int

  (* `sendMsg (h, slices, flags, meta)` sends the slices as one datagram
     with the destination and control records of `meta`. *)
  val sendMsg : int * Word8VectorSlice.slice list * int * string -> int

  (* `shutdown (h, how)` stops reading (0), writing (1) or both (2). *)
  val shutdown : int * int -> int

  (* `close h` closes the socket `h`. *)
  val close : int -> int

  (* `local (h, out)` writes the address of `h` into `out`: its length. *)
  val local : int * Word8Array.array -> int

  (* `peer (h, out)` writes the address of the other end. *)
  val peer : int * Word8Array.array -> int

  (* `sendFile (h, fd, offset, n)` sends up to `n` bytes of the file `fd`
     from `offset`: how many went; `ENOSYS` where the system cannot. *)
  val sendFile : int * int * Position.int * int -> int

  (* The flags of `recv`, `send` and their kin. *)
  val peek : int
  val oob : int

  (* ---- Options *)

  (* The options, by Rune's names, which the layer turns into the system's
     own; `ENOPROTOOPT` where the system has no such option. *)
  structure Opt :
  sig
    val reuseAddr : int
    val reusePort : int
    val keepAlive : int
    (* ... every id of the table in A.3, each documented *)
  end

  (* `getOpt (h, opt)` is the value of `opt` on `h`. *)
  val getOpt : int * int -> int

  (* `setOpt (h, opt, v)` sets it. *)
  val setOpt : int * int * int -> int

  (* `setOptBytes (h, opt, v)` sets an option whose value is a record of
     the layer's encoding: a membership of a group. *)
  val setOptBytes : int * int * string -> int

  (* `getOptBytes (h, opt, out)` reads one into `out`. *)
  val getOptBytes : int * int * Word8Array.array -> int

  (* ---- Waiting *)

  (* `wait (h, events, limit)` waits until `h` is ready for `events`
     (1 reading, 2 writing) or `limit` passes (`NONE`: none): the events seen,
     0 at the limit.

     Raises: `SML90.Interrupt` when the user's interrupt ends the wait and
     interrupts are caught. *)
  val wait : int * int * Time.time option -> int

  (* A set of sockets waited on together: epoll on Linux, `poll` elsewhere
     in POSIX, `WSAPoll` on Windows. *)
  structure Poller :
  sig
    (* `create portable` is a new set; with `portable`, the `poll` one. *)
    val create : bool -> int

    (* `control (p, h, events, token)` watches `h` for `events` under
       `token`; events 0 stops. *)
    val control : int * int * int * int -> int

    (* `wait (p, out, limit)` writes a record of 8 bytes for each ready
       socket into `out`, its token then its events: how many. *)
    val wait : int * Word8Array.array * Time.time option -> int

    (* `close p` frees the set. *)
    val close : int -> int

    (* `backend p` is "epoll", "poll" or "wsapoll". *)
    val backend : int -> string
  end

  (* ---- Names *)

  type resolved = {family : int, kind : int, protocol : int, address : string}

  (* `resolve {host, service, family, kind, flags}` is what the system's
     resolver (getaddrinfo) answers, in its order.

     Raises: `OS.SysErr` whose name is the resolver's code ("noname",
     "again", "fail", ...) when it answers none. *)
  val resolve : {host : string, service : string, family : int, kind : int, flags : int}
                -> {canonical : string option, results : resolved list}

  (* `nameInfo (addr, flags)` is the name and service of an address. *)
  val nameInfo : string * int -> string * string

  type interface = {name : string, index : int, flags : int, mtu : int,
                    hardware : Word8Vector.vector, addresses : (string * int) list}

  (* `interfaces ()` is the machine's interfaces. *)
  val interfaces : unit -> interface list

  (* `interfaceIndex name` is the index of an interface, 0 when none. *)
  val interfaceIndex : string -> int

  (* `interfaceName i` is its name, "" when none. *)
  val interfaceName : int -> string

  (* ---- Interop and the collector *)

  (* `fromSocket s` is the handle of a socket of the Basis. *)
  val fromSocket : ('af, 'sock_type) Socket.sock -> int

  (* `toSocket h` is the Basis's socket of a handle, whose family and kind
     the caller vouches for. *)
  val toSocket : int -> ('af, 'sock_type) Socket.sock

  (* `ioDesc h` is the descriptor of `h` for `OS.IO`. *)
  val ioDesc : int -> OS.IO.iodesc

  (* `stableBytes` is the least length of a byte array that the collector
     never moves: one a completion of the system may write later. *)
  val stableBytes : int
end
```

The `docs/language.md` row (draft): *`basis.netsys` | `NetSys`, signature
`NET_SYS`: results, families, sockets, `recv`/`send` in place, messages,
options, `wait`, `Poller`, names, interop | Supported | Rune extension for
`lib/net`. Sockets are non-blocking and close-on-exec from creation; data
moves in place in byte arrays; addresses are the layer's canonical encoding;
results carry their error; waits end on the user's interrupt. Linux uses epoll,
other POSIX `poll`, Windows `WSAPoll`. The structure is `host=no`; native
host primitive shims report ENOSYS.*

### A.5 Findings of the audit (to fix or to file)

| Id | Finding | Where | Disposition |
|---|---|---|---|
| F1 | `OS.IO.poll` cannot be interrupted on POSIX: `sys_poll` restarts on `EINTR` without the flag, contrary to `docs/runtime.md:860-862` | `sys_posix.c:458`; `prims.c:2511-2517` | Fixed in `M1` (pass the flag down, as `sys_net_wait` does), with a test |
| F2 | The `poll` timeout overflows past ~24.8 days | `sys_posix.c:445-466` | Fixed in `M1` (wait in chunks) |
| F3 | POSIX sockets are not close-on-exec, so children inherit them | `sys_posix.c:1128, 1143` | `lib/net` fixed by `D2`; the Basis `Socket` in the `M9` rebase |
| F4 | A `write()` to a socket (`Posix.IO.writeVec`, a `BinIO` writer) raises SIGPIPE; `MSG_NOSIGNAL` is 0 where undefined | `sys_posix.c:1145-1156` | `lib/net` never writes; filed for the Basis |
| F5 | `Word8ArraySlice.vector` builds element by element (also `sendArr`, `Posix.IO.writeArr`) | `mono_array_slice_fn.sml:62` | Fixed in `M9` (one `bytes_extract`) |
| F6 | `NetHostDB` packs hosts into 1024 bytes and truncates silently | `sys_posix.c:1326-1341` | Filed |
| F7 | Static result buffers (`address[128]`, `strings[8192]`) are not reentrant: a blocker for the concurrent runtime | `sys_posix.c:863, 1122` | Avoided by `NetSys` (`R5`); filed for the Basis and the concurrent runtime |
| F8 | `INetSock.TCP.get/setNODELAY` ignore errors | `inetsock.sml:48-51` | Filed |

---

## Part B: `lib/net/addr` (Tier A; draft signatures)

```
lib/net/addr/
  README.md            <!-- Area: Protocols -->, "Network addresses"
  library.build        exports the six structures and signatures; no requires
  ip_addr_sig.sml ip_addr.sml  ip_prefix_sig.sml ip_prefix.sml  ip_trie_sig.sml ip_trie.sml
  ip_set_sig.sml ip_set.sml    sock_addr_sig.sml sock_addr.sml  host_port_sig.sml host_port.sml
  mac_addr_sig.sml mac_addr.sml
```

### B.1 `IP_ADDR`

```sml
(* Addresses of the Internet Protocol, versions 4 (RFC 791) and 6 (RFC 4291),
   as values: their text, their bytes, their order, and the blocks the IANA
   special-purpose registries reserve (RFC 6890).

   Area: Networking *)
signature IP_ADDR =
sig
  (* An address of one version. Two are equal when they are the same address
     of the same version; `::ffff:192.0.2.1` is not `192.0.2.1` (`unmap`). *)
  eqtype t

  datatype version = V4 | V6

  (* `version a` is the version of `a`. *)
  val version : t -> version

  (* ---- Making and taking apart *)

  (* `v4 (a, b, c, d)` is the address `a.b.c.d`.

     Example: `toString (v4 (0w192, 0w0, 0w2, 0w1)) = "192.0.2.1"` *)
  val v4 : Word8.word * Word8.word * Word8.word * Word8.word -> t

  (* `fromWord32 w` is the IPv4 address whose 32 bits are `w`. *)
  val fromWord32 : Word32.word -> t

  (* `toWord32 a` is the 32 bits of an IPv4 address; `NONE` for IPv6. *)
  val toWord32 : t -> Word32.word option

  (* `v6 (w0, w1, w2, w3)` is the IPv6 address of four 32-bit words, most
     significant first. *)
  val v6 : Word32.word * Word32.word * Word32.word * Word32.word -> t

  (* `toWords a` is the four words of `a`, an IPv4 address as mapped. *)
  val toWords : t -> Word32.word * Word32.word * Word32.word * Word32.word

  (* `fromBytes v` is the address of 4 or 16 bytes in network order. *)
  val fromBytes : Word8Vector.vector -> t option

  (* `toBytes a` is its 4 or 16 bytes. *)
  val toBytes : t -> Word8Vector.vector

  (* ---- Text *)

  (* `toString a` is the dotted quad of an IPv4 address, and the RFC 5952
     text of an IPv6 one.

     Example: `toString (valOf (fromString "2001:DB8:0:0:0:0:0:1")) = "2001:db8::1"` *)
  val toString : t -> string

  (* `fromString s` is the address that the whole of `s` writes: dotted
     decimal without leading zeros, or any RFC 4291 text; no zone.

     Example: `fromString "192.0.2.01" = NONE` *)
  val fromString : string -> t option

  (* `scan` is `fromString` as a reader. *)
  val scan : (char, 'a) StringCvt.reader -> (t, 'a) StringCvt.reader

  (* `fromStringLegacy s` also reads the forms of `inet_aton` (`a`, `a.b`,
     `a.b.c`, octal and hexadecimal parts) that `NetHostDB.fromString` and
     the WHATWG URL host parser take.

     Example: `fromStringLegacy "0x7f.1" = fromString "127.0.0.1"` *)
  val fromStringLegacy : string -> t option

  (* `toExpandedString a` is the eight groups of four digits of an IPv6
     address (the dotted quad of an IPv4 one). *)
  val toExpandedString : t -> string

  (* `toReverseName a` is the name under `in-addr.arpa` or `ip6.arpa`
     (RFC 1035 3.5, RFC 3596). *)
  val toReverseName : t -> string

  (* ---- Well-known addresses *)
  val anyV4 : t
  val anyV6 : t
  val loopbackV4 : t
  val loopbackV6 : t
  val broadcast : t

  (* ---- IPv4 inside IPv6 *)

  (* `toMapped a` is `::ffff:a.b.c.d` for an IPv4 `a`; `a` otherwise. *)
  val toMapped : t -> t

  (* `unmap a` is the IPv4 address that a mapped `a` carries; `a` otherwise.

     Law: `unmap (toMapped a) = a` for `version a = V4` *)
  val unmap : t -> t

  (* ---- The special-purpose registries (dated in the implementation) *)
  val isUnspecified : t -> bool
  val isLoopback : t -> bool
  val isPrivate : t -> bool          (* RFC 1918, fc00::/7 *)
  val isLinkLocal : t -> bool
  val isSharedAddressSpace : t -> bool
  val isDocumentation : t -> bool
  val isBenchmarking : t -> bool
  val isMulticast : t -> bool
  val isBroadcast : t -> bool
  val isReserved : t -> bool

  (* `isGlobal a` is whether a registry says `a` is globally reachable. *)
  val isGlobal : t -> bool

  (* `multicastScope a` is the scope of an IPv6 multicast address
     (RFC 4291 2.7), or of an IPv4 one by RFC 2365's blocks. *)
  val multicastScope : t -> int option

  (* ---- Order *)

  (* `compare (a, b)` puts IPv4 before IPv6, then numeric order. *)
  val compare : t * t -> order
  val hash : t -> word

  (* `succ a` is the next address of the version; `NONE` after the last. *)
  val succ : t -> t option
  val pred : t -> t option
end
```

### B.2 `IP_PREFIX`, `IP_TRIE`, `IP_SET` (abridged)

```sml
signature IP_PREFIX =
sig
  (* A prefix: an address and a length, the bits past the length zero. *)
  eqtype t
  val make : IpAddr.t * int -> t option          (* NONE when the length does not fit *)
  val network : t -> IpAddr.t
  val length : t -> int
  val fromString : string -> t option             (* "192.0.2.0/24"; host bits set: NONE *)
  val fromStringLoose : string -> t option        (* clears host bits *)
  val toString : t -> string
  val contains : t * IpAddr.t -> bool
  val subsumes : t * t -> bool
  val overlaps : t * t -> bool
  val first : t -> IpAddr.t
  val last : t -> IpAddr.t
  val netmask : t -> IpAddr.t
  val size : t -> IntInf.int
  val split : t -> (t * t) option
  val supernet : t -> t option
  val fromRange : IpAddr.t * IpAddr.t -> t list   (* RFC 4632 summarisation *)
  val aggregate : t list -> t list
  val compare : t * t -> order
end

signature IP_TRIE =
sig
  (* A persistent map from prefixes, with longest-prefix match. *)
  type 'a t
  val empty : 'a t
  val insert : 'a t * IpPrefix.t * 'a -> 'a t
  val remove : 'a t * IpPrefix.t -> 'a t
  val find : 'a t * IpPrefix.t -> 'a option
  val longestMatch : 'a t * IpAddr.t -> (IpPrefix.t * 'a) option
  val matches : 'a t * IpAddr.t -> (IpPrefix.t * 'a) list
  val foldl : (IpPrefix.t * 'a * 'b -> 'b) -> 'b -> 'a t -> 'b
  val size : 'a t -> int
end

signature IP_SET =
sig
  type t
  val empty : t
  val fromPrefixes : IpPrefix.t list -> t
  val member : t * IpAddr.t -> bool
  val union : t * t -> t
  val intersection : t * t -> t
  val difference : t * t -> t
  val toPrefixes : t -> IpPrefix.t list           (* minimal, sorted *)
end
```

### B.3 `SOCK_ADDR`, `HOST_PORT`, `MAC_ADDR` (abridged)

```sml
signature SOCK_ADDR =
sig
  (* The address of an end of a socket. `flow` and `scope` are IPv6's
     (RFC 3493), 0 for IPv4. *)
  datatype t =
      Ip of {addr : IpAddr.t, port : int, flow : Word32.word, scope : Word32.word}
    | Unix of string
    | UnixAbstract of string

  (* `ip (a, port)` is `Ip {addr = a, port = port, flow = 0w0, scope = 0w0}`.

     Raises: `Domain` when `port` is not in 0 .. 65535. *)
  val ip : IpAddr.t * int -> t

  val addr : t -> IpAddr.t option
  val port : t -> int option
  val withPort : t * int -> t

  (* `toString a` is `192.0.2.1:80`, `[2001:db8::1]:80`, `[fe80::1%3]:80`,
     `unix:/run/x.sock` or `unix:@name`. *)
  val toString : t -> string

  (* `fromString s` reads what `toString` writes, zones as numbers. *)
  val fromString : string -> t option

  (* `fromStringWith zone s` reads a zone by name through `zone`. *)
  val fromStringWith : (string -> Word32.word option) -> string -> t option

  val compare : t * t -> order
end

signature HOST_PORT =
sig
  datatype host = Name of string | Addr of IpAddr.t * string option   (* zone text *)
  type t = {host : host, port : int option}
  val fromString : string -> t option     (* "example.com", "example.com:443", "[::1]:80", "[fe80::1%eth0]:80" *)
  val toString : t -> string
  val withDefaultPort : t * int -> {host : host, port : int}
end

signature MAC_ADDR =
sig
  eqtype t
  val fromBytes : Word8Vector.vector -> t option   (* 6 bytes *)
  val toBytes : t -> Word8Vector.vector
  val fromString : string -> t option              (* "00:1a:2b:3c:4d:5e", "00-1A-...", "001a.2b3c.4d5e" *)
  val toString : t -> string
  val isMulticast : t -> bool
  val isLocal : t -> bool
end
```

---

## Part C: `lib/net` (Rune-only; draft signatures)

```
lib/net/
  README.md                    <!-- Area: Protocols -->, "Networking"
  library.build                requires net/addr end; exports below
  error_sig.sml error.sml      NetError
  deadline_sig.sml deadline.sml NetDeadline
  driver_sig.sml driver.sml    NetDriver (the record, current, using)
  driver_sync.sml              the sync driver -- with codec.sml the only files naming NetSys's data path (R1)
  codec.sml                    the layer's encodings <-> SockAddr, meta, records (private)
  sockopt_sig.sml sockopt.sml  SockOpt
  buffer_sig.sml buffer.sml    NetBuffer
  resolver_sig.sml resolver.sml NetResolver
  interface_sig.sml interface.sml NetInterface
  stream_sig.sml stream.sml    NetStream
  conn_sig.sml conn.sml        NetConn
  tcp_sig.sml tcp.sml          Tcp (Happy Eyeballs)
  udp_sig.sml udp.sml          Udp
  unix_socket_sig.sml unix_socket.sml UnixSocket
  loop_sig.sml loop.sml        NetLoop (timer heap)
  compat_sig.sml compat.sml    NetCompat
  icmp_sig.sml icmp.sml        Icmp (M12)
  addr/                        the library net/addr (Part B)
  sim/                         the library net/sim (Part D)
```

### C.1 `NET_ERROR`, `NET_DEADLINE`

```sml
signature NET_ERROR =
sig
  datatype kind = Refused | Reset | Aborted | TimedOut | HostUnreachable | NetworkUnreachable
                | NetworkDown | AddressInUse | AddressNotAvailable | NotConnected | Closed
                | Cancelled | MessageTooLong | PermissionDenied | TooManyOpen | NoBufferSpace
                | Unsupported | NameNotFound | NameTemporary | NameFailure | UnexpectedEnd
                | LimitExceeded | Other of OS.syserror option

  (* A failure: its kind, the operation ("connect", "read", ...), the
     address involved, and the bytes moved before it. *)
  type error = {kind : kind, operation : string, address : SockAddr.t option, transferred : int}

  exception Error of error

  datatype 'a outcome = Done of 'a | Failed of error

  (* `fromSysError e` is the kind of a system error, by its name. *)
  val fromSysError : OS.syserror -> kind

  (* `isTransient k` is whether trying again may succeed. *)
  val isTransient : kind -> bool

  val kindToString : kind -> string
  val toString : error -> string
end

signature NET_DEADLINE =
sig
  (* An instant on the current driver's clock, which never goes back, or
     never. *)
  type t
  val never : t
  val now : unit -> t
  val after : Time.time -> t
  val earlier : t * t -> t
  val remaining : t -> Time.time option     (* NONE for never; zero once passed *)
  val expired : t -> bool
  val compare : t * t -> order
end
```

### C.2 `SOCK_OPT`

```sml
signature SOCK_OPT =
sig
  (* An option of a socket whose value is an 'a. *)
  type 'a key

  (* An option with a value, to give a socket as it is made. *)
  type setting

  (* `set (k, v)` is the setting of `k` to `v`. *)
  val set : 'a key * 'a -> setting

  (* `name k` is the option's name, for messages. *)
  val name : 'a key -> string

  val reuseAddress : bool key
  val reusePort : bool key
  val keepAlive : bool key
  val keepAliveIdle : Time.time key
  val keepAliveInterval : Time.time key
  val keepAliveCount : int key
  val sendBuffer : int key
  val receiveBuffer : int key
  val linger : Time.time option key
  val broadcast : bool key
  val bindDevice : string key
  val noDelay : bool key
  val userTimeout : Time.time key
  val notSentLowWater : int key
  val cork : bool key
  val fastOpen : int key
  val v6Only : bool key
  val ttl : int key
  val trafficClass : int key
  val dontFragment : bool key
  val pathMtu : int key                  (* read only: setting raises Unsupported *)
  val multicastTtl : int key
  val multicastLoop : bool key
  val multicastInterface : int key
  val receivePacketInfo : bool key
  val receiveTrafficClass : bool key
  val receiveHopLimit : bool key
  val udpSegment : int key
  val udpGro : bool key
  val pendingError : NetError.kind option key   (* read only *)
end
```

### C.3 `NET_CONN`, `TCP`, `UNIX_SOCKET`

```sml
(* Connections of a stream socket, TCP's or a Unix one's, and listeners:
   reading and writing in place, half-closing, deadlines and options. One
   reader and one writer may use a connection at once; `close` ends both.

   Area: Networking *)
signature NET_CONN =
sig
  type conn
  type listener

  (* `accept l` is the next connection made to `l`, waiting for one.

     Raises: `NetError.Error` with `TooManyOpen` when the program has no
     descriptor left. *)
  val accept : listener -> conn
  val accept' : listener * NetDeadline.t -> conn
  val listenerAddresses : listener -> SockAddr.t list
  val closeListener : listener -> unit

  (* `read (c, slice)` reads at least one byte into `slice`, waiting until
     there is one, until the end of the stream (0) or until the read
     deadline. *)
  val read : conn * Word8ArraySlice.slice -> int
  val readVec : conn * int -> Word8Vector.vector
  val readExactly : conn * Word8ArraySlice.slice -> unit

  (* `write (c, slice)` writes some of `slice`: how many bytes went. *)
  val write : conn * Word8VectorSlice.slice -> int
  val writeArr : conn * Word8ArraySlice.slice -> int

  (* `writeAll (c, slices)` writes all of the slices in order. *)
  val writeAll : conn * Word8VectorSlice.slice list -> unit
  val writeString : conn * string -> unit

  (* `sendFile (c, {file, offset, length})` sends a part of a file, by the
     system's own copy where there is one. *)
  val sendFile : conn * {file : Posix.FileSys.file_desc, offset : Position.int, length : int} -> int

  (* `shutdownWrite c` sends the end of the stream; reading goes on. *)
  val shutdownWrite : conn -> unit

  (* `close c` closes the connection; again, it does nothing. *)
  val close : conn -> unit

  (* `abort c` resets the connection (a linger of zero, then close). *)
  val abort : conn -> unit
  val isClosed : conn -> bool

  val local : conn -> SockAddr.t
  val peer : conn -> SockAddr.t

  val setReadDeadline : conn * NetDeadline.t -> unit
  val setWriteDeadline : conn * NetDeadline.t -> unit
  val setDeadline : conn * NetDeadline.t -> unit

  val get : conn * 'a SockOpt.key -> 'a
  val set : conn * 'a SockOpt.key * 'a -> unit

  (* `toStream c` is `c` as a stream of bytes. *)
  val toStream : conn -> NetStream.stream
end

signature TCP =
sig
  type conn = NetConn.conn
  type listener = NetConn.listener

  (* `connect addr` is a TCP connection to `addr`. *)
  val connect : SockAddr.t -> conn
  val connect' : {remote : SockAddr.t, local : SockAddr.t option, deadline : NetDeadline.t,
                  settings : SockOpt.setting list} -> conn

  (* `connectHost (host, port)` resolves `host` with the system's resolver
     and connects to the first of its addresses that answers, racing the
     families as RFC 8305 says. *)
  val connectHost : string * int -> conn
  val connectHost' : {host : string, port : int, resolver : NetResolver.resolver,
                      family : NetResolver.family, deadline : NetDeadline.t,
                      attemptDelay : Time.time, settings : SockOpt.setting list} -> conn

  (* `listen addr` listens on `addr`: the backlog `SOMAXCONN`, the address
     reusable as POSIX means it, both versions on `::`. *)
  val listen : SockAddr.t -> listener
  val listen' : {local : SockAddr.t, backlog : int, settings : SockOpt.setting list} -> listener

  (* `listenAny port` listens on every address of the machine, of both
     versions where there are both. *)
  val listenAny : int -> listener

  (* `info c` is what the system says of the connection (Linux's TCP_INFO,
     Windows' SIO_TCP_INFO); `NONE` where it says nothing. *)
  val info : conn -> {rtt : Time.time, rttVariance : Time.time, congestionWindow : int,
                      retransmits : int, bytesAcked : Position.int} option
end

signature UNIX_SOCKET =
sig
  type conn = NetConn.conn
  type listener = NetConn.listener
  type dgram

  val connect : string -> conn
  val connectAbstract : string -> conn
  val listen : string -> listener              (* refuses a path that exists *)
  val listenAbstract : string -> listener
  val pair : unit -> conn * conn
  val peerCredentials : conn -> {pid : int, uid : int, gid : int} option

  val bindDgram : string -> dgram
  val sendTo : dgram * string * Word8VectorSlice.slice -> unit
  val recvFrom : dgram * Word8ArraySlice.slice -> int * string
  val closeDgram : dgram -> unit
end
```

### C.4 `UDP`

```sml
signature UDP =
sig
  type socket

  (* `bind addr` is a datagram socket bound to `addr` (port 0: one the
     system picks). *)
  val bind : SockAddr.t -> socket
  val bind' : {local : SockAddr.t, settings : SockOpt.setting list} -> socket
  val unbound : IpAddr.version -> socket

  (* `connect (s, addr)` sends to and receives from `addr` alone. *)
  val connect : socket * SockAddr.t -> unit

  (* `sendTo (s, addr, slice)` sends one datagram, whole.

     Raises: `NetError.Error` with `MessageTooLong` when it does not fit. *)
  val sendTo : socket * SockAddr.t * Word8VectorSlice.slice -> unit
  val send : socket * Word8VectorSlice.slice -> unit

  (* `recvFrom (s, slice)` is one datagram's length and source; the rest of
     a longer one is lost (`recvMsg` says so). *)
  val recvFrom : socket * Word8ArraySlice.slice -> int * SockAddr.t
  val recv : socket * Word8ArraySlice.slice -> int

  (* What the system says of a datagram received, as the socket was asked:
     the address it was sent to and the interface it came in on (PKTINFO),
     the traffic class with its ECN bits, the hop limit, whether it was cut,
     and the size of the segments GRO joined. *)
  type received = {source : SockAddr.t, destination : IpAddr.t option, interface : int option,
                   trafficClass : int option, hopLimit : int option, truncated : bool,
                   segmentSize : int option}
  type sending = {destination : SockAddr.t option, source : IpAddr.t option,
                  interface : int option, trafficClass : int option, segmentSize : int option}

  val recvMsg : socket * Word8ArraySlice.slice -> int * received
  val sendMsg : socket * sending * Word8VectorSlice.slice list -> unit

  (* `recvBatch (s, slices)` receives up to one datagram into each slice in
     one call where the system can: what came, in order. *)
  val recvBatch : socket * Word8ArraySlice.slice list -> (int * SockAddr.t) list

  (* `sendBatch (s, datagrams)` sends them, in one call where the system
     can: how many went. *)
  val sendBatch : socket * (SockAddr.t * Word8VectorSlice.slice) list -> int

  (* `join (s, {group, interface, source})` joins a multicast group: any
     source (ASM), or only `source` (SSM, RFC 3678). *)
  val join : socket * {group : IpAddr.t, interface : int option, source : IpAddr.t option} -> unit
  val leave : socket * {group : IpAddr.t, interface : int option, source : IpAddr.t option} -> unit

  val local : socket -> SockAddr.t
  val setReadDeadline : socket * NetDeadline.t -> unit
  val setWriteDeadline : socket * NetDeadline.t -> unit
  val get : socket * 'a SockOpt.key -> 'a
  val set : socket * 'a SockOpt.key * 'a -> unit
  val close : socket -> unit
end
```

### C.5 `NET_RESOLVER`, `NET_INTERFACE`, `NET_BUFFER`, `NET_COMPAT`

```sml
signature NET_RESOLVER =
sig
  type resolver
  datatype family = AnyFamily | OnlyV4 | OnlyV6

  (* The system's resolver: getaddrinfo. It blocks the program and does not
     keep a deadline (it cannot be interrupted) on the current runtime. *)
  val system : resolver

  (* `lookup (r, {host, family, deadline})` is the addresses of `host`, in
     the resolver's order. A literal is itself; `localhost` is loopback.

     Raises: `NetError.Error` with `NameNotFound`, `NameTemporary` or
     `NameFailure`. *)
  val lookup : resolver * {host : string, family : family, deadline : NetDeadline.t} -> IpAddr.t list
  val reverse : resolver * IpAddr.t * NetDeadline.t -> string list

  (* `custom {name, lookup, reverse}` is a resolver of the functions: a DNS
     client's, a cache's, a test's. *)
  val custom : {name : string,
                lookup : {host : string, family : family, deadline : NetDeadline.t} -> IpAddr.t list,
                reverse : IpAddr.t * NetDeadline.t -> string list} -> resolver
  val static : (string * IpAddr.t list) list -> resolver
  val fallback : resolver * resolver -> resolver
  val name : resolver -> string

  val servicePort : string * {udp : bool} -> int option
  val hostName : unit -> string
end

signature NET_INTERFACE =
sig
  type t = {name : string, index : int, up : bool, running : bool, loopback : bool,
            multicast : bool, pointToPoint : bool, mtu : int option,
            hardware : MacAddr.t option, addresses : {addr : IpAddr.t, prefixLength : int} list}
  val list : unit -> t list
  val index : string -> Word32.word option     (* for SockAddr.fromStringWith *)
  val name : int -> string option
end

signature NET_BUFFER =
sig
  (* Arrays of bytes kept for I/O, at least `stableSize` long, so that the
     collector never moves them and a completion of the system may write
     into them in place (D4). *)
  type pool
  val stableSize : int
  val pool : {size : int, count : int} -> pool
  val take : pool -> Word8Array.array          (* a new one when the pool is empty *)
  val give : pool * Word8Array.array -> unit
  val size : pool -> int
end

signature NET_COMPAT =
sig
  (* Sockets of the Basis, and sockets a program was given. The family and
     kind of a Basis socket are the caller's word. *)
  val fromSocket : ('af, Socket.active Socket.stream) Socket.sock -> NetConn.conn
  val toSocket : NetConn.conn -> ('af, Socket.active Socket.stream) Socket.sock
  val listenerFromSocket : ('af, Socket.passive Socket.stream) Socket.sock -> NetConn.listener
  val udpFromSocket : ('af, Socket.dgram) Socket.sock -> Udp.socket

  (* `activated ()` is the listeners systemd passed (LISTEN_PID,
     LISTEN_FDS, sd_listen_fds(3)); [] when none. *)
  val activated : unit -> NetConn.listener list
end
```

### C.6 `NET_STREAM`

```sml
signature NET_STREAM =
sig
  type stream

  val make : {name : string,
              read : Word8ArraySlice.slice -> int,
              write : Word8VectorSlice.slice list -> int,
              shutdownWrite : unit -> unit,
              close : unit -> unit,
              setReadDeadline : NetDeadline.t -> unit,
              setWriteDeadline : NetDeadline.t -> unit} -> stream

  val name : stream -> string
  val read : stream * Word8ArraySlice.slice -> int
  val readExactly : stream * Word8ArraySlice.slice -> unit
  val write : stream * Word8VectorSlice.slice list -> int
  val writeAll : stream * Word8VectorSlice.slice list -> unit
  val shutdownWrite : stream -> unit
  val close : stream -> unit
  val setReadDeadline : stream * NetDeadline.t -> unit
  val setWriteDeadline : stream * NetDeadline.t -> unit

  (* `limit (s, n)` reads at most `n` more bytes of `s`, then the end. *)
  val limit : stream * Position.int -> stream

  (* `copy (from, to)` copies until the end of `from`: how many bytes. *)
  val copy : stream * stream -> Position.int

  (* `scripted input` is a stream whose reads give `input` (in the pieces
     given, then the end) and the function that gives what was written. *)
  val scripted : Word8Vector.vector list -> stream * (unit -> Word8Vector.vector)

  structure Reader :
  sig
    type reader
    val new : stream * int -> reader
    val read : reader * Word8ArraySlice.slice -> int
    (* `line (r, max)` is the next line without its LF or CRLF; NONE at the
       end. Raises: `NetError.Error` with `LimitExceeded` past `max`. *)
    val line : reader * int -> string option
    val until : reader * Word8Vector.vector * int -> Word8Vector.vector option
    val exactly : reader * int -> Word8Vector.vector
    val peek : reader * int -> Word8Vector.vector
    val buffered : reader -> int
    val rest : reader -> stream
  end

  structure Writer :
  sig
    type writer
    val new : stream * int -> writer
    val write : writer * Word8VectorSlice.slice -> unit
    val writeString : writer * string -> unit
    val flush : writer -> unit
    val buffered : writer -> int
  end

  val toBinIO : stream -> BinIO.instream * BinIO.outstream
  val toTextIO : stream -> TextIO.instream * TextIO.outstream
end
```

### C.7 `NET_LOOP`

```sml
(* An event loop: operations begun now whose results come later, to a
   function, so that one program serves many sockets without threads. Each
   callback runs once, on the loop, in `run`; a cancelled operation's with
   `Cancelled`. Readiness is the loop's business, never its caller's.

   Area: Networking *)
signature NET_LOOP =
sig
  type loop
  type ticket

  val create : unit -> loop
  val create' : {strict : bool} -> loop

  (* `run l` runs the loop until no operation or timer is left, or until
     `stop l`. An exception a callback raises leaves `run`. *)
  val run : loop -> unit
  val runUntil : loop * NetDeadline.t -> unit
  val stop : loop -> unit

  val defer : loop * (unit -> unit) -> unit
  val after : loop * Time.time * (unit -> unit) -> ticket
  val every : loop * Time.time * (unit -> unit) -> ticket
  val cancel : ticket -> unit

  val accept : loop * NetConn.listener * (NetConn.conn NetError.outcome -> unit) -> ticket
  (* `acceptEach (l, lst, f)` gives `f` every connection until cancelled,
     backing off when descriptors run out (io_uring's multishot accept,
     later). *)
  val acceptEach : loop * NetConn.listener * (NetConn.conn NetError.outcome -> unit) -> ticket
  val connect : loop * SockAddr.t * SockOpt.setting list * (NetConn.conn NetError.outcome -> unit) -> ticket
  val connectHost : loop * {host : string, port : int, resolver : NetResolver.resolver}
                    * (NetConn.conn NetError.outcome -> unit) -> ticket
  val read : loop * NetConn.conn * Word8ArraySlice.slice * (int NetError.outcome -> unit) -> ticket
  (* `write (l, c, slices, k)` writes all of the slices, in order, then
     calls `k`. *)
  val write : loop * NetConn.conn * Word8VectorSlice.slice list * (unit NetError.outcome -> unit) -> ticket
  val recvFrom : loop * Udp.socket * Word8ArraySlice.slice
                 * ((int * SockAddr.t) NetError.outcome -> unit) -> ticket
  val sendTo : loop * Udp.socket * SockAddr.t * Word8VectorSlice.slice * (unit NetError.outcome -> unit) -> ticket

  (* `watch (l, d, {read, write}, k)` calls `k` each time the foreign
     descriptor `d` (standard input, a pipe) is ready, until cancelled. *)
  val watch : loop * OS.IO.iodesc * {read : bool, write : bool} * (unit -> unit) -> ticket
end
```

`connectHost` resolves through the resolver's own function. The system
resolver runs synchronously inside the loop and posts its result: this is
documented, and a `lib/dns` resolver makes it non-blocking.

### C.8 `NET_DRIVER` (the seam; public for implementers)

```sml
(* How the library waits: the one place that knows whether waiting stops
   the program (the sync driver, today), a fiber (the concurrent runtime's
   driver, later) or a simulated world (lib/net/sim). Every operation of
   lib/net goes through the driver of the object it acts on, which is the
   driver current when that object was made (docs/plans/lib/net.md, D13).

   Area: Networking *)
signature NET_DRIVER =
sig
  type handle = int
  datatype domain = Inet | Inet6 | Local
  datatype kind = Stream | Dgram | Raw

  type poller = {update : handle * int * int -> unit,           (* handle, events (0: stop), token *)
                 wait : NetDeadline.t * int -> (int * int) list, (* (token, events) *)
                 close : unit -> unit}

  type t =
    {name : string,
     now : unit -> Time.time,
     sleep : NetDeadline.t -> unit,
     socket : domain * kind * int -> handle,
     bind : handle * SockAddr.t -> unit,
     listen : handle * int -> unit,
     accept : handle * NetDeadline.t -> handle * SockAddr.t,
     tryAccept : handle -> (handle * SockAddr.t) option,
     connect : handle * SockAddr.t * NetDeadline.t -> unit,
     startConnect : handle * SockAddr.t -> bool,
     finishConnect : handle -> unit,
     recv : handle * Word8ArraySlice.slice * NetDeadline.t -> int,
     tryRecv : handle * Word8ArraySlice.slice -> int option,
     send : handle * Word8VectorSlice.slice list * NetDeadline.t -> int,
     trySend : handle * Word8VectorSlice.slice list -> int option,
     recvMsg : handle * Word8ArraySlice.slice * NetDeadline.t -> int * Udp_received,
     sendMsg : handle * Udp_sending * Word8VectorSlice.slice list * NetDeadline.t -> int,
     recvBatch : handle * Word8ArraySlice.slice list * NetDeadline.t -> (int * SockAddr.t) list,
     sendBatch : handle * (SockAddr.t * Word8VectorSlice.slice) list * NetDeadline.t -> int,
     shutdown : handle * int -> unit,
     close : handle -> unit,
     local : handle -> SockAddr.t,
     peer : handle -> SockAddr.t,
     getOpt : handle * int -> int,
     setOpt : handle * int * int -> unit,
     setOptBytes : handle * int * string -> unit,
     poller : unit -> poller,
     resolve : {host : string, family : int, passive : bool} -> IpAddr.t list,   (* blocking (R7) *)
     reverse : IpAddr.t -> string list,                                         (* blocking (R7) *)
     interfaces : unit -> NetSys_interface list,                                (* blocking (R7) *)
     sendFile : handle * int * Position.int * int * NetDeadline.t -> int}       (* may block (R7) *)

  (* The driver of the current runtime: non-blocking sockets and a wait on
     the one handle (D3). *)
  val sync : t

  val current : unit -> t

  (* `using (d, f)` is `f ()` with `d` current, put back after it returns or
     raises. *)
  val using : t * (unit -> 'a) -> 'a
end
```

The two placeholder types `Udp_received` / `Udp_sending` and
`NetSys_interface` are the records of `C.4` and `A.4`, declared in a private
`NetTypes` file that both the driver and `Udp` see; M0 sign-off settles where
they live.

---

## Part D: `lib/net/sim` (Rune-only)

```sml
(* A simulated network, for tests: hosts with addresses, links with latency,
   loss, reordering and bandwidth, partitions, a virtual clock and a seed.
   The same seed gives the same run, event for event.

   Area: Networking *)
signature SIM_NET =
sig
  type world
  type host

  val world : {seed : Word64.word, latency : Time.time * Time.time, loss : real,
               reorder : real, mtu : int} -> world
  val host : world * {name : string, addresses : IpAddr.t list} -> host

  (* `driver (w, h)` is a driver whose sockets are `h`'s in `w`: direct-style
     code under `NetDriver.using` runs as `h`, and the world runs its other
     hosts' loops while that code waits. *)
  val driver : world * host -> NetDriver.t

  (* `loop (w, h)` is an event loop of `h` in `w`. *)
  val loop : world * host -> NetLoop.loop

  val resolver : world -> NetResolver.resolver

  val link : world * host * host * {latency : Time.time, loss : real, bandwidth : int option} -> unit
  val partition : world * host list * host list -> unit
  val heal : world -> unit

  (* `run w` runs every loop of the world until nothing is left to do. *)
  val run : world -> unit
  val advance : world * Time.time -> unit
  val now : world -> Time.time

  (* `trace w` is the events so far, one line each, for golden files. *)
  val trace : world -> string list
end
```

Direct-style code under `SimNet.driver` is sound on a single-threaded runtime
because exactly one actor (the code under test) blocks, and every other
simulated host is a `NetLoop` that the world runs while it waits.

**The driver conformance suite** lives in `tests/lib/net/conformance.sml` and runs
under every driver, as `using (d, ...)`. Scenarios:

- **Basic exchange:** echo, half-close, reset, refused, an address in use.
- **Deadlines:** a read deadline in the past, a deadline that passes
  mid-read, write back-pressure under a deadline (`R3`: nothing transferred).
- **Close:** close while an operation is pending (`R4`; trivially true today,
  live on the fiber driver).
- **Datagrams:** truncation, `MessageTooLong`.
- **Loop:** cancellation runs the callback once with `Cancelled`.
- **Happy Eyeballs:** ordering and timing (simulated driver).
- **Buffers:** a buffer is not touched after its operation returns (checked
  by poisoning the slice after the call and reading it back after further
  operations).

The sync driver and the simulated one run it in `make check`. Each future
driver must pass it before it becomes a default.

---

## Part E: The retrofit, in detail

### E.1 Operation map (what the fiber driver will do)

| Driver operation | Today (sync driver) | io_uring (Linux) | Windows (IOCP) |
|---|---|---|---|
| `socket` | `net_socket` (`SOCK_NONBLOCK\|SOCK_CLOEXEC`) | plain `socket()` or `IORING_OP_SOCKET` (5.19) | `WSASocketW(WSA_FLAG_OVERLAPPED)` (already) + `CreateIoCompletionPort` on first asynchronous use, `FILE_SKIP_COMPLETION_PORT_ON_SUCCESS` |
| `connect` | `connect` → `EINPROGRESS` → wait writable → `SO_ERROR` | `IORING_OP_CONNECT` (5.5) | `ConnectEx` (needs a bound socket) |
| `accept` | `accept4` → `EAGAIN` → wait readable | `IORING_OP_ACCEPT` (5.5); multishot for `acceptEach` (5.19) | `AcceptEx` + `SO_UPDATE_ACCEPT_CONTEXT` |
| `recv` | `recv` → `EAGAIN` → wait | `IORING_OP_RECV` (5.6); multishot with provided buffers (6.0) where `NetBuffer` pools are registered | `WSARecv` overlapped |
| `send` (gather) | `sendmsg` with iovecs, `MSG_NOSIGNAL` | `IORING_OP_SENDMSG`; `IORING_OP_SEND_ZC` (6.0) for large pooled buffers | `WSASend` with `WSABUF`s |
| `recvMsg` / `sendMsg` | `recvmsg` / `sendmsg` | `IORING_OP_RECVMSG` / `SENDMSG` | `WSARecvMsg` / `WSASendMsg` overlapped |
| `shutdown` / `close` | `shutdown` / `close` | `IORING_OP_SHUTDOWN` (5.11) / `IORING_OP_CLOSE` | `shutdown` / `closesocket` (cancels pending) |
| `sendFile` | `sendfile` | `IORING_OP_SPLICE` through a pipe | `TransmitFile` |
| deadline | the wait's timeout | `IORING_OP_LINK_TIMEOUT` (5.5) | a timer, then `CancelIoEx` |
| close or deadline wakes (`R4`) | n/a (one thread of control) | `IORING_OP_ASYNC_CANCEL` | `CancelIoEx` |
| `resolve` | `getaddrinfo` (blocks the program) | a blocking pool | `GetAddrInfoExW` asynchronous (Windows 8+) |
| `poller` (for `NetLoop`, `watch`) | epoll / `poll(2)` / `WSAPoll` | `IORING_OP_POLL_ADD` multishot, or epoll in a ring | `WSAPoll`, or AFD polling |

### E.2 What `lib/net` will ask of the concurrent runtime

`M10` adds these as a section of
[concurrent-runtime.md](../concurrent-runtime/concurrent-runtime.md):

1. **Submit and await** an operation of the E.1 vocabulary on a `NetSys`
   handle, with a linked deadline and cancellation, from SML through a Basis
   extension. **The cancellation's completion must be awaitable** (`R3`).
2. **Park and unpark a fiber**; know whether the caller is on a fiber; keep
   fiber-local storage (`NetDriver.using`, `SimNet`).
3. **Pin a byte array** for an operation's lifetime (`vm_pin` semantics, a
   copy only below `stableBytes`), and **register long-lived buffers**
   (`NetBuffer` pools) as fixed and provided buffers.
4. **A blocking pool** for `getaddrinfo`, `getifaddrs` and disk-bound
   `sendfile` (`R7`).
5. **Atomic compare-and-exchange** on a cell (a connection's closed state,
   `R4`).
6. **Reentrant system calls**: no static buffers or global `errno` in the
   paths `NetSys` uses (`R5`, `F7`).
7. **`SO_REUSEPORT` listeners per scheduler** (Linux), so accepting scales
   across cores without a shared queue.
8. **A readiness fallback** when io_uring is unavailable or disabled (`R9`).

### E.3 Why not wait for the concurrent runtime

- **Most of this roadmap does not depend on how the runtime waits.** The
  addresses, the resolver, options, errors, deadlines, streams, the
  simulation and the in-place primitives are all independent of it, and the
  protocol roadmaps need them now.
- **The concurrent runtime is a draft.** Its io_uring and IOCP design will
  benefit from a working client that has already fixed the operation
  vocabulary and the buffer contract against the real kernel (`E3`, `E4`)
  rather than on paper.
- **The readiness path is needed permanently anyway (`R9`).**

---

## Experiments (`E1`-`E7`)

These follow the concurrent-runtime brief's rule: prototypes, simulations and
benchmarks, not speculation. Benchmarks on this WSL2 machine are indicative
only; vCPUs are not pinned, and definitive numbers come from the Windows host
or bare metal.

| Id | Question | Method | Bar / decision |
|---|---|---|---|
| E1 | What does the Basis path cost, and what does `NetSys` save? | Loopback echo (1 B round trips; 1 KiB and 64 KiB streams) through `Socket.recvArr`/`sendArr`, `recvVecNB`, and `NetSys`; `strace -c -f` system calls per operation; `runevm --count` bytes allocated per operation; wall time | `NetSys.recv` of ready data: 1 system call, 0 bytes allocated; `send`: 1 system call, 0 bytes; wait-and-retry: 2 system calls; numbers recorded in `M9`'s `perf-check` budgets |
| E2 | How do the readiness backends scale? | 10 / 100 / 1,000 / 10,000 idle connections + 1 active, a `NetLoop` echo; epoll vs `poll(2)` vs `WSAPoll`; time per wait and `epoll_ctl` count | epoll flat in idle count; `epoll_ctl` only on transitions; `poll(2)` and `WSAPoll` documented as O(n) |
| E3 | Does the operation vocabulary and buffer contract hold on io_uring? | A C-only harness (raw `io_uring_setup`/`io_uring_enter`, no liburing) for recv, send, accept and connect: sync-completion latency vs non-blocking + `poll`; LINK_TIMEOUT against completion races; multishot recv with a provided-buffer ring | `R3` holds (the cancellation's completion is observed before the buffer is reused; a racing completion's data is returned); the results feed E.1 and the concurrent-runtime section; **the harness is not merged into the VM** unless the owner decides |
| E4 | The same on Windows 11 | `WSARecv`/`WSASend` overlapped + `GetQueuedCompletionStatusEx` + `CancelIoEx` races; `WSAPoll`'s failed-connect report; `IPV6_V6ONLY` default; `SO_EXCLUSIVEADDRUSE` | As E3; the `WSAPoll` result sets whether the `SO_ERROR` check on a connect deadline is a fallback or always on |
| E5 | Does in-place I/O hold under the collector? | `basis.netsys_*` and `tests/lib/net` under `make test-stress` (a collection at nearly every allocation), `make test-heap` (`--gc-verify`), the ASan VM; `NetBuffer` pools vs fresh arrays, minor collections and bytes promoted | No failures; pooled arrays never move (asserted by address in a debug build) |
| E6 | Happy Eyeballs and deadlines under real impairment | `unshare -rn`, `tc netem` (verified here): IPv6 blackholed, 1-10% loss, 10-200 ms delay; `Tcp.connectHost` time to connect; read deadline accuracy | Time to connect with IPv6 blackholed ≈ attempt delay + RTT (±20 ms); deadlines fire within one scheduling tick |
| E7 | Python as an oracle | `ipaddress` (classification, text, prefixes) on 100,000 random values compared with `net/addr`; differences checked against the IANA CSVs and recorded | Every difference explained. Python changed `is_private`/`is_global` to follow the registries in its 2024 releases, and the 3.12.3 on this machine predates that, so the IANA CSVs are the authority and Python's differences are recorded by version |

---

## Testing, verification and oracles

- **Basis (`M1`, `M4`, `M6`, `M7`, `M9`):**
  - `tests/lang/basis.netsys_*.sml` with hand-checked `.expected` files,
    covering every member (loopback only; ports read back; `::1` scenarios
    print the same whether it exists or not).
  - `tests/basis/netsys{,_sig}.sml`.
  - `make check-isa`, `make check-docs`.
  - **The `vm` profile**, required because these milestones change the VM:
    `make vm-asan && bin/rune-suite --vm bin/runevm-stack-asan`,
    `make test-stress`, `make test-heap`, `make windows && make test-windows`,
    `make portability && make test-portability` (the canonical encoding and
    the poller records on i386 and big-endian ppc64).
- **`lib/net/addr` (`M2`):**
  - Six-host suites in `tests/lib/net/addr/`: RFC 5952 §4 vectors, RFC 4291
    §2.2 forms, RFC 4632 examples, registry rows, RFC 1035 and RFC 3596
    reverse names.
  - `lib/test/property` laws: `fromString (toString a) = SOME a`;
    `unmap (toMapped a) = a`; prefix algebra (`contains`, `aggregate`
    idempotent and minimal, `fromRange` exact); `IpSet` against a list model.
  - E7's vectors committed as data, so `make check` needs no Python.
  - `make test-lib-hosts`. Any host failure is recorded as `HOST-BUG` with a
    report under `docs/bugreport/HOST`, never worked around (AGENTS.md).
- **`lib/net` (`M3`-`M9`):**
  - `tests/lib/net/*.sml` on `lib/test/unit`: TCP, UDP and Unix on loopback,
    for IPv4 and IPv6, dual stack, deadlines, errors, options, resolver
    (`localhost`, literals, static and fallback), interfaces (loopback
    present), streams, readers' limits, `BinIO` and `TextIO`, loop, compat,
    Happy Eyeballs (simulated and real fallback from `::1` refusing).
  - The `R1`/`R8` lint.
  - The driver conformance suite (sync and simulated).
  - `perf-check` budgets from E1.
- **Interop (`M11`):** Python 3 peers under `tests/lib/net/interop/`
  (`asyncio` echo, half-close, UDP multicast, Unix sockets, large random
  payloads compared by hash), run by `bin/rune-protocol-check`
  (`tests/runner/protocolchecks.sml` gains `net`).
- **Fault tier (`M11`):** the netem namespace runs of E6, in `--profile
  library` and the nightly tier. They are skipped with instructions where
  unprivileged user and network namespaces are unavailable (Ubuntu 24.04
  runners restrict them through AppArmor), and they are not part of
  `make check`.
- **Never the open Internet.** No test or example run by the runner touches
  it; documentation `Example:`s are pure (`docs/doc-comments.md`).

---

## Milestone specifications

### M0: This roadmap

- **Deliverables.** This document.
- **Sign-off.**
  - The owner answers the open questions below.
  - The signatures are materialised in a scratch tree and checked with
    `RUNE_LINT=2 bin/rune --typecheck-only`, `bin/runedoc --lint` and
    `bin/rune --basis-check`. The placeholder record types of C.8 are settled
    then.

### M1: `NetSys` core

- **Runtime.**
  - `sys.h`, `sys_posix.c`, `sys_win.c` and `sys_none.c`: socket, socketpair,
    bind, listen, connect, connect_result, accept, recv, send, sendv,
    recvfrom, sendto, shutdown, close, local, peer, getopt and setopt (the
    core ids), and wait.
  - Primitives in `src/isa/prims.sml` (`make isa`), `runtime/prims.c`,
    `docs/bytecode.md`, and the shims in `tests/basis/host/rune-prim.sml`.
- **Basis.**
  - The `Word8Array` view and the new `seal_word8array.sml`.
  - `lib/basis/{netsys_sig,netsys,seal_netsys}.sml` and their lines in
    `library.build`.
  - Docs: the `basis.netsys` row, `docs/runtime.md` (*The system layer*,
    networking), `docs/architecture.md`.
- **Fixes.** `F1` and `F2`, with a test each.
- **Exit.**
  - `make check` and the `vm` profile pass (Windows, portability, ASan,
    stress, heap).
  - E1's measurement shows the bar met.

### M2: `lib/net/addr`

- **Deliverables.**
  - The six structures and their signatures, the README and `library.build`.
  - The suites, the property laws and E7's committed vectors.
  - Registration in `tests/runner/libhosts.sml`, `replLibs` and
    `exampleLibraries`.
- **Exit.** `make test-lib`, `make test-lib-hosts` and `make check-cross`
  pass.

### M3: `lib/net` core

- **Deliverables.**
  - `NetError`, `NetDeadline` and `SockOpt`.
  - `NetDriver` with `sync`, and the codec.
  - `NetConn` and `Tcp` (connect, listen, `listenAny`, accept, I/O,
    deadlines, half-close, abort).
  - `Udp` (bind, connect, `sendTo`, `recvFrom`), `UnixSocket` and
    `NetCompat`.
  - The `R1`/`R8` lint and the first conformance scenarios on `sync`.
- **Gate G1.** The TCP, UDP and Unix echo suites pass on Linux, on the
  Windows VMs (`make test-windows`, which gains the `lib/net` slice) and on
  the portability VMs.

### M4: Names

- **Deliverables.**
  - `NetSys` resolve, nameInfo, interfaces, interface index and name.
  - `NetResolver` (system, custom, static, fallback; the literal and
    `localhost` rules).
  - `NetInterface`, and `SockAddr.fromStringWith` wired to it.
  - `Tcp.connectHost` with RFC 8305.
- **Exit.** Suites pass, including the real fallback test, and the `vm`
  profile passes.

### M5: `NetStream`

- **Deliverables.** Streams, `Reader` / `Writer` with limits, `limit`,
  `copy`, `scripted`, and `toBinIO` / `toTextIO`.
- **Exit.** Suites pass, including the reader's limits and a deadline seen
  through `IO.Io`.

### M6: Poller and `NetLoop`

- **Deliverables.**
  - `NetSys.Poller` on the three backends, with the portable mode forced in
    one run of the suite.
  - The `try*` operations and poller of the sync driver.
  - `NetLoop` (timer heap, accept, `acceptEach` with back-off, connect,
    `connectHost`, read, write, datagrams, `watch`).
  - Multi-handle listeners for `listenAny`.
- **Exit.** E2 is measured, and the `vm` profile passes.

### M7: Datagrams in full

- **Deliverables.**
  - `recvmsg`/`sendmsg` with TLV control records (PKTINFO, TOS/TCLASS with
    ECN, TTL and hop limit, truncation, segment size).
  - Multicast ASM and SSM with join and leave, and broadcast.
  - Don't-fragment and PMTU.
  - `recvBatch` / `sendBatch` with `UDP_SEGMENT` / `UDP_GRO` where present,
    and loops elsewhere.
  - The `Udp` additions, and loop variants where they apply.
- **Exit.**
  - A multicast loopback test passes (Linux; on Windows where the loopback
    interface supports it, else a `rune:windows` deviation line with a note).
  - The `vm` profile passes.

### M8: `lib/net/sim` and conformance

- **Deliverables.**
  - `SimNet`: hosts, links, partitions, virtual clock, seed, trace, its
    driver, loop and resolver.
  - The full conformance suite on `sync` and `sim`.
  - Golden-trace tests for Happy Eyeballs, deadlines and loss.
- **Gate.** The same seed gives the same trace on the stack VM, the register
  VM, the JIT tiers and `-O0`/`-O2` (`make check-levels` style).

### M9: Performance

- **Deliverables.**
  - `NetBuffer` and `sendFile` (`sendfile` / `TransmitFile`, with an SML loop
    fallback).
  - Fix `F5`.
  - `perf-check` budgets for system calls (an `strace` test in the
    `library` profile) and allocation (`--count`).
  - Benchmarks under `tests/lib/net/bench.sml`.
  - **Optional (Q4):** rebase the Basis `Socket`'s `recvArr`, `sendArr` and
    `sendVec` on the in-place primitives, and creation on close-on-exec,
    keeping every `tests/basis/socket*` check.
- **Exit.** The budgets are recorded and E1/E2 are reported in this document's
  *Outcome*.

### M10: Retrofit readiness

- **Deliverables.**
  - The conformance suite marked as the gate for any default driver.
  - The `R1`-`R9` statements in `docs/lib/net`'s overview.
  - E3 and E4 run and reported, with their harnesses kept on a branch or
    under `tests/experiments/` (Q6).
  - The requirements section (E.2) added to
    [concurrent-runtime.md](../concurrent-runtime/concurrent-runtime.md).
- **Gate G3.** The owner signs off on E.1 and E.2.

### M11: Oracles and fault tier

- **Deliverables.**
  - Python peers under `bin/rune-protocol-check`.
  - The netem tier (E6) in `--profile library` and the nightly tier.
  - `lib/net` in the Windows and portability matrix.

### M12: `Icmp`

- **Deliverables.** `Icmp.echo : {to : IpAddr.t, payload, deadline} ->
  {rtt : Time.time, ttl : int option}` over `SOCK_DGRAM`/`IPPROTO_ICMP(V6)`
  (Linux, subject to `ping_group_range`, which is off on this machine) and
  `IcmpSendEcho2`/`Icmp6SendEcho2` (Windows), with RFC 1071 checksums.
- **Tests.** In a user namespace, where the range can be set.
- **Disposable.** It can be dropped without affecting anything else (Q3).

### M13: Examples, documentation and sign-off

- **Examples** (`examples/net/`, `gate = RuneOnly`, loopback only, each one a
  self-contained program):
  - `echo` (direct style) and `echo-loop` (`NetLoop`, many clients);
  - `fetch` (`connectHost`, raw bytes to stdout);
  - `udp-ping`;
  - `multicast-chat`;
  - `interfaces` (like `ip addr`);
  - `resolve` (like `getent ahosts`).
- **Wiring:**
  - Makefile: `REPL_LIBS`, `docs_lib`, `DOCS_OVERVIEW` (net, net/addr and
    net/sim beside zmtp);
  - `tests/runner/{tools,exampleprojects}.sml`;
  - the AGENTS.md Rune-only list (`lib/net`, `lib/net/sim`);
  - `docs/plans/weak-points.md:250-253` updated;
  - `make docs && make check-docs`.
- **Gate G4.** `make check` passes locally and in GitHub Actions; the `vm`
  and `library` profiles pass; *Outcome* is written.

---

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| `WSAPoll` scales O(n) and has a history of bugs | Measured (E2, E4); `SO_ERROR` on a connect deadline; true IOCP arrives with the concurrent runtime; a Windows server with thousands of connections is documented as waiting for it |
| `getaddrinfo` blocks the whole program with no deadline | Documented; the literal and `localhost` rules avoid it where possible; `NetResolver.custom` lets `lib/dns` replace it; the fiber driver offloads it (`R7`) |
| io_uring is disabled in many containers and distributions | `R9`: readiness stays supported; the fiber driver detects and falls back |
| A future concurrent collector moves large objects | The contract is `NetBuffer` + pinning by the runtime (E.2 item 3), not "large objects never move"; `stableBytes` comes from the runtime |
| A global current driver becomes racy with fibers | Objects capture their driver at creation; `using` becomes fiber-local (E.2 item 2) |
| The nested library layout (`net/addr` inside `net`) runs into a build-system edge | `lib/test/property/basis` is the precedent; the fallback is a sibling `lib/netaddr` |
| Flaky socket tests | Port 0 everywhere; no wall-clock assertions in `make check` (timing lives in `SimNet` and the netem tier); generous deadlines; `bin/rune-test run FILTER --until-fail --under-load` before merging each milestone |
| Scope creep (TLS, QUIC, HTTP) | `D16`; the hooks are specified here and the protocols are not |
| A public API too large to keep stable | M0 sign-off on the signatures; `NetDriver` is documented as an implementer's interface |

---

## Owner decisions (2026-12-13)

1. **Q1: Two libraries.** `lib/net/addr` stays portable (all six hosts),
   nested inside the Rune-only `lib/net` (`D1`).
2. **Q2: `NetLoop` now.** The completion-style event loop is built before the
   concurrent runtime (`D5`, `M6`).
3. **Q3: ICMP is in.** `M12` is no longer optional.
4. **Q4: The Basis moves onto the new primitives.** `Socket`, `INetSock`,
   `INet6Sock` and `NetHostDB` are rebased on the `net_*` primitives (in-place
   I/O, close-on-exec, `getaddrinfo`), keeping their specified behaviour, and
   the old `socket_*` primitives they no longer use are retired (`M9`).
5. **Q5: Every finding is fixed.** `F1` to `F8`, each with a test, in the
   milestone that touches its code (`F1`, `F2` in `M1`; `F3` to `F8` in
   `M9`).
6. **Q6: Findings only.** The io_uring and IOCP harnesses (`E3`, `E4`) are not
   built here. Their questions and acceptance bars go to the concurrent-runtime
   roadmap as part of the requirements section (`M10`), which does the real
   tests.
7. **Q7: The path** is `docs/plans/lib/net.md`.

---

## Outcome

Written 2026-12-14, when every milestone above was done. What was built:

- **`NetSys`** (`lib/basis/netsys{_sig,}.sml`, `seal_netsys.sml`): 41
  primitives `net_*` appended to `src/isa/prims.sml`, the `sys_net_*` calls
  on all three system layers (epoll and `poll` on POSIX, `WSAPoll`,
  `WSARecvMsg`/`WSASendMsg`, `GetAddrInfoW`, `GetAdaptersAddresses` and
  `IcmpSendEcho2` on Windows, `ENOSYS` in `sys_none.c`), and
  `RuneNetSys`, what `Socket`, its families, `NetHostDB` and `NetSys`
  share. Tests: `tests/lang/basis.netsys_{tcp,udp,unix,poller,names}`,
  and `tests/basis/netsys.sml`, a check for every member (117 checks, 8
  skipped off Linux).
- **`lib/net/addr`** (2,100 lines, seven structures), portable: its ten
  suites are in `tests/runner/libhosts.sml` for the six hosts.
- **`lib/net`** (3,600 lines): `NetError`, `NetDeadline` (with `NetClock`),
  `NetDriver` and its `sync` driver, `SockOpt`, `NetBuffer`,
  `NetResolver`, `NetInterface`, `NetStream`, `NetConn`, `Tcp`, `Udp`,
  `UnixSocket`, `NetLoop`, `NetCompat` and `Icmp`. Suites
  `tests/lib/net/{tcp,udp,loop,names,conformance}.sml` (the R1 and R8
  lint is in `names.sml`), Python's peer (`lib/net/@interop`), and the
  tier `lib-net` of `--profile library` and the nightly run: the
  namespace's tests (`tests/lib/net/netns/`) and the system calls of E1.
- **`lib/net/sim`** (1,500 lines, `SimNet`): its suite, the simulated half
  of the conformance suite, and the example `examples/net/simulated_network`,
  whose run is the same at `-O0` and `-O2`, on both VMs and under the JIT's
  second tier (`lib/net/sim/@determinism`, M8's gate), and on Windows.
- **The Basis rebased** (Q4): `Socket`, `INetSock`, `UnixSock`,
  `INet6Sock` and `NetHostDB` are written on the `net_*` primitives; the
  addresses of the families are built and taken apart in SML. The old
  primitives `socket_*` and `netdb_host_*` are no longer used by the Basis
  but stay in the table (its numbers are positions) and in the VM, since
  the `xc2` shims (`tests/basis/xc2/*/`) make the hosts' primitives of
  them. `NetProtDB` and `NetServDB` keep theirs.
- **The findings**, each with its test: F1 and F2
  (`tests/lang/basis.os.io_poll_waits`; Windows' `sys_poll` waits in
  slices of 50 ms where the interrupt is caught, and in waits of at most
  about eleven days), F3 (`basis.socket_cloexec`), F4
  (`basis.posix_socket_epipe`), F5 (`RuneByteArraySliceFn`: `vector`,
  `copy` and `copyVec` of `Word8ArraySlice` and `CharArraySlice` are one
  primitive each; `tests/perf/net_echo`), F6 (a hundred addresses of a name
  in the namespace's tests), F7 (the databases answer in malloc'd buffers,
  with glibc's reentrant lookups of protocols and services), F8
  (`basis.inetsock_nodelay`).

**Measurements** (this WSL2 machine; indicative, as the roadmap says):

- **E1.** A send or a receive of ready data is one system call, by
  `NetSys` and by the rebased `Socket` alike: `strace -c` counts 4,000
  `sendto` and 4,000 `recvfrom` for 1,000 round trips each way, and no
  `fcntl` or `poll` (the job `lib-net/syscalls`). A round trip allocates
  nothing: `runevm --count` of `tests/perf/net_echo.sml` grows by less
  than a byte per call, and some 40 instructions per call (161,780 for
  8,000 calls with the slices' share). The budget is
  `tests/perf/net_echo.budget` (and `stack/`).
- **E2.** A round of one byte written, waited for and read, with idle
  sockets beside (`tests/lib/net/bench/readiness.sml`, by hand):

  | idle sockets | epoll | poll | WSAPoll (Windows 11) |
  |---:|---:|---:|---:|
  | 10 | 2.8 µs | 4.0 µs | 9.5 µs |
  | 100 | 2.8 µs | 16.5 µs | 37 µs |
  | 1,000 | 2.7 µs | 203 µs | 779 µs |
  | 10,000 | 2.7 µs | 4,429 µs | 49,259 µs |

  epoll is flat; `poll` and `WSAPoll` are O(n), as documented in
  `NetSys.Poller`. `NetLoop` changes a socket's interest only when a queue
  empties or fills.
- **E3, E4.** Not run (Q6); handed to the concurrent runtime with what this
  work found (concurrent-runtime.md, *Requirements from the networking
  library*).
- **E5.** The suites that move bytes in place pass under the stress
  collector, the checked heap and the sanitizers (the `vm` profile below).
- **E6.** With IPv6 lost and IPv4 delayed 100 ms each way, `Tcp.connectHost`
  connected in 450-451 ms five times out of five (the attempt delay, 250
  ms, and a round trip of 200 ms), and `NetLoop.connectHost` the same; a
  read deadline of 50 ms fired after 50.14 ms. Under 30 % loss a stream of
  256 KiB arrived whole.
- **E7.** `lib/net/addr`'s vectors (`tests/lib/net/addr/vectors.txt`,
  made by `gen_vectors.py` from Python 3.12.3's `ipaddress` and the C
  library's `inet_pton` and `inet_ntop`) are committed, so no run needs
  Python. Classification is the IANA registries' (`registry.sml`), not
  Python's, whose `is_private` and `is_global` changed in its 2024
  releases.

**Verification** (2026-12-14, rebased onto `master` at `1b77dcf409`):

- `make check` (the milestone level): 12,723 of 12,727 passed and 3 skipped
  (the optional external corpora and pinned GMP); the sole failure was
  `runner/host-adapter`'s count of `LibHosts.tests` (54 -> 64 after adding
  the 10 `net.addr.*` suites), which was updated in
  `tests/runner/hostchecks.sml` and re-verified alongside `runner/*`,
  `expectations/*`, `make/check-isa`, `make/check-codecs`, `make
  check-docs` and the full `lib/net*` / `lib-net/*` / `net_echo` /
  Basis-networking selection (114 of 114 pass).
- The `vm` profile: `make test-windows` (the four VMs, the Windows text
  harness and the protocol checks pass; in the Basis matrix `posix_process`
  takes 227 s against a limit of 120, as each emulated fork costs some 5 s
  on this machine today, with `master`'s VM as with this one; the
  `Shm.load32` read-only view fix had also landed on `master` in
  `b8b6aef068`), `make test-portability` (with four `EMULATED` lines:
  qemu's user mode passes on neither `IP_MULTICAST_IF` with a `struct
  ip_mreqn` nor `IP_MTU`), and every suite of `lib/net`, the conformance
  suite and the namespace's tests on the sanitizer VMs, clean.
- `make matrix-quick`: the `xc1` lines about addresses that rested on the
  old primitives were removed, since the addresses are SML now;
  `xc1:smlnj32`'s sixty stale lines are the starting commit's too.
  `lib-hosts/*/net.addr.*`: sixty runs, all pass.

**Deviations from the plan:**

- `NetLoop` has no "strict" mode: a function of the loop that waits in
  direct style stops the loop while it waits, as in libuv. `NET_LOOP` says
  so, and `SimNet` raises `Stuck` where such a wait could never end.
- `NetLoop.runOnce` was added (one step, for a program or a simulation that
  runs the loop among other things), and `SimNet.resolver` and
  `SimNet.Stuck`.
- A deadline that has passed fails an operation before it is tried, even
  where it would not have waited (R4, as Go's deadlines do): in the sync
  driver and in `NetLoop`, and the conformance suite holds both drivers to
  it.
- The system's resolver asks for the families the machine has
  (`AI_ADDRCONFIG`) and asks again for all of them where that leaves none:
  glibc counts no loopback address, so a container or a namespace with only
  its loopback interface found no name at all.
- On Windows: `sendFile` is `ENOSYS` and `NetConn.sendFile` reads and
  writes; a datagram's traffic class and GSO segments cannot be sent with
  it (`ENOPROTOOPT`); the poller watches sockets only, so `NetLoop.watch` of
  a pipe or a console is refused; `SO_REUSEADDR` is remembered, and
  `SockOpt.exclusiveAddress` is its own option. A refused connection on the
  loopback interface takes about two seconds there.
- `UDP_SEGMENT` and `UDP_GRO` were not compiled in until the checks of every
  option found it: the POSIX layer now includes `<netinet/udp.h>` and names
  them where an older header does not.
- The conformance suite is `tests/lib/net/conformance.sml`, a functor over a
  description of a driver run four ways (sync over 127.0.0.1 and ::1, sim
  over IPv4 and IPv6); its scenario "close wakes a pending read" is skipped
  on the sync driver, which has one thread of control.
- `UnixSock.toAddr` of a path that begins with a NUL is a name of Linux's
  abstract space (it was an unnamed address before).
- The examples are three, not seven: `examples/net/echo_server` (a `NetLoop`
  server and forty clients), `http_exchange` (direct style, readers and
  writers, `connectHost` over `localhost`) and `simulated_network`. What the
  others would show is in the suites.
- The namespace's tests and the strace job are not in `make check`: GitHub's
  Ubuntu 24.04 runners forbid unprivileged user namespaces, and strace is
  not a build requirement. They are the tier `lib-net`, in `--profile
  library` and the nightly run, and need the capabilities `netns` and
  `strace`.
