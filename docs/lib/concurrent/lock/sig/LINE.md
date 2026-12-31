# signature LINE

[Locks and lines of waiting fibers](../README.md) &rsaquo; Concurrency &rsaquo; **LINE**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/concurrent/lock/line\_sig.sml](../../../../../lib/concurrent/lock/line_sig.sml) |

## Synopsis

```sml
signature LINE
structure Line :> LINE  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Line`](../str/Line.md) | Line: first come, first served, in two lists of what waits and its place. | [lib/concurrent/lock/line.sml](../../../../../lib/concurrent/lock/line.sml) |

The fibers that wait for something that a lock guards, first come, first
served.

A fiber that has to wait begins a wait, puts it in the line under the lock,
lets the lock go and parks. Whoever has what it waits for takes it out of the
line under the lock and gives it that:

```sml
(* wait for the next value *)
let
  val was = Lock.mask ()
  val () = Lock.acquire (lock, was)
  val w = Fiber.wait ()
  val p = place ()
in add (line, w, p); Lock.release lock; park (w, p, was) end

(* serve the first who still waits *)
fun serve x =
  case take line of
    NONE => false
  | SOME w => Fiber.unpark (w, x) orelse serve x
```

A fiber may be in several lines at once with one wait, and may leave them
unserved, as its time comes or an interrupt does. It has a place in them, by
which it says that it has left. Who takes such an entry all the same is told
by [`Fiber.unpark`](../../../basis/sig/FIBER.md#val-unpark), which is false, and serves the next. Those that nobody
takes out go as the line grows, so that a line in which fibers come and give
up holds no more than some multiple of those that wait.

## Interface

<pre>
signature LINE =
sig
  type 'a <a href="#type-line">line</a>
  type <a href="#type-place">place</a>
  val <a href="#val-new">new</a> : unit -&gt; 'a line
  val <a href="#val-place">place</a> : unit -&gt; place
  val <a href="#val-add">add</a> : 'a line * 'a * place -&gt; unit
  val <a href="#val-isempty">isEmpty</a> : 'a line -&gt; bool
  type <a href="#type-count">count</a>
  val <a href="#val-count">count</a> : 'a line -&gt; count
  val <a href="#val-none">none</a> : count -&gt; bool
  val <a href="#val-take">take</a> : 'a line -&gt; 'a option
  val <a href="#val-leave">leave</a> : place -&gt; unit
  val <a href="#val-park">park</a> : 'a Fiber.wait * place * bool -&gt; 'a
  val <a href="#val-parkuntil">parkUntil</a> : 'a Fiber.wait * Time.time * place * bool -&gt; 'a option
  val <a href="#val-hold">hold</a> : 'a Fiber.wait * Time.time option * place * bool -&gt; 'a option * exn option
end
</pre>

### <a name="type-line"></a>`line`

```sml
type 'a line
```

A line of entries, each what somebody waits with: a wait, or a wait and
a value.

### <a name="type-place"></a>`place`

```sml
type place
```

What says whether a fiber that got in line has left.

### <a name="val-new"></a>`new`

```sml
val new : unit -> 'a line
```

`new ()` is a line with nobody in it.

### <a name="val-place"></a>`place`

```sml
val place : unit -> place
```

`place ()` is the place of a fiber that is about to get in line, in as
many lines as it likes.

### <a name="val-add"></a>`add`

```sml
val add : 'a line * 'a * place -> unit
```

`add (l, x, p)` puts `x` at the end of `l`, for who has the place `p`.
The caller holds the lock that guards `l`.

**Complexity** constant, but for one call in as many as a multiple of the
line's length, which goes through the line.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : 'a line -> bool
```

`isEmpty l` is whether `l` has no entry, one of a fiber that has left
included.

It is quicker than a [`take`](#val-take) that finds nothing. The caller holds the lock
that guards `l`.

### <a name="type-count"></a>`count`

```sml
type count
```

How many entries a line has, whatever they are.

### <a name="val-count"></a>`count`

```sml
val count : 'a line -> count
```

`count l` is the count of `l`, which follows it from then on.

### <a name="val-none"></a>`none`

```sml
val none : count -> bool
```

`none (count l)` is `isEmpty l`, and may be asked by who does not hold the
lock as well.

To such a one it is a hint: another fiber may be about to change it, and
what one did at the same time on another worker may not be seen yet. So
it says where a look is worth taking the lock for, and before a fiber
waits it looks once more under the lock.

**Example** `let val l = new () val c = count l val first = none c in add (l, 1, place ()); (first, none c) end = (true, false)`

### <a name="val-take"></a>`take`

```sml
val take : 'a line -> 'a option
```

`take l` takes the first entry out of `l` whose fiber has not left. The
caller holds the lock that guards `l`.

**Example** `let val l = new () val p = place () in add (l, 1, p); add (l, 2, place ()); leave p; (take l, take l) end = (SOME 2, NONE)`

### <a name="val-leave"></a>`leave`

```sml
val leave : place -> unit
```

`leave p` says that who has the place `p` waits no more.

### <a name="val-park"></a>`park`

```sml
val park : 'a Fiber.wait * place * bool -> 'a
```

`park (w, p, was)` is `Fiber.park w`, after the mask was given back that
[`Lock.mask`](../sig/LOCK.md#val-mask) gave as `was`.

The caller, in line with the wait `w` at the place `p`, has let the lock go.

An exception that comes instead, an interrupt, ends the wait and leaves
the line, wherever between the two it is raised: a value that is given to
the wait afterwards is refused.

In a function that foreign code has called back nothing waits, and [`Fail`](../../../basis/sig/GENERAL.md#exn-fail)
is raised where nothing has been given to the wait by its end. What another
worker's fiber gave it just before that is the result: whoever gave it was
told that it was taken.

**Raises** [`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt) where an interrupt comes first. [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) where the
fiber cannot wait.

### <a name="val-parkuntil"></a>`parkUntil`

```sml
val parkUntil : 'a Fiber.wait * Time.time * place * bool -> 'a option
```

`parkUntil (w, t, p, was)` is `Fiber.parkUntil (w, t)`, as `park (w, p, was)` is `Fiber.park w`.

**Raises** [`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt) where an interrupt comes first. [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) where the
fiber cannot wait and `t` has not come.

### <a name="val-hold"></a>`hold`

```sml
val hold : 'a Fiber.wait * Time.time option * place * bool -> 'a option * exn option
```

`hold (w, until, p, was)` is `park (w, p, was)`, or `parkUntil (w, t, p, was)` where `until` is `SOME t`, without raising an exception.

It is for who has to know whether it was given something though an exception
came: a mutex that was handed to a fiber as it was interrupted has to be
handed on.

It gives what was given, `NONE` where nothing was, and the exception that
came, in place of raising it, `NONE` where none did; and as it returns the
mask is on again, for the caller to give back as `was`. Neither is there
where the time came.

## See also

[`LOCK`](../sig/LOCK.md), `FIBER`

---

<sub>Generated by runedoc from lib/concurrent/lock/line\_sig.sml; do not edit.</sub>
