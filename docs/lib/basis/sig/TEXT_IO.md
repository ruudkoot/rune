# signature TEXT_IO

[The Standard ML Basis Library](../README.md) &rsaquo; Input and output &rsaquo; **TEXT_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 2 |
| Documentation | 37 of 37 entries documented |
| Tests | 289 checks of 35 entries |
| Source | [lib/basis/sig\_text\_io.sml](../../../../lib/basis/sig_text_io.sml) |

## Synopsis

```sml
signature TEXT_IO
structure TextIO :> TEXT_IO where type StreamIO.vector = CharVector.vector where type StreamIO.elem = Char.char where type StreamIO.substring = Substring.substring where type StreamIO.reader = TextPrimIO.reader where type StreamIO.writer = TextPrimIO.writer where type StreamIO.pos = TextPrimIO.pos
structure WideTextIO :> TEXT_IO where type StreamIO.vector = WideCharVector.vector where type StreamIO.elem = WideChar.char where type StreamIO.substring = WideSubstring.substring where type StreamIO.reader = WideTextPrimIO.reader where type StreamIO.writer = WideTextPrimIO.writer where type StreamIO.pos = WideTextPrimIO.pos  (* optional *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TextIO`](../str/TextIO.md) | TextIO: text files and the standard streams, read and written a character, a line or a string at a time: the imperative text streams of TEXT\_IO. | [lib/basis/textio.sml](../../../../lib/basis/textio.sml) |
| [`WideTextIO`](../str/WideTextIO.md) | WideTextIO (optional in the specification): the imperative streams of the wide character, as TextIO is of `char`: [`TEXT_IO`](TEXT_IO.md) over [`WideString.string`](../sig/STRING.md#type-string) and [`WideChar.char`](../sig/CHAR.md#type-char), with the readers and writers of [`WideTextPrimIO`](../str/WideTextPrimIO.md) (the deviation `TEXT_IO/generic`, which makes that signature one of both). | [lib/basis/widetextio.sml](../../../../lib/basis/widetextio.sml) |

Text files and the standard streams: the imperative streams of characters,
with the ways of opening a file.

This is the signature a program reaches for first. It is [`IMPERATIVE_IO`](../sig/IMPERATIVE_IO.md)
over characters, so everything written there holds; what it adds is
[`openIn`](#val-openin), [`openOut`](#val-openout), [`openAppend`](#val-openappend) and [`openString`](#val-openstring), the three standard
streams, [`inputLine`](#val-inputline), [`print`](#val-print) and [`scanStream`](#val-scanstream).

A text file holds characters; on the systems Rune runs on nothing is
translated, so what [`output`](#val-output) writes is what [`inputAll`](#val-inputall) reads back, newline
for newline. [`BIN_IO`](../sig/BIN_IO.md) is the same for bytes.

[`StreamIO`](#str-streamio) is the functional stream underneath, reached through
[`getInstream`](#val-getinstream) and [`getOutstream`](#val-getoutstream); [`TEXT_STREAM_IO`](../sig/TEXT_STREAM_IO.md) describes it.

> **Erratum** `TEXT_IO/include-rewritten`. The page writes `include IMPERATIVE_IO` and then specifies [`StreamIO`](#str-streamio) again as a
> [`TEXT_STREAM_IO`](../sig/TEXT_STREAM_IO.md), which is not valid SML. What it means is that a
> structure matching [`TEXT_IO`](TEXT_IO.md) also matches [`IMPERATIVE_IO`](../sig/IMPERATIVE_IO.md) and has a
> [`StreamIO`](#str-streamio) matching [`TEXT_STREAM_IO`](../sig/TEXT_STREAM_IO.md); that is what stands here, with the
> substructure first, then the members of [`IMPERATIVE_IO`](../sig/IMPERATIVE_IO.md) in full, then the
> ones of [`TEXT_IO`](TEXT_IO.md).

> **Deviation** `TEXT_IO/generic`. The page writes the types of [`TEXT_IO`](TEXT_IO.md) as
> those of [`TextIO`](../str/TextIO.md) \-- `string`, `char`, [`substring`](#type-substring) and the readers and
> writers of [`TextPrimIO`](../str/TextPrimIO.md) \-- so the optional [`WideTextIO`](../str/WideTextIO.md), which the page
> declares `:> TEXT_IO`, cannot match it. Here they are the signature's
> own: what is read and written is [`vector`](#type-vector), one of it [`elem`](#type-elem), a piece of
> it [`substring`](#type-substring), and the readers and writers are left to the declaration,
> `structure TextIO :> TEXT_IO where type StreamIO.vector = CharVector.vector where type StreamIO.elem = Char.char where type StreamIO.substring = Substring.substring where type StreamIO.reader = TextPrimIO.reader where type StreamIO.writer = TextPrimIO.writer where type StreamIO.pos = TextPrimIO.pos`, which gives [`TextIO`](../str/TextIO.md) the very types
> of the page; [`WideTextIO`](../str/WideTextIO.md) is declared the same way with the wide ones.
> The names of files stay `string`. The change of the specification it
> proposes is in docs/unicode.md.

## Contents

[The members of IMPERATIVE\_IO](#the-members-of-imperativeio) &middot;
[The members of TEXT\_IO](#the-members-of-textio)

## Interface

<pre>
signature TEXT_IO =
sig
  structure <a href="#str-streamio">StreamIO</a> : TEXT_STREAM_IO
  type <a href="#type-vector">vector</a> = StreamIO.vector
  type <a href="#type-elem">elem</a> = StreamIO.elem
  type <a href="#type-substring">substring</a> = StreamIO.substring
  type <a href="#type-instream">instream</a>
  type <a href="#type-outstream">outstream</a>
  val <a href="#val-input">input</a> : instream -&gt; vector
  val <a href="#val-input1">input1</a> : instream -&gt; elem option
  val <a href="#val-inputn">inputN</a> : instream * int -&gt; vector
  val <a href="#val-inputall">inputAll</a> : instream -&gt; vector
  val <a href="#val-caninput">canInput</a> : instream * int -&gt; int option
  val <a href="#val-lookahead">lookahead</a> : instream -&gt; elem option
  val <a href="#val-closein">closeIn</a> : instream -&gt; unit
  val <a href="#val-endofstream">endOfStream</a> : instream -&gt; bool
  val <a href="#val-output">output</a> : outstream * vector -&gt; unit
  val <a href="#val-output1">output1</a> : outstream * elem -&gt; unit
  val <a href="#val-flushout">flushOut</a> : outstream -&gt; unit
  val <a href="#val-closeout">closeOut</a> : outstream -&gt; unit
  val <a href="#val-mkinstream">mkInstream</a> : StreamIO.instream -&gt; instream
  val <a href="#val-getinstream">getInstream</a> : instream -&gt; StreamIO.instream
  val <a href="#val-setinstream">setInstream</a> : instream * StreamIO.instream -&gt; unit
  val <a href="#val-mkoutstream">mkOutstream</a> : StreamIO.outstream -&gt; outstream
  val <a href="#val-getoutstream">getOutstream</a> : outstream -&gt; StreamIO.outstream
  val <a href="#val-setoutstream">setOutstream</a> : outstream * StreamIO.outstream -&gt; unit
  val <a href="#val-getposout">getPosOut</a> : outstream -&gt; StreamIO.out_pos
  val <a href="#val-setposout">setPosOut</a> : outstream * StreamIO.out_pos -&gt; unit
  val <a href="#val-inputline">inputLine</a> : instream -&gt; vector option
  val <a href="#val-outputsubstr">outputSubstr</a> : outstream * substring -&gt; unit
  val <a href="#val-openin">openIn</a> : string -&gt; instream
  val <a href="#val-openout">openOut</a> : string -&gt; outstream
  val <a href="#val-openappend">openAppend</a> : string -&gt; outstream
  val <a href="#val-openstring">openString</a> : vector -&gt; instream
  val <a href="#val-stdin">stdIn</a> : instream
  val <a href="#val-stdout">stdOut</a> : outstream
  val <a href="#val-stderr">stdErr</a> : outstream
  val <a href="#val-print">print</a> : vector -&gt; unit
  val <a href="#val-scanstream">scanStream</a> : ((elem, StreamIO.instream) StringCvt.reader
                    -&gt; ('a, StreamIO.instream) StringCvt.reader)
                   -&gt; instream -&gt; 'a option
end
</pre>

### <a name="str-streamio"></a>`StreamIO`

```sml
structure StreamIO : TEXT_STREAM_IO
```

A substructure: its members are described on the page of [`TEXT_STREAM_IO`](../sig/TEXT_STREAM_IO.md).

The functional text streams underneath, with the readers and writers of
[`TextPrimIO`](../str/TextPrimIO.md) for [`TextIO`](../str/TextIO.md) and of [`WideTextPrimIO`](../str/WideTextPrimIO.md) for [`WideTextIO`](../str/WideTextIO.md).

## The members of IMPERATIVE\_IO

### <a name="type-vector"></a>`vector`

```sml
type vector = StreamIO.vector
```

The type of what is read and written: `string` for [`TextIO`](../str/TextIO.md),
[`WideString.string`](../sig/STRING.md#type-string) for [`WideTextIO`](../str/WideTextIO.md).

<details><summary>Tests (1)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `is-string`

</details>

### <a name="type-elem"></a>`elem`

```sml
type elem = StreamIO.elem
```

The type of the elements: `char` for [`TextIO`](../str/TextIO.md), [`WideChar.char`](../sig/CHAR.md#type-char) for
[`WideTextIO`](../str/WideTextIO.md).

<details><summary>Tests (1)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `is-char`

</details>

### <a name="type-substring"></a>`substring`

```sml
type substring = StreamIO.substring
```

The type of the pieces of what is read and written:
[`Substring.substring`](../sig/SUBSTRING.md#val-substring) for [`TextIO`](../str/TextIO.md), [`WideSubstring.substring`](../sig/SUBSTRING.md#val-substring) for
[`WideTextIO`](../str/WideTextIO.md).

### <a name="type-instream"></a>`instream`

```sml
type instream
```

The type of the input streams.

<details><summary>Tests (1)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `two-on-one-file`

</details>

### <a name="type-outstream"></a>`outstream`

```sml
type outstream
```

The type of the output streams.

<details><summary>Tests (1)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `two-files`

</details>

### <a name="val-input"></a>`input`

```sml
val input : instream -> vector
```

`input f` is the characters that are there without waiting, and moves `f` past them.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the reader fails.

**Example** `input (openString "abc") = "abc"`

<details><summary>Other implementations (3)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again
- **MLton** &mdash; inputAll and endOfStream raise Io with the function "input"
- **Poly/ML** &mdash; the functions that read let the exception of the reader through instead of raising Io with it as the cause

</details>

<details><summary>Tests (12)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `at-least-one-character` &middot; `empty-file` &middot; `pieces-make-the-file` &middot; `empty-again-at-end-of-stream` &middot; `large` &middot; `after-inputLine` &middot; `empty-after-input-and-inputAll` &middot; `closed-stream`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `what-is-there` &middot; `empty-at-end-of-stream`

For `WideTextIO`, in [tests/basis/widetextio\_utf8.sml](../../../../tests/basis/widetextio_utf8.sml): `gives-the-characters-then-raises`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `Io-function`

</details>

### <a name="val-input1"></a>`input1`

```sml
val input1 : instream -> elem option
```

`input1 f` is `SOME` of the next character, or `NONE` at an end of stream.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the reader fails.

**Example** `input1 (openString "ab") = SOME #"a"`

<details><summary>Other implementations (6)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again
- **MLton, MLKit** &mdash; the input1 that returns NONE leaves the stream before the end-of-stream; a second one consumes it
- **SML/NJ** &mdash; input1 never moves past an end-of-stream
- **MLton, Poly/ML** &mdash; another reading of the specification: after closeIn the characters that the stream had read ahead are still given; the test takes a closed stream to be at its end
- **Poly/ML** &mdash; the exception of the reader comes through, not as the cause of an Io
- **Poly/ML** &mdash; another reading of the specification: inputLine that returned NONE at an end-of-stream leaves what follows it; the test takes the STREAM\_IO model (TextIO.inputLine/\*end-of-stream)

</details>

<details><summary>Tests (30)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `characters-then-NONE` &middot; `empty-file` &middot; `NONE-again-at-end-of-stream` &middot; `newline-NUL-and-high-characters` &middot; `removes-one-character` &middot; `NONE-after-input1-and-inputAll` &middot; `then-inputLine` &middot; `every-character` &middot; `large` &middot; `closed-stream` &middot; `file-grows-after-end-of-stream`

For `TextIO`, in [tests/basis/textio\_streamio.sml](../../../../tests/basis/textio_streamio.sml): `then-inputLine` &middot; `then-scanStream`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `first-character`

For `WideTextIO`, in [tests/basis/widetextio\_utf8.sml](../../../../tests/basis/widetextio_utf8.sml): `gives-what-comes-before-a-bad-byte` &middot; `gives-what-comes-before-a-sequence-cut-short`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `passes-an-end-of-stream` &middot; `then-getInstream` &middot; `then-getInstream-twice` &middot; `then-setInstream-back` &middot; `then-endOfStream` &middot; `then-canInput` &middot; `then-lookahead` &middot; `then-input` &middot; `then-inputN` &middot; `then-inputN-of-0` &middot; `then-inputAll` &middot; `then-closeIn` &middot; `passes-two-ends-of-stream` &middot; `reader-that-raises`

</details>

### <a name="val-inputn"></a>`inputN`

```sml
val inputN : instream * int -> vector
```

`inputN (f, n)` is `n` characters, or all there are before the next end of stream.

**Raises** [`Size`](../sig/GENERAL.md#exn-size) if `n < 0`, or if the string to be returned would be
longer than [`String.maxSize`](../sig/STRING.md#val-maxsize).

**Example** `inputN (openString "abcd", 2) = "ab"`

<details><summary>Other implementations (3)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again
- **SML/NJ** &mdash; inputN (strm, \~1) raises Subscript, not Size
- **MLKit** &mdash; another reading of the specification: inputN raises Size when n is greater than the greatest length of a vector, as IMPERATIVE\_IO puts it; the test takes STREAM\_IO's reading, that Size is about the number of elements returned

</details>

<details><summary>Tests (18)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `pieces-then-empty` &middot; `exactly-the-rest` &middot; `more-than-there-is` &middot; `one` &middot; `zero-reads-nothing` &middot; `empty-after-inputN-and-inputAll` &middot; `empty-file` &middot; `does-not-stop-at-a-newline` &middot; `Size-negative` (raises Size) &middot; `Size-negative-at-end-of-stream` (raises Size) &middot; `negative-reads-nothing` &middot; `more-than-maxSize-of-a-short-file` &middot; `large` &middot; `closed-stream` &middot; `random-mix-of-operations-*` &middot; `random-mix-of-operations-large-*`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `counts-characters-not-bytes`

For `WideTextIO`, in [tests/basis/widetextio\_utf8.sml](../../../../tests/basis/widetextio_utf8.sml): `gives-what-comes-before-a-bad-byte-in-a-later-block`

</details>

### <a name="val-inputall"></a>`inputAll`

```sml
val inputAll : instream -> vector
```

`inputAll f` is everything up to the next end of stream.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the reader fails; [`Size`](../sig/GENERAL.md#exn-size) if the result would be longer
than [`String.maxSize`](../sig/STRING.md#val-maxsize).

**Example** `inputAll (openString "ab\ncd") = "ab\ncd"`

<details><summary>Other implementations (4)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again
- **Poly/ML** &mdash; another reading of the specification: inputAll after an end-of-stream does not read what the file has gained; the test takes the reading of MLton and SML/NJ
- **Poly/ML** &mdash; inputAll leaves the stream at the end-of-stream where it stops, not "immediately past" it: the example of stream-io.html ("abc", end-of-stream, "defg") gives "abc" and then "" for good
- **MLKit** &mdash; inputAll on a stream that openIn made leaves it at the end-of-stream where it stops, not "immediately past" it: after the file has grown, the next inputAll returns the empty vector and only the one after it the new elements

</details>

<details><summary>Tests (19)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `whole-file` &middot; `empty-file` &middot; `again-at-end-of-stream` &middot; `rest-after-inputLine` &middot; `empty-after-inputLine-and-inputAll` &middot; `every-character` &middot; `large` &middot; `no-final-newline-added` &middot; `file-grows-after-end-of-stream` &middot; `empty-after-input1-and-inputAll` &middot; `empty-after-lookahead-and-inputAll` &middot; `empty-after-endOfStream-and-inputAll` &middot; `empty-after-canInput-and-inputAll`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `reads-utf-8` &middot; `Io-on-bytes-that-are-not-utf-8`

For `WideTextIO`, in [tests/basis/widetextio\_utf8.sml](../../../../tests/basis/widetextio_utf8.sml): `reads-*` &middot; `refuses-*` (raises) &middot; `a-sequence-across-blocks-*`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `up-to-each-end-of-stream`

</details>

### <a name="val-caninput"></a>`canInput`

```sml
val canInput : instream * int -> int option
```

`canInput (f, n)` is how many of `n` characters, at most, can be read without waiting, or `NONE`.

**Raises** [`Size`](../sig/GENERAL.md#exn-size) if `n < 0`.

**Example** `canInput (openString "ab", 1) = SOME 1`

**Example** `canInput (openString (CharVector.tabulate (40, fn _ => #"a")), 40) = SOME 40`

<details><summary>Tests (10)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `characters-available` &middot; `one` &middot; `more-than-there-is` &middot; `empty-file` &middot; `at-end-of-stream` &middot; `removes-nothing` &middot; `zero` &middot; `Size-negative` (raises Size) &middot; `closed-stream`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `of-a-string`

</details>

### <a name="val-lookahead"></a>`lookahead`

```sml
val lookahead : instream -> elem option
```

`lookahead f` is `SOME` of the next character without removing it, or `NONE` at an end of stream.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the reader fails.

**Example** `let val s = openString "ab" in (lookahead s, input1 s, input1 s, input1 s) end = (SOME #"a", SOME #"a", SOME #"b", NONE)`

<details><summary>Other implementations (1)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again

</details>

<details><summary>Tests (10)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `does-not-remove` &middot; `then-inputAll` &middot; `NONE-after-lookahead-and-inputAll` &middot; `then-inputLine` &middot; `empty-file` &middot; `after-each-line` &middot; `newline-and-NUL` &middot; `closed-stream`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `does-not-consume`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `does-not-pass-an-end-of-stream`

</details>

### <a name="val-closein"></a>`closeIn`

```sml
val closeIn : instream -> unit
```

`closeIn f` closes the stream and the file underneath.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the file cannot be closed.

**Example** `let val f = openString "ab" in closeIn f; input f end = ""`

<details><summary>Other implementations (1)</summary>

- **Poly/ML** &mdash; characters buffered before closeIn are still read after it

</details>

<details><summary>Tests (10)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `twice` &middot; `then-inputAll-is-empty` &middot; `then-inputLine-is-NONE` &middot; `then-inputAll-again` &middot; `unread-characters-are-dropped` &middot; `unread-lines-are-dropped` &middot; `other-streams-stay-open` &middot; `file-can-be-rewritten`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `shared-functional-stream` &middot; `closes-the-reader`

</details>

### <a name="val-endofstream"></a>`endOfStream`

```sml
val endOfStream : instream -> bool
```

`endOfStream f` is `true` when nothing is left before the next end of stream.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the reader fails.

**Example** `endOfStream (openString "") = true`

<details><summary>Other implementations (1)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again

</details>

<details><summary>Tests (11)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `empty-file` &middot; `characters-available` &middot; `removes-nothing` &middot; `true-after-endOfStream-and-inputAll` &middot; `around-each-line` &middot; `after-inputAll` &middot; `true-then-inputLine-is-NONE` &middot; `closed-stream` &middot; `file-grows-after-end-of-stream`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `after-everything`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `more-after-an-end-of-stream`

</details>

### <a name="val-output"></a>`output`

```sml
val output : outstream * vector -> unit
```

`output (f, s)` writes the characters of `s`.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the stream is closed, with the cause `ClosedStream` and
nothing written, or if the file cannot be written to.

> **Implementation** `TextIO.output/no-translation`. On the POSIX systems the
> suite runs on, a text file holds exactly the characters written to it:
> no newline is translated and no character is dropped, for all 256
> of them.

**Example** `let val p = OS.FileSys.tmpName () val out = openOut p in output (out, "hi"); closeOut out; inputAll (openIn p) before OS.FileSys.remove p end = "hi"`

<details><summary>Other implementations (1)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again

</details>

<details><summary>Tests (17)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `in-order` &middot; `empty-string` &middot; `every-character` &middot; `no-line-end-translation` &middot; `large` &middot; `large-size` &middot; `Io-closed-stream` (raises) &middot; `Io-closed-stream-cause` &middot; `Io-closed-stream-function` &middot; `Io-closed-stream-name` &middot; `closed-stream-writes-nothing` &middot; `random-chunks-*` &middot; `random-chunks-large`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `writes-utf-8`

For `WideTextIO`, in [tests/basis/widetextio\_utf8.sml](../../../../tests/basis/widetextio_utf8.sml): `writes-*` &middot; `refuses-surrogate-*` (raises)

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `shared-stream`

</details>

### <a name="val-output1"></a>`output1`

```sml
val output1 : outstream * elem -> unit
```

`output1 (f, c)` writes the single character `c`.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) as [`output`](#val-output) does.

<details><summary>Other implementations (1)</summary>

- **MLton, MLKit** &mdash; output1 on a closed stream raises Io with function "output"

</details>

<details><summary>Tests (11)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `in-order` &middot; `mixed-with-output` &middot; `every-character` &middot; `Io-closed-stream` (raises) &middot; `Io-closed-stream-cause` &middot; `Io-closed-stream-function` &middot; `Io-closed-stream-name` &middot; `large`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `names-itself` &middot; `one-character-at-a-time`

For `WideTextIO`, in [tests/basis/widetextio\_utf8.sml](../../../../tests/basis/widetextio_utf8.sml): `refuses-a-surrogate` (raises)

</details>

### <a name="val-flushout"></a>`flushOut`

```sml
val flushOut : outstream -> unit
```

`flushOut f` hands what the stream holds to the file.

> **Reading** `TextIO.flushOut/closed-is-a-no-op`. Through [`STREAM_IO`](../sig/STREAM_IO.md) ("a
> no-op on terminated streams", and a closed stream is terminated too),
> flushing a closed outstream does nothing rather than raising.

<details><summary>Tests (7)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `makes-output-visible` &middot; `nothing-to-flush` &middot; `twice` &middot; `closed-stream-is-a-no-op` &middot; `Io-device-full` (raises)

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `reaches-the-file`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `flushes-the-stream`

</details>

### <a name="val-closeout"></a>`closeOut`

```sml
val closeOut : outstream -> unit
```

`closeOut f` flushes the stream and closes it and the file.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the flush or the close fails.

<details><summary>Tests (6)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `flushes` &middot; `twice` &middot; `other-streams-stay-open` &middot; `Io-device-full` (raises)

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `shared-stream` (raises) &middot; `flushes-and-closes`

</details>

### <a name="val-mkinstream"></a>`mkInstream`

```sml
val mkInstream : StreamIO.instream -> instream
```

`mkInstream s` is an imperative stream holding the functional stream `s`.

<details><summary>Tests (3)</summary>

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `reads-the-functional-stream` &middot; `from-a-stream-part-read` &middot; `does-not-change-the-functional-stream`

</details>

### <a name="val-getinstream"></a>`getInstream`

```sml
val getInstream : instream -> StreamIO.instream
```

`getInstream f` is the functional stream that `f` is at.

**Example** `Option.map #1 (StreamIO.input1 (getInstream (openString "ab"))) = SOME #"a"`

<details><summary>Tests (5)</summary>

For `TextIO`, in [tests/basis/textio\_streamio.sml](../../../../tests/basis/textio_streamio.sml): `file`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `and-setInstream`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `current-version` &middot; `fresh` &middot; `input-from-it-is-read-again`

</details>

### <a name="val-setinstream"></a>`setInstream`

```sml
val setInstream : instream * StreamIO.instream -> unit
```

`setInstream (f, s)` makes `f` continue at `s`.

<details><summary>Tests (3)</summary>

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `redirects` &middot; `after-getInstream-and-input` &middot; `reread`

</details>

### <a name="val-mkoutstream"></a>`mkOutstream`

```sml
val mkOutstream : StreamIO.outstream -> outstream
```

`mkOutstream s` is an imperative stream holding the functional stream `s`.

<details><summary>Tests (2)</summary>

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `writes-to-the-stream` &middot; `keeps-the-buffer-mode`

</details>

### <a name="val-getoutstream"></a>`getOutstream`

```sml
val getOutstream : outstream -> StreamIO.outstream
```

`getOutstream f` flushes `f` and is the functional stream underneath.

<details><summary>Other implementations (1)</summary>

- **MLton, SML/NJ, Poly/ML, MLKit** &mdash; getOutstream and setOutstream do not flush the stream ("flushes strm and returns the underlying StreamIO output stream", "flushes the stream underlying strm, and then assigns")

</details>

<details><summary>Tests (2)</summary>

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `the-same-stream` &middot; `flushes`

</details>

### <a name="val-setoutstream"></a>`setOutstream`

```sml
val setOutstream : outstream * StreamIO.outstream -> unit
```

`setOutstream (f, s)` flushes what `f` holds and then makes it write to `s`.

<details><summary>Other implementations (1)</summary>

- **MLton, SML/NJ, Poly/ML, MLKit** &mdash; getOutstream and setOutstream do not flush the stream ("flushes strm and returns the underlying StreamIO output stream", "flushes the stream underlying strm, and then assigns")

</details>

<details><summary>Tests (3)</summary>

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `redirects` &middot; `flushes-the-old-stream` &middot; `save-and-restore`

</details>

### <a name="val-getposout"></a>`getPosOut`

```sml
val getPosOut : outstream -> StreamIO.out_pos
```

`getPosOut f` flushes `f` and is the position it is now at.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the file has no positions, or the flush fails.

<details><summary>Tests (2)</summary>

For `TextIO`, in [tests/basis/textio\_streamio.sml](../../../../tests/basis/textio_streamio.sml): `file`

In [tests/basis/fn/imperative\_io\_fn.sml](../../../../tests/basis/fn/imperative_io_fn.sml), applied to `TextIO`, `WideTextIO`: `Io-without-positions` (raises)

</details>

### <a name="val-setposout"></a>`setPosOut`

```sml
val setPosOut : outstream * StreamIO.out_pos -> unit
```

`setPosOut (f, opos)` flushes `f` and moves it to the position `opos`.

What is written afterwards replaces what stood there.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the file has no positions, or the flush fails.

<details><summary>Other implementations (1)</summary>

- **SML/NJ** &mdash; setPosOut neither flushes nor moves the writer: output goes on at the end

</details>

<details><summary>Tests (2)</summary>

For `TextIO`, in [tests/basis/textio\_streamio.sml](../../../../tests/basis/textio_streamio.sml): `file-overwrites`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `file-has-no-positions`

</details>

## The members of TEXT\_IO

### <a name="val-inputline"></a>`inputLine`

```sml
val inputLine : instream -> vector option
```

`inputLine f` is `SOME` of the next line, with its newline, or `NONE` at an end of stream.

A last line that runs into an end of stream gets a newline appended, so
every line ends in one.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the reader fails.

> **Reading** `TextIO.inputLine/does-not-pass-the-end-of-stream`. An
> [`inputLine`](#val-inputline) that gives `NONE` does not consume the end of stream it
> found -- [`TEXT_STREAM_IO.inputLine`](../sig/TEXT_STREAM_IO.md#val-inputline) returns no stream in that case, so
> there is none to move on to -- and it keeps giving `NONE` even after the
> file has grown. Poly/ML reads on there.

**Example** `let val s = openString "a\nb" in (inputLine s, inputLine s, inputLine s) end = (SOME "a\n", SOME "b\n", NONE)`

<details><summary>Other implementations (2)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again
- **Poly/ML** &mdash; another reading of the specification: inputLine that returned NONE reads on when the file has grown; the test takes the STREAM\_IO model, as MLton and SML/NJ do

</details>

<details><summary>Tests (16)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `NONE-after-inputLine-and-inputAll` &middot; `lines-then-NONE` &middot; `final-line-gets-newline` &middot; `one-character-without-newline` &middot; `empty-file` &middot; `NONE-again-at-end-of-stream` &middot; `empty-lines` &middot; `carriage-return-is-kept` &middot; `NUL-and-high-characters` &middot; `long-line-without-newline` &middot; `large` &middot; `after-inputAll` &middot; `file-grows-after-end-of-stream` &middot; `random-lines-*` &middot; `reads-on-after-a-consumed-end-of-stream`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `to-the-newline`

</details>

### <a name="val-outputsubstr"></a>`outputSubstr`

```sml
val outputSubstr : outstream * substring -> unit
```

`outputSubstr (f, ss)` writes the characters of the substring `ss`.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the stream is closed or the file cannot be written to.

> **Reading** `TextIO.outputSubstr/Io-function-is-output`. It is "equivalent
> to [`output`](#val-output)", so the `function` of an [`IO.Io`](../sig/IO.md#exn-io) it raises is `"output"`, as
> MLton and Poly/ML report it. SML/NJ reports `"outputSubstr"`.

<details><summary>Other implementations (1)</summary>

- **SML/NJ** &mdash; another reading of the specification: reports function "outputSubstr"; the test takes outputSubstr to be "equivalent to" output, as MLton and Poly/ML do

</details>

<details><summary>Tests (10)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `part-of-a-string` &middot; `whole-string` &middot; `empty` &middot; `in-order` &middot; `mixed-with-output` &middot; `large` &middot; `Io-closed-stream-cause` &middot; `Io-closed-stream-function` &middot; `Io-closed-stream-name`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `writes-the-substring`

</details>

### <a name="val-openin"></a>`openIn`

```sml
val openIn : string -> instream
```

`openIn name` is a stream reading the file `name` from its start.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the file cannot be opened, with the system's error as
the cause and `"openIn"` as the `function`.

<details><summary>Other implementations (1)</summary>

- **Poly/ML** &mdash; another reading of the specification: reports the qualified name ("TextIO.openIn"); the test takes the unqualified name, as MLton and SML/NJ do

</details>

<details><summary>Tests (9)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `reads-the-file` &middot; `Io-file-does-not-exist` (raises) &middot; `Io-name` &middot; `Io-function` &middot; `Io-cause` &middot; `does-not-create-the-file` &middot; `Io-empty-name` (raises)

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `the-reader-has-no-positions` &middot; `Io-missing-file`

</details>

### <a name="val-openout"></a>`openOut`

```sml
val openOut : string -> outstream
```

`openOut name` is a stream writing the file `name`, which it empties or creates.

> **Implementation** `TextIO.openOut/buffer-mode`. The mode is `LINE_BUF`
> when the file is a terminal and `BLOCK_BUF` otherwise, as the
> specification asks. The stream keeps the block, 4,096 characters, and
> whatever ends the program writes it: its last declaration,
> [`OS.Process.exit`](../sig/OS_PROCESS.md#val-exit) or an uncaught exception, but not
> [`Posix.Process.exit`](../sig/POSIX_PROCESS.md#val-exit). An uncaught exception in a program that has other
> fibers left ([`Fiber`](../str/Fiber.md)) waits for no reader: a pipe or a terminal then
> gets what it has room for, a regular file all. The block of [`stdOut`](#val-stdout) is
> one that [`print`](#val-print) shares, so what a program writes with [`print`](#val-print) and what
> it writes to [`stdOut`](#val-stdout) come out in the order it wrote them.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the file cannot be opened.

<details><summary>Other implementations (1)</summary>

- **Poly/ML** &mdash; another reading of the specification: reports the qualified name ("TextIO.openIn"); the test takes the unqualified name, as MLton and SML/NJ do

</details>

<details><summary>Tests (11)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `creates-the-file` &middot; `truncates-an-existing-file` &middot; `truncates-at-open` &middot; `nothing-written` &middot; `Io-directory-does-not-exist` (raises) &middot; `Io-name` &middot; `Io-function` &middot; `Io-cause` &middot; `left-open-at-exit`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `holds-what-is-written` &middot; `empties-the-file`

</details>

### <a name="val-openappend"></a>`openAppend`

```sml
val openAppend : string -> outstream
```

`openAppend name` is a stream writing at the end of the file `name`, which it creates if it is not there.

**Raises** [`IO.Io`](../sig/IO.md#exn-io) if the file cannot be opened.

<details><summary>Other implementations (1)</summary>

- **Poly/ML** &mdash; another reading of the specification: reports the qualified name ("TextIO.openIn"); the test takes the unqualified name, as MLton and SML/NJ do

</details>

<details><summary>Tests (12)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `creates-the-file` &middot; `appends-to-an-existing-file` &middot; `keeps-the-contents` &middot; `three-times` &middot; `output1` &middot; `Io-directory-does-not-exist` (raises) &middot; `Io-name` &middot; `Io-function` &middot; `Io-cause` &middot; `Io-closed-stream` &middot; `random-pieces`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `adds-to-the-file`

</details>

### <a name="val-openstring"></a>`openString`

```sml
val openString : vector -> instream
```

`openString s` is a stream reading the characters of `s`, and no file.

**Example** `inputAll (openString "xyz") = "xyz"`

<details><summary>Other implementations (2)</summary>

- **MLton** &mdash; after input1, inputLine, lookahead, endOfStream or canInput, inputAll returns the rest of the stream without consuming it: the same elements are read again
- **SML/NJ** &mdash; inputAll (openString "") raises Io {cause = Div, ...}

</details>

<details><summary>Tests (13)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `inputAll` &middot; `empty` &middot; `empty-inputLine` &middot; `inputLine` &middot; `streams-are-independent` &middot; `every-character` &middot; `large` &middot; `inputAll-twice` &middot; `closeIn` &middot; `random-lines-*` &middot; `random-mix-of-operations-*` &middot; `random-mix-of-operations-large`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `reads-the-characters`

</details>

### <a name="val-stdin"></a>`stdIn`

```sml
val stdIn : instream
```

The standard input of the program.

<details><summary>Tests (6)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `inputLine-at-end-of-stream` &middot; `inputAll-at-end-of-stream` &middot; `input-at-end-of-stream` &middot; `input1-at-end-of-stream` &middot; `endOfStream`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `inputAll-at-end-of-stream`

</details>

### <a name="val-stdout"></a>`stdOut`

```sml
val stdOut : outstream
```

The standard output of the program.

<details><summary>Tests (3)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `output-and-flushOut` &middot; `is-the-stream-of-print`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `output-and-flushOut`

</details>

### <a name="val-stderr"></a>`stdErr`

```sml
val stdErr : outstream
```

The standard error of the program, which holds nothing back: its mode is `NO_BUF`.

<details><summary>Tests (2)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `output-and-flushOut`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `output-and-flushOut`

</details>

### <a name="val-print"></a>`print`

```sml
val print : vector -> unit
```

`print s` writes `s` to [`stdOut`](#val-stdout) and flushes it.

So each call is a write of the system's, and slow. A program that prints
much should use `output (stdOut, s)` and flush once: what it writes waits
in the stream's block, which is written when it is full, at a flush and
when the program ends. A buffered print is left for later. The [`print`](#val-print) of
the top-level environment is this one.

<details><summary>Tests (3)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `empty-string` &middot; `returns-unit`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `empty-string`

</details>

### <a name="val-scanstream"></a>`scanStream`

```sml
val scanStream : ((elem, StreamIO.instream) StringCvt.reader
                  -> ('a, StreamIO.instream) StringCvt.reader)
                 -> instream -> 'a option
```

`scanStream scan f` runs a scanner over `f` and moves `f` to where it stopped.

`scan` is a function of the shape that [`StringCvt`](../str/StringCvt.md) describes: it takes a
reader and reads from a source, here the functional stream underneath.

> **Reading** `TextIO.scanStream/moves-only-on-success`. By the
> implementation the page gives, the stream is moved to where the scanner
> stopped when it returns `SOME`, and not at all when it returns `NONE`,
> whatever the scanner read while trying.

**Example** `scanStream (Int.scan StringCvt.DEC) (openString " 42 rest") = SOME 42`

<details><summary>Tests (17)</summary>

For `TextIO`, in [tests/basis/textio.sml](../../../../tests/basis/textio.sml): `number-then-rest` &middot; `stops-before-the-first-other-character` &middot; `negative-number` &middot; `NONE-reads-nothing` &middot; `NONE-keeps-skipped-whitespace` &middot; `NONE-keeps-a-sign` &middot; `empty-file` &middot; `number-up-to-end-of-stream` &middot; `one-after-another` &middot; `then-inputLine` &middot; `own-scanner` &middot; `own-scanner-fails-at-end-of-stream` &middot; `lookahead-is-not-lost` &middot; `scanner-that-reads-nothing` &middot; `closed-stream` &middot; `large`

For `WideTextIO`, in [tests/basis/widetextio.sml](../../../../tests/basis/widetextio.sml): `scans-a-wide-string`

</details>

## See also

[`IMPERATIVE_IO`](../sig/IMPERATIVE_IO.md), [`TEXT_STREAM_IO`](../sig/TEXT_STREAM_IO.md), [`BIN_IO`](../sig/BIN_IO.md), [`STRING_CVT`](../sig/STRING_CVT.md),
[`OS_FILE_SYS`](../sig/OS_FILE_SYS.md)

---

<sub>Generated by runedoc from lib/basis/sig\_text\_io.sml; do not edit.</sub>
