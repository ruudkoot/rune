# signature EVENT

[Channels](../README.md) &rsaquo; Concurrency &rsaquo; **EVENT**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/concurrent/channel/event\_sig.sml](../../../../../lib/concurrent/channel/event_sig.sml) |

## Synopsis

```sml
signature EVENT
structure Event :> EVENT  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Event`](../str/Event.md) | Event: a choice between channels and times. | [lib/concurrent/channel/event.sml](../../../../../lib/concurrent/channel/event.sml) |

Things that may happen, of which a fiber waits for the first: the events of
Concurrent ML, for channels and times.

An event is a value. It says what a fiber offers to do, [`sync`](#val-sync) does it, and
[`choose`](#val-choose) makes one offer of several, of which one is done and the others are
not. So a server that reads from two channels until it is told to stop, or
until nothing came for a second, is

```sml
fun serve () =
  select [wrap (receive requests, fn r => (answer r; serve ())),
          wrap (receive updates, fn u => (learn u; serve ())),
          receive stop,
          wrap (after (Time.fromSeconds 1), fn () => print "nothing\n")]
```

Where several can happen as [`sync`](#val-sync) is called it is the first of
them in the order they were given. A loop that is to serve all its channels
evenly gives them in another order each time. Where none can the fiber waits,
and it is the one that comes first.

A time is an event that can happen from then on. So where it has
passed as [`sync`](#val-sync) is called, it is taken if it stands before the others that
can happen, and not if it stands after them; where a value and the time come
together while the fiber waits, it is the value.

A choice may name one channel several times, to receive from it and to send
to it even; it never meets itself.

A fiber that waits here is interrupted as one that waits at a [`CHANNEL`](../sig/CHANNEL.md) is,
and then none of the events has happened. Nor has one where [`sync`](#val-sync) raises
[`Fail`](../../../basis/sig/GENERAL.md#exn-fail), as it may in a function that foreign code has called back ([`CHANNEL`](../sig/CHANNEL.md)).

Of Concurrent ML's there is no `guard`, no `withNack`, and no event for the
end of a fiber.

## Interface

<pre>
signature EVENT =
sig
  type 'a <a href="#type-channel">channel</a>
  type 'a <a href="#type-event">event</a>
  val <a href="#val-send">send</a> : 'a channel * 'a -&gt; unit event
  val <a href="#val-receive">receive</a> : 'a channel -&gt; 'a event
  val <a href="#val-always">always</a> : 'a -&gt; 'a event
  val <a href="#val-never">never</a> : 'a event
  val <a href="#val-at">at</a> : Time.time -&gt; unit event
  val <a href="#val-after">after</a> : Time.time -&gt; unit event
  val <a href="#val-wrap">wrap</a> : 'a event * ('a -&gt; 'b) -&gt; 'b event
  val <a href="#val-choose">choose</a> : 'a event list -&gt; 'a event
  val <a href="#val-sync">sync</a> : 'a event -&gt; 'a
  val <a href="#val-select">select</a> : 'a event list -&gt; 'a
end
</pre>

### <a name="type-channel"></a>`channel`

```sml
type 'a channel
```

The channels of [`CHANNEL`](../sig/CHANNEL.md).

### <a name="type-event"></a>`event`

```sml
type 'a event
```

Something that may happen, and that gives a value of type `'a` when it
does.

### <a name="val-send"></a>`send`

```sml
val send : 'a channel * 'a -> unit event
```

`send (c, x)` is the event of `x` being given to a fiber that receives
from `c`.

### <a name="val-receive"></a>`receive`

```sml
val receive : 'a channel -> 'a event
```

`receive c` is the event of a value being taken from a fiber that sends to
`c`.

**Example** `let val c = Channel.new () in ignore (Fiber.spawn (fn () => sync (send (c, 1)))); sync (receive c) end = 1`

### <a name="val-always"></a>`always`

```sml
val always : 'a -> 'a event
```

`always x` can happen at any time, and gives `x`. At the end of a choice it
is what is done where nothing before it can happen now.

**Example** `select [never, always 1, always 2] = 1`

**Example** `select [receive (Channel.new ()), always "nobody"] = "nobody"`

### <a name="val-never"></a>`never`

```sml
val never : 'a event
```

[`never`](#val-never) does not happen.

### <a name="val-at"></a>`at`

```sml
val at : Time.time -> unit event
```

`at t` can happen once the clock of [`Runtime.clock`](../../../basis/sig/RUNTIME.md#val-clock) has reached `t`.

**Example** `select [wrap (at Time.zeroTime, fn () => "late"), always "now"] = "late"`

### <a name="val-after"></a>`after`

```sml
val after : Time.time -> unit event
```

`after d` can happen once `d` has gone by since the [`sync`](#val-sync) that waits for
it was called. One that would end past the last time there is does not
happen.

**Example** `select [wrap (receive (Channel.new ()), fn () => "a value"), wrap (after (Time.fromMilliseconds 1), fn () => "too late")] = "too late"`

### <a name="val-wrap"></a>`wrap`

```sml
val wrap : 'a event * ('a -> 'b) -> 'b event
```

`wrap (e, f)` is `e`, giving `f x` where `e` gives `x`. The function runs in
the fiber that synchronised, after the event has happened, and may wait
itself.

**Example** `sync (wrap (always 6, fn n => 7 * n)) = 42`

### <a name="val-choose"></a>`choose`

```sml
val choose : 'a event list -> 'a event
```

`choose es` is the event of one of `es` happening. Of none it is [`never`](#val-never).

**Example** `sync (choose [choose [], always 1]) = 1`

### <a name="val-sync"></a>`sync`

```sml
val sync : 'a event -> 'a
```

`sync e` waits until `e` can happen, does it, and is what it gives.

**Raises** [`SML90.Interrupt`](../../../basis/sig/SML90.md#exn-interrupt) where an interrupt comes while it waits, and what
a function given to [`wrap`](#val-wrap) raises.

**Complexity** in the number of the events of a choice, and no more where
none can happen than where one can.

### <a name="val-select"></a>`select`

```sml
val select : 'a event list -> 'a
```

`select es` is `sync (choose es)`.

## See also

[`CHANNEL`](../sig/CHANNEL.md)

---

<sub>Generated by runedoc from lib/concurrent/channel/event\_sig.sml; do not edit.</sub>
