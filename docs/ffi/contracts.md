# Runeffi implementation contracts

The delivered public surface is [WIN32](../../lib/ffi/win32/common/win32_sig.sml)
with [shared types](../../lib/ffi/win32/common/types_sig.sml). Native and
portable implementations share one sealed logical type module and the same
behavioral contract suite. The earlier [M0 SML contracts](../../ffi/contracts/)
remain design/type-sharing fixtures; their `Win32SharedContract` checks the
original type equations during elaboration.
Raw pointers never serve as portable window or paint identities.

## Win32 observations

A class must be registered before creation. `WM_NCCREATE` and `WM_CREATE`
run synchronously before `createWindowEx` returns. The logical window and
its callback registration must already exist when either message arrives.
A failing `WM_NCCREATE` callback returns zero; a failing `WM_CREATE` returns
minus one. Other callback exceptions return zero, preserve the first
exception as a GC root, and rethrow it only after C returns and cleanup
finishes. Subsequent callbacks in the same failed activation return the
message-specific failure value without executing SML. `Default` invokes
the platform default procedure; it is distinct from an explicit zero.

`sendMessage` dispatches synchronously and permits nested sends on the
owning UI thread. Posting enqueues a message; it does not invoke the
procedure immediately. Paint invalidations may coalesce. `withPaint`
brackets `BeginPaint`/`EndPaint` on normal and exceptional returns. A paint
identity cannot be used after its lease ends. An owned pen/brush cannot be
deleted while selected; restore the object returned by `selectObject`
first. Stock objects and module handles are borrowed and cannot be freed.

`WM_CLOSE` defaults to destruction. Destruction delivers `WM_DESTROY`
followed by `WM_NCDESTROY`, unregisters retained callback state after native
destruction, cancels timers, and invalidates the logical handle. Repeated
destruction and all stale resource uses raise a deterministic error.
`getMessage` distinguishes error, quit status and a message. Timers use a
null native timer callback and deliver `Timer` through the window procedure.
`Char` preserves individual UTF-16 units. Drawing tests compare operations
and observable results; OS scheduling and rasterization may differ.

Queued messages are explicit copied resources. Dispatch consumes a copy on
every returning path; `discardMessage` releases a copy that will not be
dispatched, including lookahead snapshots from PeekMessage. Translating,
dispatching or discarding a consumed copy raises a stale-resource error.
Provider shutdown also releases undispatched copies. Native MSG storage
stays outside portable images. The discard operation extends the original
prototype signature so long-lived lookahead loops can release every copy.

The SDL and mock subsets support resizable top-level windows, solid pens
and brushes, basic lines/rectangles and fixed ASCII text. They reject
unsupported native flags and drawing modes explicitly. No backend invents
foreign pointer payloads. Native titles preserve WTF-8/lone surrogates;
SDL titles accept Unicode scalar UTF-8 and reject lone surrogates.

## Runtime ownership and delivery gates

The roadmap's [runtime contracts](../plans/runeffi.md#runtime-contracts)
remain authoritative. Descriptors are serializable; native sessions,
allocations, prepared calls and closures are process-local registry
resources with ownership, liveness and dependency checks. Process-wide
monotonic identities and the saved image floor prevent stale identity reuse. Explicit
release diagnoses double release. Images/fork/restore and REPL mutation
reject live-resource/activation conflicts before changing state.

Ordinary buffers copy through call arenas. Retained storage is separately
owned. Annotated overlapping views share one allocation; shared mutation
during callbacks requires foreign-backed memory. Capture native errors
before conversion/cleanup. No SML exception unwinds through C. Callback
entry requires an active foreign delimiter on the owning VM thread;
foreign-thread attachment is outside this delivery. Suspended engine
frames remain rooted and JIT code replacement is frozen until return.
A callback runs on the fiber that made the call, and its C frames are the
worker's: `fiber_yield` in it, and a `fiber_wait_park` that would wait, raise
the exception they are given for it, while a spawn, an unpark and a park whose
value is there do what they do anywhere ([runtime.md](../runtime.md),
*Fibers*; `tests/ffi/callback-fibers.sml`). A sleep in it, a read or any
other primitive that waits, waits in place, the other fibers with it.

An ordinary call runs in line: no other fiber runs until it returns, however
long that is, since the runtime cannot know whether it enters a callback,
which is the caller's thread's to run. In a program of several workers
([runtime.md](../runtime.md), *Workers*) it holds up its own worker, and
whoever wants to call foreign code too: calls in line are made one at a time,
whatever library they are of, for a library need not bear two threads at
once. A program that wants several at once declares them blocking, each of
which has a helper's thread. A call that waits and is not declared so leaves
its processor idle for as long as it waits, and so do the calls that wait for it to
end; the other workers go on with the fibers of theirs, some 20 ms after it
began. For that the runtime may send the calling thread the signal `SIGURG`, whose
handler lets a call go on that it interrupted where the system can do so
(`SA_RESTART`): one that never goes on, as `poll`, `select`, `nanosleep`, `usleep`
and a wait with a time limit, returns early with `EINTR`, once it has lasted that long. A program that has set
`SIGURG` for itself gets none ([runtime.md](../runtime.md), *The watchdog*). A call that is known to wait and to
enter none is declared so, `RuneForeign.blocking call`: in a program with
several fibers a helper's thread makes it while its fiber waits and the
others run, and in any other it runs in line. Its argument leases and its
result are an ordinary call's, taken and made on the owning thread before and
after; so are its captured errors, read on the thread that made it before
that does anything else, and its fiber's rounding mode, which the helper has
for the call's time. As many as 256 of them are made at once, together with the
program's commands, opens of pipes and locks; the next waits for the end of
one of those, so a program whose 256 calls all wait for what the next is to do
stands still. Where the system gives no thread for one while every helper is
in such a call, `invoke` raises `Error` with `ENOMEM`, and nothing was called.
The helper's thread holds back every signal while it makes one, `SIGRTMAX - 2`
too, which the runtime sends to a helper to end a call of its own
([runtime.md](../runtime.md), *Helpers*) and never for a call of foreign
code's. It is no activation: a callback entered from it gives the callback's
failure value and is counted as rejected, by `WrongThread` from a helper and
by `NoActivation` in line, so that a wrong declaration does the same
everywhere. A fiber that is bound to a thread (`Fiber.bound`;
[runtime.md](../runtime.md), *A fiber of one thread*) makes it there itself,
since a library that asks for that thread asks for it here too: beside the
calls of other workers, or, with one worker, in line. A callback entered from
it is rejected as well. A call that has begun cannot be stopped: an interrupt
waits for its end, and a program that ends does not
(`tests/ffi/blocking.sml`).

These are required behaviors, not claims that the runtime implements them
at M0. The inventory's unresolved entries, milestone states and dated
evidence distinguish contracts from completed work.
