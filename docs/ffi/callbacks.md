# Foreign callbacks and VM lifecycle

`RuneForeign.callback` makes a generic scalar libffi closure. Its resource
retains a GC handle to a trusted SML wrapper, including the user closure and
its environment. The caller unregisters retained native callbacks before
explicitly releasing the resource. An active callback or a callback passed
to a suspended native call cannot be released.

The context belongs to its creating OS thread; in a program of several workers
([runtime.md](../runtime.md), *Workers*) to the thread of the worker that calls
foreign code, for the whole of the call, its callbacks included: no other
worker calls meanwhile, and one that wants to waits until the call has
returned. Closure entry compares a
thread-local identity before reading the VM or mutable resource registry.
Another thread, or entry outside a native call belonging to the context,
returns the annotated native failure value without executing SML. Failure
selection supports an integral argument index and a table of raw values:
Win32 `WM_NCCREATE` can return zero, `WM_CREATE` minus one, and all other
messages the annotated default. Failed thread entry does not raise an SML
exception on a different thread.

`RuneForeign.callbackStatus {callback, reset}` lets the owner observe rejected
entries without executing SML on the offending thread. A single atomic word
retains the first reason and a count saturating at 2^56-1. Reset atomically
returns and clears that snapshot; entries racing with reset appear in one
snapshot or the next. Reasons distinguish a wrong thread, no active owning
call, disabled entry and failure to enter the bounded interpreter. User
exceptions and activation-scoped suppression are not rejected entries.
Queries leave captured native results/errors and saved SML exceptions intact.
Wrong-thread native queries reject without touching VM or registry state.

## A bounded callback delimiter

The register driver remains nonrecursive: no engine calls `vm_loop`, another
driver, the JIT compiler, or native entry. A foreign callback is an explicit
bounded interpreter scope. It pushes a frame above the parked caller,
runs the ordinary interpreter with no JIT program, and stops at that frame's
`RET` before it touches the parked caller's return word. A maximum of 64
nested callback scopes bounds growth of the C stack. Interpreted calls and
tail calls inside the scope retain their ordinary semantics. Nested foreign
calls may synchronously open another callback scope.

This is the narrowly defined exception to the former prohibition on any
bytecode execution from a native helper. It does not permit unrestricted
driver reentry. The register callback interpreter cannot tier up, perform
OSR, invalidate code, rebuild a JIT program, or change executable pages.
A callback of a native program (`rune --native`) runs in that interpreter
too, on the bytecode the image or the executable carries beside its code; it
never enters native code. In debug mode ([runtime.md](../runtime.md), *The
debugger*) the callback runs in the debug loop instead, so that a breakpoint,
a step or a raise stops in it; where debug mode begins or ends while it runs,
the one loop takes over from the other inside the scope. Unit loading and
changes to debugger mode are rejected before
state changes while a callback scope is active. Save, restore and fork
already reject live foreign resources before changing state. User interrupts
are deferred until native control returns: `Runtime.maskInterrupt` is on when
a callback starts, and says again what it said before the callback once the
callback has returned, whatever the callback set it to. A force that waits in
a callback for a suspension that another fiber evaluates gives up with `Loop`
once an interrupt is held back so ([runtime.md](../runtime.md), Suspensions).

The parked frames remain on the VM value stack. Each callback scope saves
the suspended native frame's precise live mask by stable frame identity.
Full and minor collection consult those masks while scanning waiting frames.
Callback execution clears the running-frame native mask and restores native
frame addresses from indices after any value-stack or frame-array relocation.
No unrooted SML pointer remains in C across collection.

## Exceptions and resources

The trusted SML wrapper catches an escaping user exception and returns the
selected native failure value. Each native call has its own activation and pending exception, rooted in
SML. Once a callback fails, subsequent callbacks in that activation return
their message-specific native failure value without entering SML. Nested
activations retain independent pending exceptions.
`invoke`, `dispose` and `consumeHandle` re-raise it only after native control
has returned, native errors have been captured, and native lease cleanup has
finished. Nested invocations move that same exception through enclosing
callback wrappers without unwinding a C frame. `invokeDeferred` exposes the
raw result and an optional `callbackException` before propagation. Generated
ownership adapters use it to destroy an owned result even when native code
returns a non-null pointer after a callback failed. Ordinary `invoke` can
release an unexposed registry identity but cannot infer its native
deallocator. Later invocations do not inherit a consumed saved exception.

Native callback pointer arguments have temporary registry identities. They
may be used during the callback and expire on return. A native closure's
result is converted before temporary argument identities are retired.

A callback is also a function `prepare` takes, called by its own signature
alone; so is the pointer native code returns for it. Such a call is a native
call like any other: the callback runs inside it, in its bounded scope, and
its exceptions come back through the trusted wrapper as above.

The VM itself never lets an exception leave a callback's scope. Every
handler below the delimiter belongs to frames parked under native code, so
`vm_raise` refuses to take one: an exception that a closure rooted by
`foreign_callback` lets escape, with no trusted wrapper to keep it, ends the
program as an uncaught exception does, its message saying "in a foreign
callback" (`tests/ffi/escape.sml`). The wrappers, RuneForeign's and rhc's
trampoline, keep every exception, so this is a guard for a wrapper that
forgets, not a way to deliver one (the haskell2010 roadmap's D31, G09).

`aliasHandle` adopts an opaque pointer into a canonical handle identity that
retains its native library. Creation-time window callbacks may therefore
adopt a window before its creation call returns; adopting the returned
pointer finds the same public identity. Handles cannot be read, written or
viewed as memory.

`consumeHandle` permits destruction of an opaque handle while an outer
native caller is suspended using it. Native uses remain available to nested
destruction callbacks; recursive destruction rejects. Native success retires
every native pointer alias at that address. Suspended leases keep internal
bookkeeping alive until they return, without making the identity publicly
live. Native failure preserves the handle. Rune-owned memory and ordinary
native memory keep the stricter `dispose` guards for active uses and views.

Callback unregistration is a foreign API obligation: calling executable
closure storage after it has been released is invalid native behavior.
Foreign-thread callbacks, audio callbacks, and arbitrary asynchronous SML
entry remain outside the delivery contract.

## Shutdown and registrations

Orderly VM shutdown rejects an active native call, resource lease or callback
entry before unloading anything or releasing VM roots. Callback entry gates
are atomic, including the guard read by unsupported foreign threads. Shutdown
then disables SML entry and closes every provider library while callback
thunks and retained foreign memory are still valid. A provider destructor
may call a registered thunk during unload; it receives the argument-specific
failure value without executing SML. Native unload failure leaves a closing
context: new native operations reject, callback status remains observable,
and orderly destruction may be retried.

An unreleased registration cannot be proved dead merely by closing a library:
system libraries may remain loaded, another owner may retain the library, or
the foreign API may have retained an independent callback pointer. Shutdown
therefore quarantines those disabled executable thunks and their immutable
signature/failure tables until process termination. It releases their VM
closure handles and removes all references to the VM and resource registry.
Late entries, including entries on foreign threads after VM destruction, use
only the immutable failure table and their own atomic rejection counter.
This bounded-per-registration quarantine
is a fallback for missing unregistration, not permission to retain an SML
closure indefinitely. Explicitly unregistering and releasing a callback frees
its thunk normally and creates no quarantine entry. A client must stop native
producers before explicit release, as the foreign API's unregistration
contract requires.

Process exit from inside a callback cannot orderly destroy its suspended
native callers. The terminal exit path disables further SML entries and
preserves their VM roots and foreign arenas through native exit handlers;
process termination reclaims them. It does not return to a partly freed VM.
This terminal path is distinct from reusable orderly VM destruction.

Images contain no live native resources. An expired callback argument or
view may nevertheless have escaped into an SML value whose cached liveness
cell has not been checked. Image version 15 records the process-wide next
unused foreign identity as a scalar high-water mark. A successful restore
advances the current allocator to at least that mark before any foreign
allocation; it never reuses an identity held by a stale wrapper in the saved
heap. This also covers expired aliases and emulated fork. Zero is malformed;
the maximum mark represents exhausted identity space, and new allocation
then rejects instead of wrapping. Failed image validation does not advance
the allocator. Older images must be recreated.
