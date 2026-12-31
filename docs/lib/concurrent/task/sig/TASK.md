# signature TASK

[Tasks](../README.md) &rsaquo; Concurrency &rsaquo; **TASK**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/concurrent/task/task\_sig.sml](../../../../../lib/concurrent/task/task_sig.sml) |

## Synopsis

```sml
signature TASK
structure Task :> TASK  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Task`](../str/Task.md) | Task: a fiber and one cell, of who waits for the task or of what became of it. | [lib/concurrent/task/task.sml](../../../../../lib/concurrent/task/task.sml) |

Fork and join: a function done in a fiber of its own, and its value once
somebody asks.

A task that raises an exception keeps it for [`join`](#val-join), and does not end the
program.

```sml
fun sum (Leaf x) = x
  | sum (Node (l, r)) =
      if small l then sum l + sum r
      else op + (par (fn () => sum l, fn () => sum r))
```

When one half raises an exception, the other is not stopped. [`par`](#val-par) waits
until both are over, and raises the exception then: that of its first half
arrives only once the second has ended, however long that takes, and never
where the second never ends. So what is raised is the same in whatever order
the two run, and nothing that [`par`](#val-par) began outlives it, but in two cases that
are told of there: a second interrupt, and a function that foreign code has
called back. [`parFor`](#val-parfor) and [`parReduce`](#val-parreduce) do the same for their pieces. Where the
rest is to be given up as soon as one part fails, use a scope ([`SCOPE`](../../scope/sig/SCOPE.md)),
which cancels it.

How big does a task have to be? [`par`](#val-par) costs what some 90 calls of a small function
do. A task that is worth a thousand of them pays a tenth for being one, and
one that is worth less pays more: so a function that divides its work goes on
without [`par`](#val-par) below some size, which [`parFor`](#val-parfor) and [`parReduce`](#val-parreduce) are given as the
grain. Where the program has one worker ([`Fiber.workers`](../../../basis/sig/FIBER.md#val-workers)) nothing is won by a
task, and it is that share that is lost.

In a function that foreign code has called back, no other fiber of its worker
runs until it returns. So [`join`](#val-join) raises [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) there where the task is not
over, and so does [`par`](#val-par) once it has done its first half, unless another worker
has done the second meanwhile: it is done later then. `limit 0` before the call
has [`par`](#val-par) do both itself.

## Interface

<pre>
signature TASK =
sig
  type 'a <a href="#type-task">task</a>
  val <a href="#val-fork">fork</a> : (unit -&gt; 'a) -&gt; 'a task
  val <a href="#val-join">join</a> : 'a task -&gt; 'a
  val <a href="#val-par">par</a> : (unit -&gt; 'a) * (unit -&gt; 'b) -&gt; 'a * 'b
  val <a href="#val-parfor">parFor</a> : int * int * int * (int -&gt; unit) -&gt; unit
  val <a href="#val-parreduce">parReduce</a> : int * int * int * (int * int -&gt; 'a) * ('a * 'a -&gt; 'a) -&gt; 'a
  val <a href="#val-limit">limit</a> : int -&gt; int
end
</pre>

### <a name="type-task"></a>`task`

```sml
type 'a task
```

A function under way in a fiber of its own, or what became of it.

### <a name="val-fork"></a>`fork`

```sml
val fork : (unit -> 'a) -> 'a task
```

`fork f` has `f ()` done in a fiber of its own.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) where the program runs one fiber alone ([`Fiber.spawn`](../../../basis/sig/FIBER.md#val-spawn)).

### <a name="val-join"></a>`join`

```sml
val join : 'a task -> 'a
```

`join t` is what the function of `t` gives, once it has, or raises what
it raised. Any number of fibers may join a task, as often as they like.

**Raises** [`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt) where an interrupt comes while it waits; the task
goes on.

**Example** `let val t = fork (fn () => 6 * 7) in join t + join t end = 84`

**Example** `(join (fork (fn () => hd [])) handle Empty => 0) = 0`

### <a name="val-par"></a>`par`

```sml
val par : (unit -> 'a) * (unit -> 'b) -> 'a * 'b
```

`par (f, g)` is `(f (), g ())`, the second done in a fiber of its own while
the first is done in the caller's.

Where one of them raises an exception, the other is not stopped. [`par`](#val-par) waits
until both are over and raises it then. Where both raise one, it raises that
of `f`, and that of `g` is lost.

Where many tasks are under way ([`limit`](#val-limit)), and in a program that runs one
fiber alone, both are done in the caller, the first and then the second. If
`f` raises an exception there, `g` is not begun. And neither may wait for
something that the other does.

An interrupt that ends `f`, or that comes while [`par`](#val-par) waits for `g`, is
given to `g` as well ([`Fiber.interrupt`](../../../basis/sig/FIBER.md#val-interrupt)), so that `g` ends where it next
waits; [`par`](#val-par) waits for that and raises [`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt), whatever the two
have raised. A second interrupt ends this wait: but for a function that
foreign code has called back that is the one case in which [`par`](#val-par) raises an
exception while `g` may still run.

It raises what `f` or `g` raises.

**Raises** [`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt) where an interrupt comes while it waits.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) in a function that foreign code has called back, where `g` is
not over once `f` is. With several workers ([`Fiber.workers`](../../../basis/sig/FIBER.md#val-workers)) another may have
done it by then, and [`par`](#val-par) gives both values there as it does elsewhere.

**Example** `par (fn () => 1, fn () => "two") = (1, "two")`

**Example** `(#1 (par (fn () => hd [], fn () => raise Fail "later")) handle Empty => 0) = 0`

**Example** `let val over = Atomic.new false in (par (fn () => raise Fail "f", fn () => (Fiber.yield (); Atomic.set (over, true))); ()) handle Fail _ => (); Atomic.get over end`

### <a name="val-parfor"></a>`parFor`

```sml
val parFor : int * int * int * (int -> unit) -> unit
```

`parFor (lo, hi, grain, f)` does `f i` for every `i` from `lo` up to but
not `hi`, in pieces of at most `grain` of them, each piece in order and
the pieces in any.

A grain below 1 is 1. A piece that raises an exception ends there, and the
others are not stopped: as with [`par`](#val-par), the exception is raised once all are
over, that of the first piece where several raise one.

**Example** `let val sum = Atomic.new 0 in parFor (0, 100, 10, fn i => ignore (Atomic.fetchAdd (sum, i))); Atomic.get sum end = 4950`

### <a name="val-parreduce"></a>`parReduce`

```sml
val parReduce : int * int * int * (int * int -> 'a) * ('a * 'a -> 'a) -> 'a
```

`parReduce (lo, hi, grain, piece, both)` is what `piece` gives for the parts
of the integers from `lo` up to but not `hi`, put together with `both`.

Each part has at most `grain` of them, and `piece (i, j)` is for those from
`i` up to but not `j`. Two neighbours are put together, the lower first, so
that `both` need be associative and no more. Of no integers it is `piece (lo, hi)`. A grain below 1 is 1.

It raises what `piece` or `both` raises, once all the parts are over, as
[`par`](#val-par) does.

**Example** `parReduce (0, 26, 4, fn (i, j) => CharVector.tabulate (j - i, fn k => chr (97 + i + k)), op ^) = "abcdefghijklmnopqrstuvwxyz"`

### <a name="val-limit"></a>`limit`

```sml
val limit : int -> int
```

`limit n` lets [`par`](#val-par), and what is made of it, have at most `n` tasks under
way at a time in the whole program, and is what the limit was before.

Past it [`par`](#val-par) does both of its functions itself. It is 1000 at first: a
bound on what a program takes that divides its work too finely, and no care
for the grain. With 0 nothing is done in a fiber of its own but what [`fork`](#val-fork)
is given.

**Example** `let val was = limit 0 val both = par (fn () => 1, fn () => 2) in (limit was, both) end = (0, (1, 2))`

## See also

`SCOPE`, [`PROMISE`](../sig/PROMISE.md), `FIBER`

---

<sub>Generated by runedoc from lib/concurrent/task/task\_sig.sml; do not edit.</sub>
