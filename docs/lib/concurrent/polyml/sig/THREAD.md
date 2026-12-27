# signature THREAD

[Poly/ML's threads](../README.md) &rsaquo; Concurrency &rsaquo; **THREAD**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/concurrent/polyml/thread\_sig.sml](../../../../../lib/concurrent/polyml/thread_sig.sml) |

## Synopsis

```sml
signature THREAD
structure Thread :> THREAD  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Thread`](../str/Thread.md) | Thread: Poly/ML's threads, each a fiber with what Poly/ML has of it. | [lib/concurrent/polyml/thread.sml](../../../../../lib/concurrent/polyml/thread.sml) |

Poly/ML's threads, mutexes and condition variables, for programs that were
written with them.

A thread is a fiber, with what Poly/ML's have beside it: attributes, among
them what an interrupt does, and a store of its own. An exception that a
thread does not handle ends that thread alone. What a program is to have
that is new is better written with [`Task`](../../task/str/Task.md), [`Scope`](../../scope/str/Scope.md), [`Mutex`](#str-mutex) and [`Channel`](../../channel/str/Channel.md).

> **Deviation** `THREAD/no-asynchronous-interrupts`. An interrupt is raised where
> its thread waits, or next comes to wait, and nowhere else, whatever the
> interrupt state: `InterruptAsynch` and `InterruptAsynchOnce` are remembered,
> and do what `InterruptSynch` does. A thread that computes hears of one where
> it calls `testInterrupt`. The thread that catches the user's interrupt
> ([`Runtime.catchInterrupt`](../../../basis/sig/RUNTIME.md#val-catchinterrupt)) is the one that has interrupts raised while it
> computes.

> **Deviation** `THREAD/no-kill`. There is no `kill`: a thread that is ended
> anywhere leaves what it holds locked and what it changes half changed.

In a function that foreign code has called back what waits raises [`Fail`](../../../basis/sig/GENERAL.md#exn-fail), since
no other thread runs until it returns.

## Interface

<pre>
signature THREAD =
sig
  exception <a href="#exn-thread">Thread</a> of string
  structure <a href="#str-thread">Thread</a> :
  sig
    eqtype <a href="#type-thread.thread">thread</a>
    datatype <a href="#type-thread.threadattribute">threadAttribute</a> =
        <a href="#con-thread.enablebroadcastinterrupt">EnableBroadcastInterrupt</a> of bool
      | <a href="#con-thread.interruptstate">InterruptState</a> of interruptState
      | <a href="#con-thread.maximummlstack">MaximumMLStack</a> of int option
    and <a href="#type-thread.interruptstate">interruptState</a> = <a href="#con-thread.interruptdefer">InterruptDefer</a> | <a href="#con-thread.interruptsynch">InterruptSynch</a> | <a href="#con-thread.interruptasynch">InterruptAsynch</a> | <a href="#con-thread.interruptasynchonce">InterruptAsynchOnce</a>
    val <a href="#val-thread.fork">fork</a> : (unit -&gt; unit) * threadAttribute list -&gt; thread
    val <a href="#val-thread.exit">exit</a> : unit -&gt; unit
    val <a href="#val-thread.isactive">isActive</a> : thread -&gt; bool
    val <a href="#val-thread.equal">equal</a> : thread * thread -&gt; bool
    val <a href="#val-thread.self">self</a> : unit -&gt; thread
    exception <a href="#exn-thread.interrupt">Interrupt</a>
    val <a href="#val-thread.interrupt">interrupt</a> : thread -&gt; unit
    val <a href="#val-thread.broadcastinterrupt">broadcastInterrupt</a> : unit -&gt; unit
    val <a href="#val-thread.testinterrupt">testInterrupt</a> : unit -&gt; unit
    val <a href="#val-thread.getlocal">getLocal</a> : 'a Universal.tag -&gt; 'a option
    val <a href="#val-thread.setlocal">setLocal</a> : 'a Universal.tag * 'a -&gt; unit
    val <a href="#val-thread.setattributes">setAttributes</a> : threadAttribute list -&gt; unit
    val <a href="#val-thread.getattributes">getAttributes</a> : unit -&gt; threadAttribute list
    val <a href="#val-thread.numprocessors">numProcessors</a> : unit -&gt; int
    val <a href="#val-thread.numphysicalprocessors">numPhysicalProcessors</a> : unit -&gt; int option
  end
  structure <a href="#str-mutex">Mutex</a> :
  sig
    type <a href="#type-mutex.mutex">mutex</a>
    val <a href="#val-mutex.mutex">mutex</a> : unit -&gt; mutex
    val <a href="#val-mutex.lock">lock</a> : mutex -&gt; unit
    val <a href="#val-mutex.unlock">unlock</a> : mutex -&gt; unit
    val <a href="#val-mutex.trylock">trylock</a> : mutex -&gt; bool
  end
  structure <a href="#str-conditionvar">ConditionVar</a> :
  sig
    type <a href="#type-conditionvar.conditionvar">conditionVar</a>
    val <a href="#val-conditionvar.conditionvar">conditionVar</a> : unit -&gt; conditionVar
    val <a href="#val-conditionvar.wait">wait</a> : conditionVar * Mutex.mutex -&gt; unit
    val <a href="#val-conditionvar.waituntil">waitUntil</a> : conditionVar * Mutex.mutex * Time.time -&gt; bool
    val <a href="#val-conditionvar.signal">signal</a> : conditionVar -&gt; unit
    val <a href="#val-conditionvar.broadcast">broadcast</a> : conditionVar -&gt; unit
  end
end
</pre>

### <a name="exn-thread"></a>`Thread`

```sml
exception Thread of string
```

What the functions here raise where something is wrong, with what it is.

### <a name="str-thread"></a>`Thread`

Threads.

#### <a name="type-thread.thread"></a>`thread`

```sml
eqtype thread
```

A thread. Two are equal where they are one.

#### <a name="type-thread.threadattribute"></a>`threadAttribute`

```sml
datatype threadAttribute =
    EnableBroadcastInterrupt of bool
  | InterruptState of interruptState
  | MaximumMLStack of int option
```

What a thread has set.

[`EnableBroadcastInterrupt`](#con-thread.enablebroadcastinterrupt) says whether [`broadcastInterrupt`](#val-thread.broadcastinterrupt) is for it as
well, and [`InterruptState`](#con-thread.interruptstate) what an interrupt does. [`MaximumMLStack`](#con-thread.maximummlstack) is
remembered and does nothing: `runevm --stack-size` is the limit of
every fiber's stack.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-thread.enablebroadcastinterrupt"></a>`EnableBroadcastInterrupt` | `bool` |  |
| <a name="con-thread.interruptstate"></a>`InterruptState` | `interruptState` |  |
| <a name="con-thread.maximummlstack"></a>`MaximumMLStack` | `int option` |  |

#### <a name="type-thread.interruptstate"></a>`interruptState`

```sml
datatype interruptState = InterruptDefer | InterruptSynch | InterruptAsynch | InterruptAsynchOnce
```

What an interrupt does: with [`InterruptDefer`](#con-thread.interruptdefer) it waits until the thread
has another state, and else it is raised where the thread waits.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-thread.interruptdefer"></a>`InterruptDefer` |  |  |
| <a name="con-thread.interruptsynch"></a>`InterruptSynch` |  |  |
| <a name="con-thread.interruptasynch"></a>`InterruptAsynch` |  |  |
| <a name="con-thread.interruptasynchonce"></a>`InterruptAsynchOnce` |  |  |

#### <a name="val-thread.fork"></a>`fork`

```sml
val fork : (unit -> unit) * threadAttribute list -> thread
```

`fork (f, attributes)` is a new thread that does `f ()`. It is over as `f`
returns or raises an exception.

What is not among the attributes is `EnableBroadcastInterrupt false`,
`InterruptState InterruptSynch` and `MaximumMLStack NONE`.

**Raises** [`Thread`](#exn-thread) where an attribute is there twice, and where the program
runs one fiber alone.

#### <a name="val-thread.exit"></a>`exit`

```sml
val exit : unit -> unit
```

`exit ()` ends the calling thread.

It raises an exception for that, which a handler for every exception
takes; and it does not end the thread that the program began with,
where nothing handles it, but the program.

It raises an exception that has no name here.

#### <a name="val-thread.isactive"></a>`isActive`

```sml
val isActive : thread -> bool
```

`isActive t` is whether `t` is not over. One that [`fork`](#val-thread.fork) did not make is
active for good.

#### <a name="val-thread.equal"></a>`equal`

```sml
val equal : thread * thread -> bool
```

`equal (t, u)` is `t = u`.

**Example** `equal (self (), self ())`

#### <a name="val-thread.self"></a>`self`

```sml
val self : unit -> thread
```

`self ()` is the calling thread. A fiber that [`fork`](#val-thread.fork) did not make is one
as well.

#### <a name="exn-thread.interrupt"></a>`Interrupt`

```sml
exception Interrupt
```

[`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt), by the name that Poly/ML has for it here.

#### <a name="val-thread.interrupt"></a>`interrupt`

```sml
val interrupt : thread -> unit
```

`interrupt t` has [`Interrupt`](#exn-thread.interrupt) raised in `t`, as its state says.

**Raises** [`Thread`](#exn-thread) where `t` is over.

#### <a name="val-thread.broadcastinterrupt"></a>`broadcastInterrupt`

```sml
val broadcastInterrupt : unit -> unit
```

`broadcastInterrupt ()` is `interrupt t` for every thread `t` that has set
`EnableBroadcastInterrupt true`.

#### <a name="val-thread.testinterrupt"></a>`testInterrupt`

```sml
val testInterrupt : unit -> unit
```

`testInterrupt ()` raises [`Interrupt`](#exn-thread.interrupt) where one waits for the calling
thread and is not deferred. It lets others that are ready run.

**Raises** [`Interrupt`](#exn-thread.interrupt).

**Example** `(interrupt (self ()); testInterrupt (); false) handle Interrupt => true`

#### <a name="val-thread.getlocal"></a>`getLocal`

```sml
val getLocal : 'a Universal.tag -> 'a option
```

`getLocal t` is `SOME` of what the calling thread keeps under the tag `t`,
and `NONE` where it has set nothing.

#### <a name="val-thread.setlocal"></a>`setLocal`

```sml
val setLocal : 'a Universal.tag * 'a -> unit
```

`setLocal (t, x)` has the calling thread keep `x` under the tag `t`.

**Example** `let val t = Universal.tag () in setLocal (t, 1); setLocal (t, 2); getLocal t end = SOME 2`

#### <a name="val-thread.setattributes"></a>`setAttributes`

```sml
val setAttributes : threadAttribute list -> unit
```

`setAttributes attributes` changes those attributes of the calling
thread, and leaves the others as they are.

**Raises** [`Thread`](#exn-thread) where one is there twice, and then changes none.

**Raises** [`Interrupt`](#exn-thread.interrupt) where one waits and the state asks for it at once.

#### <a name="val-thread.getattributes"></a>`getAttributes`

```sml
val getAttributes : unit -> threadAttribute list
```

`getAttributes ()` is the attributes of the calling thread, each once.

#### <a name="val-thread.numprocessors"></a>`numProcessors`

```sml
val numProcessors : unit -> int
```

`numProcessors ()` is how many threads run at the same moment
([`Fiber.workers`](../../../basis/sig/FIBER.md#val-workers)).

#### <a name="val-thread.numphysicalprocessors"></a>`numPhysicalProcessors`

```sml
val numPhysicalProcessors : unit -> int option
```

`numPhysicalProcessors ()` is `SOME` of how many processors the program may
use ([`Runtime.processors`](../../../basis/sig/RUNTIME.md#val-processors)).

### <a name="str-mutex"></a>`Mutex`

Mutexes. They are those of the structure [`Mutex`](#str-mutex) of `concurrent/sync`, by
Poly/ML's names.

#### <a name="type-mutex.mutex"></a>`mutex`

```sml
type mutex
```

What one thread at a time holds.

#### <a name="val-mutex.mutex"></a>`mutex`

```sml
val mutex : unit -> mutex
```

`mutex ()` is a mutex that nobody holds.

#### <a name="val-mutex.lock"></a>`lock`

```sml
val lock : mutex -> unit
```

`lock m` waits until nobody else holds `m`, and has the caller hold it. No
interrupt ends that wait. A thread that holds `m` waits for itself, for
good.

#### <a name="val-mutex.unlock"></a>`unlock`

```sml
val unlock : mutex -> unit
```

`unlock m` hands `m` to the first who waits for it, or leaves it to
whoever comes.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) where nobody holds `m`.

#### <a name="val-mutex.trylock"></a>`trylock`

```sml
val trylock : mutex -> bool
```

`trylock m` is whether the caller holds `m` now, which it does where nobody
held it.

**Example** `let val m = mutex () in (trylock m, trylock m) end = (true, false)`

### <a name="str-conditionvar"></a>`ConditionVar`

Condition variables. They are the conditions of `concurrent/sync`, by
Poly/ML's names.

#### <a name="type-conditionvar.conditionvar"></a>`conditionVar`

```sml
type conditionVar
```

Where threads wait for what a mutex guards to change.

#### <a name="val-conditionvar.conditionvar"></a>`conditionVar`

```sml
val conditionVar : unit -> conditionVar
```

`conditionVar ()` is one that nobody waits at.

#### <a name="val-conditionvar.wait"></a>`wait`

```sml
val wait : conditionVar * Mutex.mutex -> unit
```

`wait (c, m)` unlocks `m`, waits for a signal at `c`, and locks `m`
again.

The caller holds `m` as it returns, and as it raises an exception.

**Raises** [`Thread.Interrupt`](#exn-thread.interrupt) where an interrupt comes before the signal.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) where nobody holds `m`.

#### <a name="val-conditionvar.waituntil"></a>`waitUntil`

```sml
val waitUntil : conditionVar * Mutex.mutex * Time.time -> bool
```

`waitUntil (c, m, t)` is `wait (c, m)`, but for no longer than until
`Time.now ()` is `t`, and is whether a signal came.

The time that is left is worked out as it begins, and setting the
system's clock does not change it.

It raises what `wait (c, m)` does.

#### <a name="val-conditionvar.signal"></a>`signal`

```sml
val signal : conditionVar -> unit
```

`signal c` wakes the first who waits at `c`, where anybody does.

#### <a name="val-conditionvar.broadcast"></a>`broadcast`

```sml
val broadcast : conditionVar -> unit
```

`broadcast c` wakes all who wait at `c`.

## See also

[`UNIVERSAL`](../sig/UNIVERSAL.md), `FIBER`

---

<sub>Generated by runedoc from lib/concurrent/polyml/thread\_sig.sml; do not edit.</sub>
