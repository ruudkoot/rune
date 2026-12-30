# signature LOCK

[Locks and lines of waiting fibers](../README.md) &rsaquo; Concurrency &rsaquo; **LOCK**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/concurrent/lock/lock\_sig.sml](../../../../../lib/concurrent/lock/lock_sig.sml) |

## Synopsis

```sml
signature LOCK
structure Lock :> LOCK  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lock`](../str/Lock.md) | Lock: a word that is true while the lock is held, by an exchange and a store. | [lib/concurrent/lock/lock.sml](../../../../../lib/concurrent/lock/lock.sml) |

A lock of a few instructions, for who writes a structure that fibers share.

What two fibers use at once and is more than one word is guarded by a
lock, held while the words are read and written and never while its holder
waits. A program that locks for longer, or waits for something while it
does, takes a [`Mutex`](../../sync/str/Mutex.md) (`concurrent/sync`).

An exception must not leave the lock taken, and the fiber that catches the
user's interrupt may have it raised at any call. So the interrupt is masked
first and the mask given back last, as it was: [`mask`](#val-mask), [`acquire`](#val-acquire), what is
to be done, [`release`](#val-release), [`unmask`](#val-unmask). One mask serves a whole operation, however
many locks that takes.

```sml
fun next (lock, count) =
  let
    val was = mask ()
    val () = acquire (lock, was)
    val n = !count
  in count := n + 1; release lock; unmask was; n end
```

Nothing under the mask may raise an exception of its own, and so nothing
there calls a function of the program or makes an array as large as the
program asks: [`Size`](../../../basis/sig/GENERAL.md#exn-size) would leave the lock held.

In a function that foreign code has called back, no other fiber of its worker
runs until it returns, so one that lost its turn with the lock cannot let it
go. [`acquire`](#val-acquire) raises [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) there, and has given the mask back: at once with one
worker, and with several ([`Fiber.workers`](../../../basis/sig/FIBER.md#val-workers)), where whoever has the lock may go on
at another, after it has looked for up to 200 milliseconds.

## Interface

<pre>
signature LOCK =
sig
  type <a href="#type-lock">lock</a>
  val <a href="#val-new">new</a> : unit -&gt; lock
  val <a href="#val-mask">mask</a> : unit -&gt; bool
  val <a href="#val-unmask">unmask</a> : bool -&gt; unit
  val <a href="#val-acquire">acquire</a> : lock * bool -&gt; unit
  val <a href="#val-tryacquire">tryAcquire</a> : lock -&gt; bool
  val <a href="#val-release">release</a> : lock -&gt; unit
end
</pre>

### <a name="type-lock"></a>`lock`

```sml
type lock
```

A lock, held or free.

### <a name="val-new"></a>`new`

```sml
val new : unit -> lock
```

`new ()` is a lock that nobody holds.

### <a name="val-mask"></a>`mask`

```sml
val mask : unit -> bool
```

`mask ()` puts off what may interrupt the calling fiber, and is whether
that was put off already, for [`unmask`](#val-unmask).

A handler that has something to give back masks first, as `handle e => (ignore (mask ()); ...)`. Compiled at `-O1`, which is the default, or
above, nothing comes before the mask. At `-O0` this is a call like any
other, and an exception raised there leaves the handler with nothing done:
an interrupt, in the fiber that catches the user's; and in any fiber an
alarm that it set, a limit that the program catches, and an interrupt where
it waits for the reader of what it printed.

**Example** `let val was = mask () val again = mask () in unmask again; unmask was; (was, again) end = (false, true)`

### <a name="val-unmask"></a>`unmask`

```sml
val unmask : bool -> unit
```

`unmask was` makes the mask what `mask ()` said it was.

**Raises** [`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt) where an interrupt of the program's user waited
for it, and the exception of a limit that the program catches where that
did.

### <a name="val-acquire"></a>`acquire`

```sml
val acquire : lock * bool -> unit
```

`acquire (l, was)` takes `l`, once nobody else holds it.

Where another fiber does, it has lost its turn within its few
instructions, or is at them on another worker: the caller gives its own turn
away until the lock is free.
The caller has masked the interrupt, and `was` is what `mask ()` gave. A
fiber that holds `l` and takes it again waits for itself for good.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) where another fiber has `l` and the caller is in a function
that foreign code has called back; with several workers, where it has it for
200 milliseconds more. The mask is then `was` again. A caller
that holds other locks lets them go.

### <a name="val-tryacquire"></a>`tryAcquire`

```sml
val tryAcquire : lock -> bool
```

`tryAcquire l` takes `l` where nobody holds it, and is whether it did. The
caller has masked the interrupt.

**Example** `let val l = new () val was = mask () val a = tryAcquire l val b = tryAcquire l in release l; unmask was; (a, b) end = (true, false)`

### <a name="val-release"></a>`release`

```sml
val release : lock -> unit
```

`release l` lets `l`, which the caller holds, go. What the holder wrote is
there for the next one.

**Example** `let val l = new () val was = mask () in acquire (l, was); release l; acquire (l, was); release l; unmask was; true end`

## See also

[`LINE`](../sig/LINE.md), `FIBER`, `ATOMIC`

---

<sub>Generated by runedoc from lib/concurrent/lock/lock\_sig.sml; do not edit.</sub>
