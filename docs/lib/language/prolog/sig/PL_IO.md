# signature PL_IO

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 53 of 53 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_io\_sig.sml](../../../../../lib/language/prolog/runtime/pl_io_sig.sml) |

## Synopsis

```sml
signature PL_IO
structure PlIo : PL_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlIo`](../str/PlIo.md) | ISO/IEC 13211-1 Clauses 8.11-8.14 stream manager and term I/O (pl\_io\_sig.sml). | [lib/language/prolog/runtime/pl\_io.sml](../../../../../lib/language/prolog/runtime/pl_io.sml) |

ISO/IEC 13211-1 Clauses 8.11-8.14 stream manager, UTF-8 character/byte I/O,
and `read_term`/`write_term` integration (docs/plans/language/prolog.md, M11).

Manages standard streams (`user_input`, `user_output`, `user_error`),
disk file streams via [`BinIO`](../../../basis/str/BinIO.md), and repositionable in-memory string streams
keyed by integer ids represented in Prolog as `PlTerm.Blob (PlTerm.blobStream, id)`.
Supports full Unicode scalar values `0..0x10FFFF` via [`Utf8`](../../../unicode/str/Utf8.md), cycle-safe
`write_term`, and live-operator `read_term` via [`PlParser`](../str/PlParser.md) and [`PlPrint`](../str/PlPrint.md).

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Stream manager lifecycle](#stream-manager-lifecycle) &middot;
[Opening, closing, flushing, and positioning](#opening-closing-flushing-and-positioning) &middot;
[Byte and Unicode character I/O](#byte-and-unicode-character-io) &middot;
[Term I/O (\`read\_term\` and \`write\_term\`)](#term-io-readterm-and-writeterm)

## Interface

<pre>
signature PL_IO =
sig
  type <a href="#type-stream_id">stream_id</a> = int
  datatype <a href="#type-io_mode">io_mode</a> =
      <a href="#con-moderead">ModeRead</a>
    | <a href="#con-modewrite">ModeWrite</a>
    | <a href="#con-modeappend">ModeAppend</a>
  datatype <a href="#type-stream_type">stream_type</a> =
      <a href="#con-typetext">TypeText</a>
    | <a href="#con-typebinary">TypeBinary</a>
  datatype <a href="#type-eof_action">eof_action</a> =
      <a href="#con-eoferror">EofError</a>
    | <a href="#con-eofcode">EofCode</a>
    | <a href="#con-eofreset">EofReset</a>
  datatype <a href="#type-eof_state">eof_state</a> =
      <a href="#con-eofnot">EofNot</a>
    | <a href="#con-eofat">EofAt</a>
    | <a href="#con-eofpast">EofPast</a>
  type <a href="#type-position">position</a> = {
    <a href="#fld-position.byteoffset">byteOffset</a> : int,
    <a href="#fld-position.charcount">charCount</a> : int,
    <a href="#fld-position.linecount">lineCount</a> : int,
    <a href="#fld-position.linepos">linePos</a> : int
  }
  type <a href="#type-open_opts">open_opts</a> = {
    <a href="#fld-open_opts.streamtype">streamType</a> : stream_type,
    <a href="#fld-open_opts.alias">alias</a> : string option,
    <a href="#fld-open_opts.eofaction">eofAction</a> : eof_action,
    <a href="#fld-open_opts.reposition">reposition</a> : bool
  }
  datatype <a href="#type-stream_prop">stream_prop</a> =
      <a href="#con-propfilename">PropFileName</a> of string
    | <a href="#con-propmode">PropMode</a> of io_mode
    | <a href="#con-propinput">PropInput</a>
    | <a href="#con-propoutput">PropOutput</a>
    | <a href="#con-propalias">PropAlias</a> of string
    | <a href="#con-propposition">PropPosition</a> of position
    | <a href="#con-propendofstream">PropEndOfStream</a> of eof_state
    | <a href="#con-propeofaction">PropEofAction</a> of eof_action
    | <a href="#con-propreposition">PropReposition</a> of bool
    | <a href="#con-proptype">PropType</a> of stream_type
  type <a href="#type-read_result">read_result</a> = {
    <a href="#fld-read_result.term">term</a> : PlTerm.term,
    <a href="#fld-read_result.variables">variables</a> : PlTerm.term list,
    <a href="#fld-read_result.variablenames">variableNames</a> : (string * PlTerm.term) list,
    <a href="#fld-read_result.singletons">singletons</a> : (string * PlTerm.term) list
  }
  type <a href="#type-write_opts">write_opts</a> = {
    <a href="#fld-write_opts.quoted">quoted</a> : bool,
    <a href="#fld-write_opts.ignoreops">ignoreOps</a> : bool,
    <a href="#fld-write_opts.numbervars">numbervars</a> : bool,
    <a href="#fld-write_opts.maxdepth">maxDepth</a> : int option,
    <a href="#fld-write_opts.variablenames">variableNames</a> : (string * PlTerm.term) list,
    <a href="#fld-write_opts.optable">opTable</a> : PlOp.table
  }
  type <a href="#type-state">state</a>
  exception <a href="#exn-ioerror">IoError</a> of PlTerm.term
  val <a href="#val-defaultopenopts">defaultOpenOpts</a> : open_opts
  val <a href="#val-defaultwriteopts">defaultWriteOpts</a> : write_opts
  val <a href="#val-create">create</a> : unit -&gt; state
  val <a href="#val-userinputid">userInputId</a> : stream_id
  val <a href="#val-useroutputid">userOutputId</a> : stream_id
  val <a href="#val-usererrorid">userErrorId</a> : stream_id
  val <a href="#val-streamterm">streamTerm</a> : stream_id -&gt; PlTerm.term
  val <a href="#val-currentinput">currentInput</a> : state -&gt; stream_id
  val <a href="#val-currentoutput">currentOutput</a> : state -&gt; stream_id
  val <a href="#val-setcurrentinput">setCurrentInput</a> : PlTerm.state * state * stream_id -&gt; unit
  val <a href="#val-setcurrentoutput">setCurrentOutput</a> : PlTerm.state * state * stream_id -&gt; unit
  val <a href="#val-resolvestream">resolveStream</a> : PlTerm.state * state * PlTerm.term * string -&gt; stream_id
  val <a href="#val-allstreams">allStreams</a> : state -&gt; stream_id list
  val <a href="#val-openfile">openFile</a> : PlTerm.state * state * string * io_mode * open_opts -&gt; stream_id
  val <a href="#val-openstringin">openStringIn</a> : PlTerm.state * state * string * open_opts -&gt; stream_id
  val <a href="#val-openstringout">openStringOut</a> : PlTerm.state * state * open_opts -&gt; stream_id
  val <a href="#val-getstringout">getStringOut</a> : state * stream_id -&gt; string
  val <a href="#val-close">close</a> : PlTerm.state * state * stream_id * bool -&gt; unit
  val <a href="#val-flushoutput">flushOutput</a> : PlTerm.state * state * stream_id -&gt; unit
  val <a href="#val-flushall">flushAll</a> : state -&gt; unit
  val <a href="#val-atendofstream">atEndOfStream</a> : PlTerm.state * state * stream_id -&gt; eof_state
  val <a href="#val-getposition">getPosition</a> : PlTerm.state * state * stream_id -&gt; position
  val <a href="#val-setposition">setPosition</a> : PlTerm.state * state * stream_id * position -&gt; unit
  val <a href="#val-streamproperties">streamProperties</a> : PlTerm.state * state * stream_id -&gt; stream_prop list
  val <a href="#val-positiontoterm">positionToTerm</a> : PlTerm.state * position -&gt; PlTerm.term
  val <a href="#val-termtoposition">termToPosition</a> : PlTerm.state * PlTerm.term * string -&gt; position
  val <a href="#val-getbyte">getByte</a> : PlTerm.state * state * stream_id -&gt; int
  val <a href="#val-peekbyte">peekByte</a> : PlTerm.state * state * stream_id -&gt; int
  val <a href="#val-putbyte">putByte</a> : PlTerm.state * state * stream_id * int -&gt; unit
  val <a href="#val-getcode">getCode</a> : PlTerm.state * state * stream_id -&gt; int
  val <a href="#val-peekcode">peekCode</a> : PlTerm.state * state * stream_id -&gt; int
  val <a href="#val-getchar">getChar</a> : PlTerm.state * state * stream_id -&gt; string
  val <a href="#val-peekchar">peekChar</a> : PlTerm.state * state * stream_id -&gt; string
  val <a href="#val-putcode">putCode</a> : PlTerm.state * state * stream_id * int -&gt; unit
  val <a href="#val-putchar">putChar</a> : PlTerm.state * state * stream_id * string -&gt; unit
  val <a href="#val-putstring">putString</a> : PlTerm.state * state * stream_id * string -&gt; unit
  val <a href="#val-asttoterm">astToTerm</a> : PlTerm.state * PlAst.term -&gt; read_result
  val <a href="#val-termtoast">termToAst</a> : PlTerm.state * PlTerm.term * write_opts -&gt; PlAst.term
  val <a href="#val-formatterm">formatTerm</a> : PlTerm.state * PlTerm.term * write_opts -&gt; string
  val <a href="#val-readterm">readTerm</a> : PlTerm.state * state * stream_id * PlParser.state -&gt; read_result
  val <a href="#val-writeterm">writeTerm</a> : PlTerm.state * state * stream_id * PlTerm.term * write_opts -&gt; unit
end
</pre>

## Types and exceptions

### <a name="type-stream_id"></a>`stream_id`

```sml
type stream_id = int
```

Unique integer identifier of a stream entry in a [`state`](#type-state).

### <a name="type-io_mode"></a>`io_mode`

```sml
datatype io_mode =
    ModeRead
  | ModeWrite
  | ModeAppend
```

Open mode of a stream (`open/3,4`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-moderead"></a>`ModeRead` |  | input stream |
| <a name="con-modewrite"></a>`ModeWrite` |  | output stream, truncating or creating the target |
| <a name="con-modeappend"></a>`ModeAppend` |  | output stream, appending to the end |

### <a name="type-stream_type"></a>`stream_type`

```sml
datatype stream_type =
    TypeText
  | TypeBinary
```

Element representation of a stream.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typetext"></a>`TypeText` |  | UTF-8 encoded Unicode character stream |
| <a name="con-typebinary"></a>`TypeBinary` |  | raw octet (`0..255`) stream |

### <a name="type-eof_action"></a>`eof_action`

```sml
datatype eof_action =
    EofError
  | EofCode
  | EofReset
```

Behavior on reading past end-of-stream ([`eof_action`](#type-eof_action) option).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eoferror"></a>`EofError` |  | throw `permission_error(input, past_end_of_stream, S)` |
| <a name="con-eofcode"></a>`EofCode` |  | return `-1` / `end_of_file` repeatedly |
| <a name="con-eofreset"></a>`EofReset` |  | reset end-of-stream state and retry |

### <a name="type-eof_state"></a>`eof_state`

```sml
datatype eof_state =
    EofNot
  | EofAt
  | EofPast
```

Current end-of-stream position state (`end_of_stream` property).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eofnot"></a>`EofNot` |  | data may still be available |
| <a name="con-eofat"></a>`EofAt` |  | positioned directly at end-of-stream |
| <a name="con-eofpast"></a>`EofPast` |  | a read has already moved past end-of-stream |

### <a name="type-position"></a>`position`

```sml
type position = {
  byteOffset : int,
  charCount : int,
  lineCount : int,
  linePos : int
}
```

Stream position snapshot tracking byte offset, character count, and line/column.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-position.byteoffset"></a>`byteOffset` | `int` | 0-based byte offset from start of stream |
| <a name="fld-position.charcount"></a>`charCount` | `int` | 0-based count of characters or bytes processed |
| <a name="fld-position.linecount"></a>`lineCount` | `int` | 1-based line number |
| <a name="fld-position.linepos"></a>`linePos` | `int` | 0-based character offset on the current line |

### <a name="type-open_opts"></a>`open_opts`

```sml
type open_opts = {
  streamType : stream_type,
  alias : string option,
  eofAction : eof_action,
  reposition : bool
}
```

Options for opening a stream (`open/4`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-open_opts.streamtype"></a>`streamType` | `stream_type` |  |
| <a name="fld-open_opts.alias"></a>`alias` | `string option` |  |
| <a name="fld-open_opts.eofaction"></a>`eofAction` | `eof_action` |  |
| <a name="fld-open_opts.reposition"></a>`reposition` | `bool` |  |

### <a name="type-stream_prop"></a>`stream_prop`

```sml
datatype stream_prop =
    PropFileName of string
  | PropMode of io_mode
  | PropInput
  | PropOutput
  | PropAlias of string
  | PropPosition of position
  | PropEndOfStream of eof_state
  | PropEofAction of eof_action
  | PropReposition of bool
  | PropType of stream_type
```

ISO stream property returned by [`streamProperties`](#val-streamproperties).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-propfilename"></a>`PropFileName` | `string` |  |
| <a name="con-propmode"></a>`PropMode` | `io_mode` |  |
| <a name="con-propinput"></a>`PropInput` |  |  |
| <a name="con-propoutput"></a>`PropOutput` |  |  |
| <a name="con-propalias"></a>`PropAlias` | `string` |  |
| <a name="con-propposition"></a>`PropPosition` | `position` |  |
| <a name="con-propendofstream"></a>`PropEndOfStream` | `eof_state` |  |
| <a name="con-propeofaction"></a>`PropEofAction` | `eof_action` |  |
| <a name="con-propreposition"></a>`PropReposition` | `bool` |  |
| <a name="con-proptype"></a>`PropType` | `stream_type` |  |

### <a name="type-read_result"></a>`read_result`

```sml
type read_result = {
  term : PlTerm.term,
  variables : PlTerm.term list,
  variableNames : (string * PlTerm.term) list,
  singletons : (string * PlTerm.term) list
}
```

Result of reading one Prolog term via [`readTerm`](#val-readterm).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_result.term"></a>`term` | `PlTerm.term` | parsed term, or `end_of_file` atom |
| <a name="fld-read_result.variables"></a>`variables` | `PlTerm.term list` | distinct variables in occurrence order |
| <a name="fld-read_result.variablenames"></a>`variableNames` | `(string * PlTerm.term) list` | named `Name = Var` bindings |
| <a name="fld-read_result.singletons"></a>`singletons` | `(string * PlTerm.term) list` | named non-underscore singleton bindings |

### <a name="type-write_opts"></a>`write_opts`

```sml
type write_opts = {
  quoted : bool,
  ignoreOps : bool,
  numbervars : bool,
  maxDepth : int option,
  variableNames : (string * PlTerm.term) list,
  opTable : PlOp.table
}
```

Options for formatting and writing a Prolog term (`write_term/2,3`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_opts.quoted"></a>`quoted` | `bool` |  |
| <a name="fld-write_opts.ignoreops"></a>`ignoreOps` | `bool` |  |
| <a name="fld-write_opts.numbervars"></a>`numbervars` | `bool` |  |
| <a name="fld-write_opts.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-write_opts.variablenames"></a>`variableNames` | `(string * PlTerm.term) list` |  |
| <a name="fld-write_opts.optable"></a>`opTable` | `PlOp.table` |  |

### <a name="type-state"></a>`state`

```sml
type state
```

Mutable stream manager holding open streams, aliases, and current streams.

### <a name="exn-ioerror"></a>`IoError`

```sml
exception IoError of PlTerm.term
```

Raised on any ISO I/O, stream, permission, representation, or syntax error,
carrying the ISO `error(ErrorTerm, ImpDef)` term.

## Stream manager lifecycle

### <a name="val-defaultopenopts"></a>`defaultOpenOpts`

```sml
val defaultOpenOpts : open_opts
```

Default `open/4` options: text stream, no alias, [`EofCode`](#con-eofcode), repositionable.

### <a name="val-defaultwriteopts"></a>`defaultWriteOpts`

```sml
val defaultWriteOpts : write_opts
```

Default `write_term/3` options: unquoted, operators active, [`PlOp.iso`](../sig/PL_OP.md#val-iso).

### <a name="val-create"></a>`create`

```sml
val create : unit -> state
```

`create ()` creates a fresh stream manager with `user_input`, `user_output`,
and `user_error` registered.

### <a name="val-userinputid"></a>`userInputId`

```sml
val userInputId : stream_id
```

[`userInputId`](#val-userinputid) is the reserved stream id (`0`) of `user_input`.

### <a name="val-useroutputid"></a>`userOutputId`

```sml
val userOutputId : stream_id
```

[`userOutputId`](#val-useroutputid) is the reserved stream id (`1`) of `user_output`.

### <a name="val-usererrorid"></a>`userErrorId`

```sml
val userErrorId : stream_id
```

[`userErrorId`](#val-usererrorid) is the reserved stream id (`2`) of `user_error`.

### <a name="val-streamterm"></a>`streamTerm`

```sml
val streamTerm : stream_id -> PlTerm.term
```

`streamTerm id` wraps stream id `id` as `PlTerm.Blob (PlTerm.blobStream, id)`.

### <a name="val-currentinput"></a>`currentInput`

```sml
val currentInput : state -> stream_id
```

`currentInput io` returns the stream id of the current input stream.

### <a name="val-currentoutput"></a>`currentOutput`

```sml
val currentOutput : state -> stream_id
```

`currentOutput io` returns the stream id of the current output stream.

### <a name="val-setcurrentinput"></a>`setCurrentInput`

```sml
val setCurrentInput : PlTerm.state * state * stream_id -> unit
```

`setCurrentInput (plSt, io, id)` sets the current input stream to open input stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed or not an input stream.

### <a name="val-setcurrentoutput"></a>`setCurrentOutput`

```sml
val setCurrentOutput : PlTerm.state * state * stream_id -> unit
```

`setCurrentOutput (plSt, io, id)` sets the current output stream to open output stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed or not an output stream.

### <a name="val-resolvestream"></a>`resolveStream`

```sml
val resolveStream : PlTerm.state * state * PlTerm.term * string -> stream_id
```

`resolveStream (plSt, io, term, ctx)` resolves a stream handle blob or alias atom to its [`stream_id`](#type-stream_id).

**Raises** [`IoError`](#exn-ioerror) on unbound variable, wrong type, or unknown/closed stream.

### <a name="val-allstreams"></a>`allStreams`

```sml
val allStreams : state -> stream_id list
```

`allStreams io` lists all currently open stream ids in ascending order.

## Opening, closing, flushing, and positioning

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : PlTerm.state * state * string * io_mode * open_opts -> stream_id
```

`openFile (plSt, io, path, mode, opts)` opens disk file `path` and returns its stream id.

**Raises** [`IoError`](#exn-ioerror) if the file cannot be opened or the alias is already in use.

### <a name="val-openstringin"></a>`openStringIn`

```sml
val openStringIn : PlTerm.state * state * string * open_opts -> stream_id
```

`openStringIn (plSt, io, content, opts)` opens a repositionable in-memory input stream over `content`.

**Raises** [`IoError`](#exn-ioerror) if the requested alias is already in use.

### <a name="val-openstringout"></a>`openStringOut`

```sml
val openStringOut : PlTerm.state * state * open_opts -> stream_id
```

`openStringOut (plSt, io, opts)` opens a repositionable in-memory output stream.

**Raises** [`IoError`](#exn-ioerror) if the requested alias is already in use.

### <a name="val-getstringout"></a>`getStringOut`

```sml
val getStringOut : state * stream_id -> string
```

`getStringOut (io, id)` returns the accumulated bytes of in-memory output stream `id`.

**Raises** [`Subscript`](../../../basis/sig/GENERAL.md#exn-subscript) if `id` is not an in-memory output stream.

### <a name="val-close"></a>`close`

```sml
val close : PlTerm.state * state * stream_id * bool -> unit
```

`close (plSt, io, id, force)` closes stream `id` and frees its aliases.

Standard streams (`user_input`, `user_output`, `user_error`) remain open per ISO 8.11.6.
Raises: [`IoError`](#exn-ioerror) if `id` does not exist or fails to flush when `force = false`.

### <a name="val-flushoutput"></a>`flushOutput`

```sml
val flushOutput : PlTerm.state * state * stream_id -> unit
```

`flushOutput (plSt, io, id)` flushes buffered output on stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed or not an output stream.

### <a name="val-flushall"></a>`flushAll`

```sml
val flushAll : state -> unit
```

`flushAll io` flushes all open output streams, ignoring errors.

### <a name="val-atendofstream"></a>`atEndOfStream`

```sml
val atEndOfStream : PlTerm.state * state * stream_id -> eof_state
```

`atEndOfStream (plSt, io, id)` inspects the [`eof_state`](#type-eof_state) of input stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed or not an input stream.

### <a name="val-getposition"></a>`getPosition`

```sml
val getPosition : PlTerm.state * state * stream_id -> position
```

`getPosition (plSt, io, id)` returns the current [`position`](#type-position) of stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed.

### <a name="val-setposition"></a>`setPosition`

```sml
val setPosition : PlTerm.state * state * stream_id * position -> unit
```

`setPosition (plSt, io, id, pos)` seeks repositionable stream `id` to `pos`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed or not repositionable.

### <a name="val-streamproperties"></a>`streamProperties`

```sml
val streamProperties : PlTerm.state * state * stream_id -> stream_prop list
```

`streamProperties (plSt, io, id)` returns all ISO properties of open stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed.

### <a name="val-positiontoterm"></a>`positionToTerm`

```sml
val positionToTerm : PlTerm.state * position -> PlTerm.term
```

`positionToTerm (plSt, pos)` encodes `pos` as `'$stream_position'(Chars, Line, Col, Byte)`.

### <a name="val-termtoposition"></a>`termToPosition`

```sml
val termToPosition : PlTerm.state * PlTerm.term * string -> position
```

`termToPosition (plSt, term, ctx)` decodes a stream position term back to [`position`](#type-position).

**Raises** [`IoError`](#exn-ioerror) if `term` is unbound or not a valid stream position term.

## Byte and Unicode character I/O

### <a name="val-getbyte"></a>`getByte`

```sml
val getByte : PlTerm.state * state * stream_id -> int
```

`getByte (plSt, io, id)` reads one byte (`0..255`) or `~1` at EOF from binary input stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed, not binary input, or past EOF under [`EofError`](#con-eoferror).

### <a name="val-peekbyte"></a>`peekByte`

```sml
val peekByte : PlTerm.state * state * stream_id -> int
```

`peekByte (plSt, io, id)` peeks the next byte (`0..255`) or `~1` at EOF without consuming it.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed, not binary input, or past EOF under [`EofError`](#con-eoferror).

### <a name="val-putbyte"></a>`putByte`

```sml
val putByte : PlTerm.state * state * stream_id * int -> unit
```

`putByte (plSt, io, id, b)` writes byte `b` (`0..255`) to binary output stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed, not binary output, or `b` is outside `0..255`.

### <a name="val-getcode"></a>`getCode`

```sml
val getCode : PlTerm.state * state * stream_id -> int
```

`getCode (plSt, io, id)` reads one Unicode scalar code point or `~1` at EOF from text input `id`.

**Raises** [`IoError`](#exn-ioerror) on closed/non-text stream, invalid UTF-8, or past EOF under [`EofError`](#con-eoferror).

### <a name="val-peekcode"></a>`peekCode`

```sml
val peekCode : PlTerm.state * state * stream_id -> int
```

`peekCode (plSt, io, id)` peeks the next Unicode scalar code point or `~1` without consuming it.

**Raises** [`IoError`](#exn-ioerror) on closed/non-text stream, invalid UTF-8, or past EOF under [`EofError`](#con-eoferror).

### <a name="val-getchar"></a>`getChar`

```sml
val getChar : PlTerm.state * state * stream_id -> string
```

`getChar (plSt, io, id)` reads one UTF-8 character string or `"end_of_file"` from text input `id`.

**Raises** [`IoError`](#exn-ioerror) on closed/non-text stream, invalid UTF-8, or past EOF under [`EofError`](#con-eoferror).

### <a name="val-peekchar"></a>`peekChar`

```sml
val peekChar : PlTerm.state * state * stream_id -> string
```

`peekChar (plSt, io, id)` peeks the next UTF-8 character string or `"end_of_file"` without consuming it.

**Raises** [`IoError`](#exn-ioerror) on closed/non-text stream, invalid UTF-8, or past EOF under [`EofError`](#con-eoferror).

### <a name="val-putcode"></a>`putCode`

```sml
val putCode : PlTerm.state * state * stream_id * int -> unit
```

`putCode (plSt, io, id, cp)` encodes and writes Unicode scalar `cp` to text output stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is not text output or `cp` is not a Unicode scalar value.

### <a name="val-putchar"></a>`putChar`

```sml
val putChar : PlTerm.state * state * stream_id * string -> unit
```

`putChar (plSt, io, id, ch)` writes single-character string `ch` to text output stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is not text output or `ch` is not a single Unicode scalar.

### <a name="val-putstring"></a>`putString`

```sml
val putString : PlTerm.state * state * stream_id * string -> unit
```

`putString (plSt, io, id, s)` writes UTF-8 text string `s` to text output stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed or not text output.

## Term I/O (\`read\_term\` and \`write\_term\`)

### <a name="val-asttoterm"></a>`astToTerm`

```sml
val astToTerm : PlTerm.state * PlAst.term -> read_result
```

`astToTerm (plSt, ast)` converts a parsed [`PlAst.term`](../sig/PL_AST.md#type-term) to a [`PlTerm.term`](../sig/PL_TERM.md#type-term) with variable tables.

### <a name="val-termtoast"></a>`termToAst`

```sml
val termToAst : PlTerm.state * PlTerm.term * write_opts -> PlAst.term
```

`termToAst (plSt, term, opts)` converts a [`PlTerm.term`](../sig/PL_TERM.md#type-term) to a [`PlAst.term`](../sig/PL_AST.md#type-term) safely on cyclic terms.

### <a name="val-formatterm"></a>`formatTerm`

```sml
val formatTerm : PlTerm.state * PlTerm.term * write_opts -> string
```

`formatTerm (plSt, term, opts)` formats `term` as a Prolog string under `opts`, handling cycles.

### <a name="val-readterm"></a>`readTerm`

```sml
val readTerm : PlTerm.state * state * stream_id * PlParser.state -> read_result
```

`readTerm (plSt, io, id, parserState)` reads and parses the next Prolog term from text input `id`.

**Raises** [`IoError`](#exn-ioerror) on stream, permission, or ISO syntax errors.

### <a name="val-writeterm"></a>`writeTerm`

```sml
val writeTerm : PlTerm.state * state * stream_id * PlTerm.term * write_opts -> unit
```

`writeTerm (plSt, io, id, term, opts)` formats and writes `term` to text output stream `id`.

**Raises** [`IoError`](#exn-ioerror) if `id` is closed or not text output.

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_io\_sig.sml; do not edit.</sub>
