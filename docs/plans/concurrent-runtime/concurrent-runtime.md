- this is a draft roadmap to add a concurrent runtime to rune
  - review this roadmap critically, carefully and object where you disagree
- this is a large roadmap and contains several key deliveries
  - concurrency/threading support added to the runtime
  - asynchronous io support added to the runtime
  - a concurrent garbage collector in the runtime
  - the bytecode and/or intermediate representations updated to expose the runtime features
  - higher-level concurrency libraries added and examples programs created to demonstrate them
- we are only targeting modern operating systems and hardware for this runtime:
  - linux with io_uring and windows 11
  - intel core 2 and amd zen
  - older operating systems and cpus can stay on the current non-concurrent runtime
  - you decide what the right architecture and code layout/sharing should be to support both the concurrent and current/non-concurrent runtimes
- for the runtime concurrency model i want lightweight green threads scheduled by the runtime on one os thread per core/hyperthread
  - please take care of numa and the memory hierarchy. modern systems are complex: multiple sockets with different latencies between them. memory connected to sockets can have different latency from each socket. cpu have different levels of groupings between the cores in them with different access times to each other's caches (l3/l2/l1) and differing amount of sharing between each cache level and core grouping. cpus can have hyperthreads that share execution resources and contend between them but may have very low latency betweeen the hyperthreads on one core.
  - we want to support systems with very high core counts (512 or up) which still scaling down to single core systems.
- the runtime primitives exposed may only need to be very simple (e.g. some atomic primitives like compare-and-exchange and create/destroy/schedule fiber).
  - various kinds of higher level concurrency libraries supporting different concurrency models can and should then be build on the small set of primitives in sml97. though there should be little to no performance loss when doing so.
- we want a concurrent/parallel garbage collector
  - we may consider two garabage collectors like we did for the current run-time if the a single one cannot be optimal for both low/no-pause and high-throughput simultaneously
  - some ideas on a 3rd generation collector are left at /home/ruud/rune/docs/plans/garbage-collector-v3.md (though they are just that - ideas and not a roadmap draft like this document)
  - carefully consider how many nurseries we need (one per hyperthread, one per core, shared accross cores?) and how many heaps or even level of heaps (one for the whole vm, one per numa node, one per core group if not all cores on the cpu are equally connected to each other?)
- the runtime should have and asynchronous io system for disk and network io that works both with with the windows nt and linux io_uring async io
- at the library level this can be exposed through an extension in the basis library.
  - the current sml97 library is for demonstration purposes only - we want to demonstrate what the runtime is capable of and that we an support all reasonable concurrency models, but building the final higher-level concurrency libraries will be done in a follow-up roadmap
- please do a thorough literature review and review existing runtime implementation. of particular interest may be:
  - ghc
  - ocaml 5
  - rust tokio
  - libuv
  - some implementation available under /home/ruud/reference
- everything in this roadmap should be based on prototypes, simulations and benchmarks not speculation
  - the wsl2 machine we are running on is virtualized and does not pin vCPUs to physical cores. be careful if you benchmark there. the windows host you can access from wsl2 may be more suitable
## Requirements from the networking library (docs/plans/lib/net.md, E.2)

`lib/net` is written so that asynchronous I/O reaches it through one seam,
`NetDriver.t` (lib/net/driver_sig.sml): a record of operations -- socket,
connect, accept, recv, send with gather, recvMsg/sendMsg, shutdown, close,
sendFile, resolve, a poller -- each with a deadline, and forms that never
wait (`try*`) for `NetLoop`. Today's driver, `NetDriver.sync`, makes each
operation and waits on the one socket where it would block; a fiber driver
will submit the operation and park the fiber instead. Rules R1 to R9 of the
roadmap (lib/net/README.md) keep the seam the only change, and
`tests/lib/net/conformance.sml` is the gate a driver passes before it is a
default. Of the runtime, the library asks:

1. **Submit and await** an operation of that vocabulary (the roadmap's E.1
   maps each to io_uring and IOCP) on a `NetSys` handle, with a linked
   deadline and cancellation, from SML through a Basis extension. The
   completion of a cancellation must be awaitable: when an operation
   returns or raises, nothing holds its buffer (R3).
2. **Park and unpark a fiber**; know whether the caller runs on one; keep
   fiber-local storage, which `NetDriver.using` and `SimNet` become.
3. **Pin a byte array** for an operation's lifetime (a copy only below
   `NetSys.stableBytes`), and **register long-lived buffers** (`NetBuffer`
   pools) as io_uring's fixed and provided buffers.
4. **A blocking pool** for what cannot be asynchronous everywhere:
   getaddrinfo, getifaddrs, a disk-bound sendfile (R7, marked in the
   driver's record).
5. **Atomic compare-and-exchange** on a cell: a connection's closed state,
   which `close` sets while operations of both directions may wait (R4).
6. **Reentrant system calls.** The `sys_net_*` calls already keep no static
   buffer and no global errno (R5); the databases of hosts, protocols and
   services answer in malloc'd buffers (F7). `sys_getpw`, `sys_getgr` and
   the retired socket calls of the Basis (`sys_last_addr`) still use static
   buffers, and are the runtime's to fix before it calls them from several
   threads.
7. **`SO_REUSEPORT` listeners per scheduler** on Linux, so that accepting
   scales across cores without a shared queue.
8. **A readiness fallback** where io_uring is unavailable or turned off
   (`kernel.io_uring_disabled`, container seccomp profiles): the driver over
   epoll, `poll` and `WSAPoll` stays supported (R9).

**Handed over (owner's decision Q6, 2026-12-13).** The roadmap's experiments
E3 (the vocabulary and the buffer contract on io_uring: LINK_TIMEOUT
against completion races, multishot recv with a provided-buffer ring) and
E4 (the same with overlapped `WSARecv`/`WSASend`, `GetQueuedCompletionStatusEx`
and `CancelIoEx` on Windows 11) were not run by the networking roadmap; they
are this roadmap's, as part of its asynchronous I/O. What the networking
work found that bears on them:

- The sync driver reads `SO_ERROR` after a connect's wait whatever the
  poll reported (`sys_net_connect_result`): `WSAPoll` did not report a
  failed non-blocking connect at all before Windows 10 version 2004. A
  completion port reports it in the completion's status instead. A refused
  connection on Windows' loopback interface takes about two seconds (the
  SYN is sent again before the refusal counts), where Linux refuses at once.
- Windows sockets have no `MSG_DONTWAIT`: the Windows layer switches a
  blocking socket to non-blocking around a call that asks not to wait.
  Sockets made by `NetSys` are non-blocking from birth, as an overlapped
  socket attached to a port would be.
- Windows has no `SO_REUSEADDR` in POSIX's sense; the layer remembers it and
  offers `SO_EXCLUSIVEADDRUSE` separately, which matters for listeners per
  scheduler.
- A deadline that has passed fails an operation before it is tried, even
  where it would not have waited (R4, in `NetDriver.sync` and `NetLoop`), so
  that setting a deadline in the past is how a program stops the operations
  of a direction. A fiber driver must keep that: cancel what is submitted
  and refuse what is not.
- The conformance suite's scenarios that need a second thread of control --
  a close that wakes a pending read -- are skipped on the sync driver with
  their reason, and are the first to run for real on a fiber driver.
