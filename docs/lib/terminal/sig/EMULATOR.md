# signature EMULATOR

[Terminal](../README.md) &rsaquo; Text and terminals &rsaquo; **EMULATOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/terminal/emulator\_sig.sml](../../../../lib/terminal/emulator_sig.sml) |

## Synopsis

```sml
signature EMULATOR
structure Emulator :> EMULATOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Emulator`](../str/Emulator.md) | Emulator: a terminal in memory, for the tests of what is drawn. | [lib/terminal/emulator.sml](../../../../lib/terminal/emulator.sml) |

A terminal emulated in memory: what a screen shows after a program has
written to it, for testing what a program draws without a terminal.

It knows what a line editor writes: text, with grapheme clusters as wide
as the width policy says and wide clusters wrapped whole; carriage return,
newline (which scrolls within the scroll region), backspace and tab;
ECMA-48 cursor movements (CUU, CUD, CUF, CUB, CNL, CPL, CHA, VPA, CUP,
HVP, DECSC/DECRC), editing and scrolling (EL, ED, ICH, DCH, ECH, IL, DL,
SU, SD, DECSTBM, IND, RI, NEL, RIS), SGR (including ITU T.416 colon
forms), and xterm's pending wrap. Modes (bracketed paste 2004, hidden
cursor 25, alternate screen 47/1047/1049) are supported; OSC/DCS/SOS/PM/APC
control strings and 8-bit C1 controls are consumed through their
terminators across writes without putting payload text on screen.

## Interface

<pre>
signature EMULATOR =
sig
  type <a href="#type-cell">cell</a> = {<a href="#fld-cell.text">text</a> : string, <a href="#fld-cell.style">style</a> : Style.style}
  type <a href="#type-screen">screen</a>
  val <a href="#val-new">new</a> : {<a href="#fld-new.columns">columns</a> : int, <a href="#fld-new.rows">rows</a> : int, <a href="#fld-new.policy">policy</a> : Grapheme.policy} -&gt; screen
  val <a href="#val-resize">resize</a> : screen * {<a href="#fld-resize.columns">columns</a> : int, <a href="#fld-resize.rows">rows</a> : int} -&gt; screen
  val <a href="#val-write">write</a> : screen * string -&gt; screen
  val <a href="#val-cursor">cursor</a> : screen -&gt; int * int
  val <a href="#val-row">row</a> : screen * int -&gt; cell list
  val <a href="#val-text">text</a> : screen -&gt; string
  val <a href="#val-scrolled">scrolled</a> : screen -&gt; int
  val <a href="#val-modes">modes</a> : screen -&gt; {<a href="#fld-modes.bracketedpaste">bracketedPaste</a> : bool, <a href="#fld-modes.cursorvisible">cursorVisible</a> : bool}
end
</pre>

### <a name="type-cell"></a>`cell`

```sml
type cell = {text : string, style : Style.style}
```

A cell of the screen: the cluster it shows (" " when blank, "" for
the right half of a wide cluster) and its style.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell.text"></a>`text` | `string` |  |
| <a name="fld-cell.style"></a>`style` | `Style.style` |  |

### <a name="type-screen"></a>`screen`

```sml
type screen
```

A screen and its cursor.

### <a name="val-new"></a>`new`

```sml
val new : {columns : int, rows : int, policy : Grapheme.policy} -> screen
```

`new {columns, rows, policy}` is a blank screen of that size with the
cursor at its top left, measuring clusters by `policy`.

Dimensions must be positive.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) when `columns < 1` or `rows < 1`.

**Example** `cursor (new {columns = 80, rows = 24, policy = Grapheme.ByCluster}) = (0, 0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-new.columns"></a>`columns` | `int` |  |
| <a name="fld-new.rows"></a>`rows` | `int` |  |
| <a name="fld-new.policy"></a>`policy` | `Grapheme.policy` |  |

### <a name="val-resize"></a>`resize`

```sml
val resize : screen * {columns : int, rows : int} -> screen
```

`resize (s, size)` preserves the top-left cells, styles and modes at the new dimensions.

Cells past the new right/bottom edges are clipped; text does not reflow.
The cursor is clamped and any wide cluster clipped by the right edge is
erased. Dimensions must be positive.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) when `columns < 1` or `rows < 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resize.columns"></a>`columns` | `int` |  |
| <a name="fld-resize.rows"></a>`rows` | `int` |  |

### <a name="val-write"></a>`write`

```sml
val write : screen * string -> screen
```

`write (s, bytes)` is the screen after `bytes` were written to `s`.

Bytes of a UTF-8 character or an escape split between two writes
are joined, as a terminal joins them.

### <a name="val-cursor"></a>`cursor`

```sml
val cursor : screen -> int * int
```

`cursor s` is the cursor's row and column, from 0.

### <a name="val-row"></a>`row`

```sml
val row : screen * int -> cell list
```

`row (s, i)` is the cells of row `i`, without the blank cells of
default style at its end.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) when there is no row `i`.

### <a name="val-text"></a>`text`

```sml
val text : screen -> string
```

`text s` is the screen as text, a line a row, without the blanks at
the ends of rows and the empty rows at the end.

**Example** `text (write (new {columns = 4, rows = 2, policy = Grapheme.ByCluster}, "abcde")) = "abcd\ne"`

### <a name="val-scrolled"></a>`scrolled`

```sml
val scrolled : screen -> int
```

`scrolled s` is how many rows have scrolled off the top.

### <a name="val-modes"></a>`modes`

```sml
val modes : screen -> {bracketedPaste : bool, cursorVisible : bool}
```

`modes s` is whether bracketed paste is on (mode 2004) and whether
the cursor is shown (mode 25).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modes.bracketedpaste"></a>`bracketedPaste` | `bool` |  |
| <a name="fld-modes.cursorvisible"></a>`cursorVisible` | `bool` |  |

---

<sub>Generated by runedoc from lib/terminal/emulator\_sig.sml; do not edit.</sub>
