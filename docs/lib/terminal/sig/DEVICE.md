# signature DEVICE

[Terminal](../README.md) &rsaquo; Text and terminals &rsaquo; **DEVICE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 2 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/terminal/device\_sig.sml](../../../../lib/terminal/device_sig.sml) |

## Synopsis

```sml
signature DEVICE
structure Device :> DEVICE
structure PosixDevice :> DEVICE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Device`](../str/Device.md) | Device: the terminal of the line editor over the Basis's Terminal. | [lib/terminal/device.sml](../../../../lib/terminal/device.sml) |
| [`PosixDevice`](../str/PosixDevice.md) | PosixDevice: the terminal of the line editor over Posix.TTY and OS.IO.poll, for the compilers whose Basis has no Terminal. | [lib/terminal/posix\_device.sml](../../../../lib/terminal/posix_device.sml) |

The terminal as the line editor uses it: the standard input and output,
put in raw mode and read key by key, the window's size, and how the
terminal measures what it draws.

[`Device`](../str/Device.md) is Rune's, over the Basis's [`Terminal`](../../basis/str/Terminal.md): the runtime puts the
terminal back however the program ends, counts the window's changes of
size, and reads a console of Windows. [`PosixDevice`](../str/PosixDevice.md) is the same
signature over [`Posix.TTY`](../../basis/str/Posix.TTY.md) and [`OS.IO.poll`](../../basis/sig/OS_IO.md#val-poll) alone, for the other
compilers of Standard ML: it knows no size but `COLUMNS` and `LINES`,
sees no resize, and puts the terminal back at [`leave`](#val-leave) only.

## Interface

<pre>
signature DEVICE =
sig
  val <a href="#val-available">available</a> : unit -&gt; bool
  val <a href="#val-size">size</a> : unit -&gt; {<a href="#fld-size.columns">columns</a> : int, <a href="#fld-size.rows">rows</a> : int}
  val <a href="#val-resizes">resizes</a> : unit -&gt; int
  val <a href="#val-enter">enter</a> : {<a href="#fld-enter.undo">undo</a> : string} -&gt; unit
  val <a href="#val-quiet">quiet</a> : unit -&gt; unit
  val <a href="#val-leave">leave</a> : unit -&gt; unit
  val <a href="#val-read">read</a> : Time.time option -&gt; string option
  val <a href="#val-write">write</a> : string -&gt; unit
  val <a href="#val-clearscreen">clearScreen</a> : unit -&gt; unit
  val <a href="#val-policy">policy</a> : unit -&gt; Grapheme.policy
end
</pre>

### <a name="val-available"></a>`available`

```sml
val available : unit -> bool
```

`available ()` is whether the standard input and output are both a
terminal and `TERM` is not `dumb`: whether a program can edit there.

### <a name="val-size"></a>`size`

```sml
val size : unit -> {columns : int, rows : int}
```

`size ()` is the columns and rows of the window, 80 and 24 where it
cannot be known.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-size.columns"></a>`columns` | `int` |  |
| <a name="fld-size.rows"></a>`rows` | `int` |  |

### <a name="val-resizes"></a>`resizes`

```sml
val resizes : unit -> int
```

`resizes ()` is how many times the window has changed its size since
the first call.

A program draws everything again when it has grown. It stays 0 where
changes cannot be seen.

### <a name="val-enter"></a>`enter`

```sml
val enter : {undo : string} -> unit
```

`enter {undo}` puts the terminal in raw mode: each byte as it is
typed, no echo, no signal from a key.

`undo` is what to write when it is put back, to take back what the
program turned on with escapes.

**Raises** [`OS.SysErr`](../../basis/sig/OS.md#exn-syserr) when the standard input is not a terminal.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enter.undo"></a>`undo` | `string` |  |

### <a name="val-quiet"></a>`quiet`

```sml
val quiet : unit -> unit
```

`quiet ()` turns the echo off and leaves a return as it was typed,
and a signal key is a signal again.

Raw mode has taken the signals. [`quiet`](#val-quiet) puts them back without
turning the echo on. It clears the undo text [`enter`](#val-enter) stored: the
caller writes that text first, since [`leave`](#val-leave) would otherwise write
it later.

**Raises** [`OS.SysErr`](../../basis/sig/OS.md#exn-syserr) when the standard input is not a terminal.

### <a name="val-leave"></a>`leave`

```sml
val leave : unit -> unit
```

`leave ()` puts the terminal back as it was, writing `undo`.

### <a name="val-read"></a>`read`

```sml
val read : Time.time option -> string option
```

`read wait` is the bytes typed, waiting at most `wait`, or `NONE` at
the end of the input.

`wait` `NONE` waits as long as it takes; `SOME ""` is nothing in the
time, or a resize that ended the wait.

**Raises** [`OS.SysErr`](../../basis/sig/OS.md#exn-syserr) when the read fails.

### <a name="val-write"></a>`write`

```sml
val write : string -> unit
```

`write s` writes `s` to the standard output at once.

### <a name="val-clearscreen"></a>`clearScreen`

```sml
val clearScreen : unit -> unit
```

`clearScreen ()` clears the terminal display and moves the cursor to the top-left home position.

### <a name="val-policy"></a>`policy`

```sml
val policy : unit -> Grapheme.policy
```

`policy ()` is how the terminal measures a grapheme cluster.

By code point in VS Code's terminal on Windows (`TERM_PROGRAM`),
which draws each code point of a cluster as wide as its own width,
and by cluster everywhere else.

---

<sub>Generated by runedoc from lib/terminal/device\_sig.sml; do not edit.</sub>
