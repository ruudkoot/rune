# signature FIBER

[The Standard ML Basis Library](../README.md) &rsaquo; Concurrency &rsaquo; **FIBER**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | 55 checks of 13 entries |
| Source | [lib/basis/fiber\_sig.sml](../../../../lib/basis/fiber_sig.sml) |

## Synopsis

```sml
signature FIBER
structure Fiber :> FIBER  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Fiber`](../str/Fiber.md) | The fibers of the runtime (docs/runtime.md, Fibers) by its primitives, which are given the exceptions they raise. A wait is an object of the runtime's that names its fiber until it is over, which the types make a `ref` of because they have to make it something: nothing reads or writes it as one. What makes a value fit the park it goes to is that both have the wait's type. | [lib/basis/fiber.sml](../../../../lib/basis/fiber.sml) |

Fibers, the threads of control of one program, and what one of them waits
with for another.

A program begins as one fiber, its top level, and [`spawn`](#val-spawn) makes others.
The runtime chooses which of those that are ready runs, and for how long:
a program that needs an order between two of them makes it, by a wait. A
fiber that has to wait for something parks, which leaves the machine to
the others, until another gives it what it waits for. The program ends
when its top level does, whatever the others are at, or when one of them
calls [`OS.Process.exit`](../sig/OS_PROCESS.md#val-exit). A child that [`Posix.Process.fork`](../sig/POSIX_PROCESS.md#val-fork) makes begins
with the fiber that called it alone, and so does the world of an image
([`Runtime.save`](../sig/RUNTIME.md#val-save)).

Fibers share the values of the program. What two of them use at once is
kept in the cells of [`ATOMIC`](../sig/ATOMIC.md), or in `ref` cells that a lock made of one
of those guards.

The structure is small by intent. Mutexes, conditions, channels, promises
and scopes are Standard ML written over it and [`ATOMIC`](../sig/ATOMIC.md), and what all of
them do where a fiber has to wait is this: begin a wait, put it where
whoever serves it will look, and park. A cell that is filled once and
read by whoever wants it, before that or after, is

```sml
datatype 'a state = Empty of 'a wait list | Full of 'a
fun read c =
  let val k = Atomic.ticket c
  in case Atomic.value k of
       Full x => x
     | Empty ws =>
         let val w = wait ()
         in if Atomic.compareAndSet (c, k, Empty (w :: ws)) then park w
            else read c
         end
  end
fun fill (c, x) =
  case Atomic.exchange (c, Full x) of
    Empty ws => List.app (fn w => ignore (unpark (w, x))) ws
  | Full _ => ()
```

> **Deviation** `FIBER/not-in-the-specification`. The specification has one
> thread of control. This signature is Rune's alone, and a program that uses
> it is not a portable one.

> **Deviation** `FIBER/one-fiber-alone`. The program that `rune` makes by
> default runs fibers, interpreted or compiled as it runs, and so does one
> made with `--native`. One made with `--target=stack` has its first fiber
> alone, as has any on a machine of 32 bits or of the other byte order:
> [`spawn`](#val-spawn) raises [`Fail`](../sig/GENERAL.md#exn-fail) there, and the rest does what it does for a fiber
> that is alone.

## Contents

[Making fibers](#making-fibers) &middot;
[The thread of a fiber](#the-thread-of-a-fiber) &middot;
[Waiting](#waiting) &middot;
[A fiber's own values](#a-fibers-own-values)

## Interface

<pre>
signature FIBER =
sig
  eqtype <a href="#type-fiber">fiber</a>
  val <a href="#val-spawn">spawn</a> : (unit -&gt; unit) -&gt; fiber
  val <a href="#val-self">self</a> : unit -&gt; fiber
  val <a href="#val-yield">yield</a> : unit -&gt; unit
  val <a href="#val-interrupt">interrupt</a> : fiber -&gt; unit
  val <a href="#val-workers">workers</a> : unit -&gt; int
  datatype <a href="#type-place">place</a> = <a href="#con-main">Main</a> | <a href="#con-own">Own</a>
  val <a href="#val-bound">bound</a> : place * (unit -&gt; 'a) -&gt; 'a
  type 'a <a href="#type-wait">wait</a>
  val <a href="#val-wait">wait</a> : unit -&gt; 'a wait
  val <a href="#val-park">park</a> : 'a wait -&gt; 'a
  val <a href="#val-parkuntil">parkUntil</a> : 'a wait * Time.time -&gt; 'a option
  val <a href="#val-unpark">unpark</a> : 'a wait * 'a -&gt; bool
  type 'a <a href="#type-key">key</a>
  val <a href="#val-key">key</a> : unit -&gt; 'a key
  val <a href="#val-getlocal">getLocal</a> : 'a key -&gt; 'a option
  val <a href="#val-setlocal">setLocal</a> : 'a key * 'a -&gt; unit
end
</pre>

### <a name="type-fiber"></a>`fiber`

```sml
eqtype fiber
```

A fiber. Two are equal when they are one fiber; the name of one that
has ended is never given to another.

## Making fibers

### <a name="val-spawn"></a>`spawn`

```sml
val spawn : (unit -> unit) -> fiber
```

`spawn f` makes a fiber that does `f ()`, and is that fiber.

It is ready to run at once, and whether it does so before [`spawn`](#val-spawn)
returns or later is the runtime's choice.

An exception that `f` does not handle ends the program, as one that the
top level does not handle does. A library that wants it otherwise
handles it in the function it gives.

**Raises** [`Fail`](../sig/GENERAL.md#exn-fail) where the program runs one fiber alone.

**Example** `let val w = wait () in ignore (spawn (fn () => ignore (unpark (w, 6 * 7)))); park w end = 42`

<details><summary>Tests (3)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `another-runs` &middot; `another-hundred` &middot; `another-of-another`

</details>

### <a name="val-self"></a>`self`

```sml
val self : unit -> fiber
```

`self ()` is the fiber that calls it.

**Example** `self () = self ()`

<details><summary>Tests (3)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `is-itself` &middot; `another-has-the-name-spawn-gave` &middot; `another-after-one-that-ended`

</details>

### <a name="val-yield"></a>`yield`

```sml
val yield : unit -> unit
```

`yield ()` lets the other fibers that are ready run before the caller
goes on; where there are none it does nothing.

The runtime ends the turn of a fiber that computes for long by itself,
so nothing has to say [`yield`](#val-yield) for the others' sake.

**Raises** [`Fail`](../sig/GENERAL.md#exn-fail) in a function that foreign code has called back, which
cannot leave its worker to another fiber; [`SML90.Interrupt`](../sig/SML90.md#exn-interrupt) where an
[`interrupt`](#val-interrupt) waits for the caller.

<details><summary>Tests (2)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `alone` &middot; `another-comes-to-run`

</details>

### <a name="val-interrupt"></a>`interrupt`

```sml
val interrupt : fiber -> unit
```

`interrupt f` makes [`SML90.Interrupt`](../sig/SML90.md#exn-interrupt) wait for the fiber `f`.

It is raised once, from the wait that `f` is in or next comes to: [`park`](#val-park),
[`parkUntil`](#val-parkuntil), [`yield`](#val-yield), a sleep, an operation of the system's that waits,
or the force of a suspension that another fiber evaluates. A wait so
ended is over, and an [`unpark`](#val-unpark) of it is `false`. A fiber that waits for
nothing is let be until it does, and one that has ended for good, or
that has only to end the program ([`OS.Process.exit`](../sig/OS_PROCESS.md#val-exit)).

In the fiber that catches the user's interrupt ([`Runtime.catchInterrupt`](../sig/RUNTIME.md#val-catchinterrupt))
it is raised where that is: where the fiber next calls a function or
jumps back, too. Several that wait are one.

It is a request: `f` may handle it and go on, as it may any exception,
and may put it off, [`Runtime.maskInterrupt`](../sig/RUNTIME.md#val-maskinterrupt) being each fiber's own.
Where `f` does not handle it, it ends the program as any other does.

**Example** `let val w : int wait = wait () in interrupt (self ()); (park w) handle SML90.Interrupt => 0 end = 0`

<details><summary>Tests (4)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `its-own` &middot; `a-value-that-is-there` &middot; `masked` &middot; `another-that-waits`

</details>

### <a name="val-workers"></a>`workers`

```sml
val workers : unit -> int
```

`workers ()` is how many of the program's fibers may run at the same
moment, at least 1.

Each worker of the runtime runs one. It is not [`Runtime.processors`](../sig/RUNTIME.md#val-processors),
which is what the machine has.

**Example** `workers () >= 1`

<details><summary>Tests (1)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `at-least-one`

</details>

## The thread of a fiber

### <a name="type-place"></a>`place`

```sml
datatype place = Main | Own
```

A thread of the process: the one that it began with, or one that is there
for a fiber alone.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-main"></a>`Main` |  |  |
| <a name="con-own"></a>`Own` |  |  |

### <a name="val-bound"></a>`bound`

```sml
val bound : place * (unit -> 'a) -> 'a
```

`bound (p, f)` is `f ()`, for which the calling fiber runs on one thread
of the process and on no other.

Any of the runtime's workers runs a fiber, and after each wait it may be
another, which is another thread. Standard ML does not show it, but a
foreign library may keep something for the thread that calls it, as a
context that is current, or be one that has to be called on the thread
that the program began with, as those of windows and their events are on some systems.
For the second there is [`Main`](#con-main), where other fibers run too while this one
waits; for the first [`Own`](#con-own), a thread that no other fiber runs on until
`f` is done, and that is gone then.

Where the program has one worker ([`workers`](#val-workers)) it has one thread, on which
all its fibers run, the calling one's [`Own`](#con-own) too: what a library keeps
there is for them all. So it is in the child that a fork makes in `f`.

A fiber that `f` spawns is bound to nothing. Inside `f`, [`bound`](#val-bound) with the
same place is the call alone. Each time that the fiber waits and goes on
another thread is woken, which takes longer than to go on with the next
fiber: this is for the calls that need it, and not to make anything
faster. A foreign call that is declared to wait is made on this thread
too, and holds up no other worker.

**Raises** [`Fail`](../sig/GENERAL.md#exn-fail) where the fiber is bound to the other place, in a
function that foreign code has called back, and where the system gives no
more threads; and what `f` raises.

**Example** `bound (Own, fn () => bound (Own, fn () => 6 * 7)) = 42`

**Example** `bound (Main, fn () => bound (Own, fn () => 0) handle Fail _ => 1) = 1`

<details><summary>Tests (6)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `gives` &middot; `inside` &middot; `another-place` (raises) &middot; `ends-as-it-raises` &middot; `an-interrupt-comes-later` &middot; `another-wakes-it`

</details>

## Waiting

### <a name="type-wait"></a>`wait`

```sml
type 'a wait
```

One wait of one fiber for one value of type `'a`.

It is over once a value was given to it, once its fiber began another,
and once its fiber ended. A wait that is over stays so, and does no harm
where it is still held: what is given to it is refused.

### <a name="val-wait"></a>`wait`

```sml
val wait : unit -> 'a wait
```

`wait ()` begins a wait of the calling fiber.

A fiber has one wait at a time: beginning another ends the one before
it, and a value that was given to that and not yet taken is lost.

<details><summary>Tests (3)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `ends-the-one-before` &middot; `what-the-one-before-was-given-is-lost` &middot; `one-after-another`

</details>

### <a name="val-park"></a>`park`

```sml
val park : 'a wait -> 'a
```

`park w` is the value that `unpark (w, x)` gives.

Where that was done already it returns at once; where it was not, the
other fibers run until it is. Either way it takes the value, and a
second `park w` raises [`Fail`](../sig/GENERAL.md#exn-fail).

Where no fiber is ready to run either, and none waits for anything from
outside the program -- a time, an operation of the system's -- nothing
can give the value any more, and the program ends with the error
"deadlock: no fiber can run". A fiber that is parked on a wait that nothing else holds
is in the same place, though the others go on: it never runs again,
none of its handlers either, and its memory is taken back.

**Raises** [`Fail`](../sig/GENERAL.md#exn-fail) where `w` is not the present wait of the calling fiber,
and where it would have to wait in a function that foreign code has
called back; [`SML90.Interrupt`](../sig/SML90.md#exn-interrupt) where an [`interrupt`](#val-interrupt) comes first.

**Example** `let val w = wait () in ignore (unpark (w, "early")); park w end = "early"`

<details><summary>Tests (8)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `given-before-*` &middot; `given-before-another-wait` &middot; `twice` (raises) &middot; `of-the-one-before` (raises) &middot; `of-the-one-before-given` (raises) &middot; `after-one-refused` &middot; `another-gives-each-time` &middot; `another-fibers-wait`

</details>

### <a name="val-parkuntil"></a>`parkUntil`

```sml
val parkUntil : 'a wait * Time.time -> 'a option
```

`parkUntil (w, t)` is `SOME x` as `park w` is `x`, and `NONE` where
the clock of [`Runtime.clock`](../sig/RUNTIME.md#val-clock) reached `t` first.

The wait is over either way: an [`unpark`](#val-unpark) of it that comes after the time
is `false`.

A time that has passed asks only whether the value is there. Several
fibers whose times come wake in the order of their times.

**Raises** [`Fail`](../sig/GENERAL.md#exn-fail) where `park w` does.

**Example** `let val w = wait () in ignore (unpark (w, 1)); parkUntil (w, Time.zeroTime) end = SOME 1`

**Example** `let val w : int wait = wait () in (parkUntil (w, Time.+ (Runtime.clock (), Time.fromMilliseconds 1)), unpark (w, 1)) end = (NONE, false)`

<details><summary>Tests (11)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `given-before` &middot; `given-before-a-time-that-is-past` &middot; `a-time-that-is-past` &middot; `not-before-the-time` &middot; `the-time-ends-the-wait` &middot; `twice` (raises) &middot; `of-the-one-before` (raises) &middot; `the-next-is-parked-on` &middot; `another-gives-first` &middot; `another-gives-too-late` &middot; `another-each-at-its-time`

</details>

### <a name="val-unpark"></a>`unpark`

```sml
val unpark : 'a wait * 'a -> bool
```

`unpark (w, x)` gives `x` to the wait `w`, whose fiber is ready to run
then, and is `true`; it is `false`, and does nothing, where `w` is over.

So of several fibers that hold `w` and each give it a value, the one
that is told `true` gave the value that the wait took: a fiber that
waits for whichever of several things comes first puts one wait in all
their places.

**Example** `let val w = wait () in (unpark (w, 1), unpark (w, 2), park w) end = (true, false, 1)`

**Example** `let val old = wait () val new = wait () in (unpark (old, 1), unpark (new, #"n"), park new) end = (false, true, #"n")`

<details><summary>Tests (4)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `the-first-wins` &middot; `of-one-taken` &middot; `one-that-is-over-leaves-the-next` &middot; `another-and-one-wins`

</details>

## A fiber's own values

### <a name="type-key"></a>`key`

```sml
type 'a key
```

A key, under which every fiber has a value of type `'a` of its own, or
none.

### <a name="val-key"></a>`key`

```sml
val key : unit -> 'a key
```

`key ()` is a new key, under which no fiber has a value yet.

A library makes the keys it needs once, as it is loaded: what a fiber
has under a key stays with the fiber for as long as that lives.

<details><summary>Tests (2)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `none-yet` &middot; `each-its-own`

</details>

### <a name="val-getlocal"></a>`getLocal`

```sml
val getLocal : 'a key -> 'a option
```

`getLocal k` is `SOME` of the calling fiber's value under `k`, and
`NONE` where it has set none. A new fiber has none, whatever the one
that made it has.

**Example** `getLocal (key () : int key) = NONE`

<details><summary>Tests (4)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `set` &middot; `a-function` &middot; `a-real` &middot; `another-has-none`

</details>

### <a name="val-setlocal"></a>`setLocal`

```sml
val setLocal : 'a key * 'a -> unit
```

`setLocal (k, x)` makes `x` the calling fiber's value under `k`. No
other fiber reads it or changes it.

**Example** `let val k = key () and l = key () in setLocal (k, 1); setLocal (l, "one"); setLocal (k, 2); (getLocal k, getLocal l) end = (SOME 2, SOME "one")`

<details><summary>Tests (4)</summary>

For `Fiber`, in [tests/basis/fiber.sml](../../../../tests/basis/fiber.sml): `the-last` &middot; `thirty-keys` &middot; `keys-of-two-types` &middot; `another-sets-its-own`

</details>

## See also

[`ATOMIC`](../sig/ATOMIC.md), [`RUNTIME`](../sig/RUNTIME.md)

---

<sub>Generated by runedoc from lib/basis/fiber\_sig.sml; do not edit.</sub>
