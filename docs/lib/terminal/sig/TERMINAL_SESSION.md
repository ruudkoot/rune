# signature TERMINAL_SESSION

[Terminal](../README.md) &rsaquo; Text and terminals &rsaquo; **TERMINAL_SESSION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 2 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/terminal/session\_sig.sml](../../../../lib/terminal/session_sig.sml) |

## Synopsis

```sml
signature TERMINAL_SESSION
structure TerminalSession : TERMINAL_SESSION
functor TerminalSessionFn (...) :> TERMINAL_SESSION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TerminalSession`](../str/TerminalSession.md) | TerminalSession: terminal session management on Rune's terminal. | [lib/terminal/session.sml](../../../../lib/terminal/session.sml) |
| `TerminalSessionFn` | TerminalSessionFn: terminal session management over a terminal device; TerminalSession is it over Device, and a program on another compiler applies it to PosixDevice. | [lib/terminal/session\_fn.sml](../../../../lib/terminal/session_fn.sml) |

Terminal session state shared by interactive loops: OSC 133 marks,
partial-line markers, terminal width, and holding the terminal quiet.

While user code runs between prompts, the terminal is held quiet
([`Device.quiet`](../sig/DEVICE.md#val-quiet)) so keys typed ahead are neither echoed nor lost while
Ctrl-C still raises an interrupt. [`shellLike`](#val-shelllike) and [`wrapStdIn`](#val-wrapstdin) release
quiet mode temporarily while user code reads standard input or runs an
external command.

## Interface

<pre>
signature TERMINAL_SESSION =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-create">create</a> : {<a href="#fld-create.editing">editing</a> : bool} -&gt; t
  val <a href="#val-editing">editing</a> : t -&gt; bool
  val <a href="#val-marking">marking</a> : t -&gt; bool
  val <a href="#val-setmarking">setMarking</a> : t * bool -&gt; unit
  val <a href="#val-width">width</a> : t * int -&gt; int
  val <a href="#val-mark">mark</a> : t * string -&gt; unit
  val <a href="#val-freshline">freshLine</a> : t * string -&gt; unit
  val <a href="#val-noterunning">noteRunning</a> : t -&gt; unit
  val <a href="#val-holding">holding</a> : t -&gt; bool
  val <a href="#val-noteholding">noteHolding</a> : t * bool -&gt; unit
  val <a href="#val-hold">hold</a> : t -&gt; unit
  val <a href="#val-release">release</a> : t -&gt; unit
  val <a href="#val-shelllike">shellLike</a> : t * (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-wrapstdin">wrapStdIn</a> : t -&gt; unit
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Mutable state of an interactive terminal session.

### <a name="val-create"></a>`create`

```sml
val create : {editing : bool} -> t
```

`create {editing}` creates a session, probing whether the terminal
accepts OSC 133 marks when `editing` is true.

Marks are enabled automatically on Windows Terminal (`WT_SESSION`),
VS Code, WezTerm, iTerm2, Ghostty, and Kitty when `Device.available ()`
holds, `TERM` is not `dumb`, and `INSIDE_EMACS` is unset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-create.editing"></a>`editing` | `bool` |  |

### <a name="val-editing"></a>`editing`

```sml
val editing : t -> bool
```

`editing s` is whether the session edits interactively on a terminal.

### <a name="val-marking"></a>`marking`

```sml
val marking : t -> bool
```

`marking s` is whether OSC 133 prompt and output marks are emitted.

### <a name="val-setmarking"></a>`setMarking`

```sml
val setMarking : t * bool -> unit
```

`setMarking (s, on)` enables or disables OSC 133 marks for `s`.

### <a name="val-width"></a>`width`

```sml
val width : t * int -> int
```

`width (s, fallback)` is the terminal column width when `editing s`,
or `Int.max (1, fallback)` otherwise.

Falls back to 80 when `Device.size ()` reports a width of 1 or less.

### <a name="val-mark"></a>`mark`

```sml
val mark : t * string -> unit
```

`mark (s, code)` writes an OSC 133 escape for `code` when `marking s`.

Writes `ESC ] 133 ; code ESC \` via [`Device.write`](../sig/DEVICE.md#val-write) (for codes such as
`"A"`, `"C"`, `"D;0"`, and `"D;1"`). Does nothing when `marking s` is
false.

### <a name="val-freshline"></a>`freshLine`

```sml
val freshLine : t * string -> unit
```

`freshLine (s, marker)` advances past an unfinished line when needed.

When `editing s` and [`noteRunning`](#val-noterunning) was called since the last
[`freshLine`](#val-freshline), writes `marker` padded to the terminal width followed by
carriage return and clear-to-end-of-line (zsh's `PROMPT_SP` idiom),
then marks the cursor fresh again.

### <a name="val-noterunning"></a>`noteRunning`

```sml
val noteRunning : t -> unit
```

`noteRunning s` records that user code may leave the cursor mid-line.

### <a name="val-holding"></a>`holding`

```sml
val holding : t -> bool
```

`holding s` is whether the session currently holds the terminal quiet.

### <a name="val-noteholding"></a>`noteHolding`

```sml
val noteHolding : t * bool -> unit
```

`noteHolding (s, held)` records whether the terminal is held quiet.

Used after [`LineEdit.readLine`](../sig/LINE_EDIT.md#val-readline) or [`LineEdit.readKey`](../sig/LINE_EDIT.md#val-readkey) returns with
[`LineEdit.keepRaw`](../sig/LINE_EDIT.md#val-keepraw) set (already quiet) or on interrupt and end of
input (already left).

### <a name="val-hold"></a>`hold`

```sml
val hold : t -> unit
```

`hold s` puts the terminal into quiet mode when `editing s` and not
already holding.

Ignores [`OS.SysErr`](../../basis/sig/OS.md#exn-syserr) if the terminal cannot be switched.

### <a name="val-release"></a>`release`

```sml
val release : t -> unit
```

`release s` leaves quiet mode when `holding s` is true.

Clears the holding flag even if [`Device.leave`](../sig/DEVICE.md#val-leave) raises [`OS.SysErr`](../../basis/sig/OS.md#exn-syserr).

### <a name="val-shelllike"></a>`shellLike`

```sml
val shellLike : t * (unit -> 'a) -> 'a
```

`shellLike (s, f)` runs `f ()` with the terminal temporarily released.

If `holding s` is false, calls `f ()` directly. Otherwise releases the
terminal before calling `f ()` and re-holds it whether `f ()` returns
or raises an exception.

### <a name="val-wrapstdin"></a>`wrapStdIn`

```sml
val wrapStdIn : t -> unit
```

`wrapStdIn s` wraps [`TextIO.stdIn`](../../basis/sig/TEXT_IO.md#val-stdin)'s reader in [`shellLike`](#val-shelllike).

Preserves any buffered read-ahead on [`TextIO.stdIn`](../../basis/sig/TEXT_IO.md#val-stdin), releasing quiet
mode around blocking reads so user programs read standard input as at
a shell.

---

<sub>Generated by runedoc from lib/terminal/session\_sig.sml; do not edit.</sub>
