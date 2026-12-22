# signature CL_STREAM

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_STREAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 69 of 69 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_stream\_sig.sml](../../../../../lib/language/lisp/runtime/cl_stream_sig.sml) |

## Synopsis

```sml
signature CL_STREAM
structure ClStream :> CL_STREAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClStream`](../str/ClStream.md) | All 7 ANSI Common Lisp stream classes and core I/O ([`CL_STREAM`](CL_STREAM.md)). | [lib/language/lisp/runtime/cl\_stream.sml](../../../../../lib/language/lisp/runtime/cl_stream.sml) |

All 7 ANSI Common Lisp stream classes (`FILE-STREAM`, `STRING-STREAM`,
`SYNONYM-STREAM`, `BROADCAST-STREAM`, `CONCATENATED-STREAM`,
`TWO-WAY-STREAM`, `ECHO-STREAM`), Gray stream hook, and core I/O
operations (docs/plans/language/lisp.md, M7, M22).

## Contents

[Standard streams and lifecycle](#standard-streams-and-lifecycle) &middot;
[Stream constructors and lifecycle](#stream-constructors-and-lifecycle) &middot;
[Composite stream accessors](#composite-stream-accessors) &middot;
[Predicates and stream properties](#predicates-and-stream-properties) &middot;
[Character and binary I/O](#character-and-binary-io) &middot;
[Simple runtime diagnostic value formatter](#simple-runtime-diagnostic-value-formatter) &middot;
[Fast M6 reader/printer interfaces](#fast-m6-readerprinter-interfaces)

## Interface

<pre>
signature CL_STREAM =
sig
  val <a href="#val-stdinstream">stdInStream</a> : ClVal.cl_stream
  val <a href="#val-stdoutstream">stdOutStream</a> : ClVal.cl_stream
  val <a href="#val-stderrstream">stdErrStream</a> : ClVal.cl_stream
  val <a href="#val-resetstandardstreams">resetStandardStreams</a> : unit -&gt; unit
  val <a href="#val-currentstandardinput">currentStandardInput</a> : unit -&gt; ClVal.cl_stream
  val <a href="#val-currentstandardoutput">currentStandardOutput</a> : unit -&gt; ClVal.cl_stream
  val <a href="#val-currenterroroutput">currentErrorOutput</a> : unit -&gt; ClVal.cl_stream
  val <a href="#val-currenttraceoutput">currentTraceOutput</a> : unit -&gt; ClVal.cl_stream
  val <a href="#val-currentterminalio">currentTerminalIo</a> : unit -&gt; ClVal.cl_stream
  val <a href="#val-currentdebugio">currentDebugIo</a> : unit -&gt; ClVal.cl_stream
  val <a href="#val-currentqueryio">currentQueryIo</a> : unit -&gt; ClVal.cl_stream
  val <a href="#val-openfilestream">openFileStream</a> : string * ClVal.stream_dir * bool * string * string -&gt; ClVal.cl_stream
  val <a href="#val-openfilestreamopts">openFileStreamOpts</a> : {
    <a href="#fld-openfilestreamopts.path">path</a> : string,
    <a href="#fld-openfilestreamopts.dir">dir</a> : ClVal.stream_dir,
    <a href="#fld-openfilestreamopts.elembits">elemBits</a> : int,
    <a href="#fld-openfilestreamopts.signedp">signedP</a> : bool,
    <a href="#fld-openfilestreamopts.elemcharp">elemCharP</a> : bool,
    <a href="#fld-openfilestreamopts.ifexists">ifExists</a> : string,
    <a href="#fld-openfilestreamopts.ifdoesnotexist">ifDoesNotExist</a> : string,
    <a href="#fld-openfilestreamopts.externalformat">externalFormat</a> : string
  } -&gt; ClVal.cl_stream option
  val <a href="#val-makestringinputstream">makeStringInputStream</a> : string * int * int option -&gt; ClVal.cl_stream
  val <a href="#val-makestringoutputstream">makeStringOutputStream</a> : unit -&gt; ClVal.cl_stream
  val <a href="#val-makestringoutputstreamwithtype">makeStringOutputStreamWithType</a> : ClVal.cl_val -&gt; ClVal.cl_stream
  val <a href="#val-getoutputstreamstring">getOutputStreamString</a> : ClVal.cl_stream -&gt; string
  val <a href="#val-makesynonymstream">makeSynonymStream</a> : ClVal.cl_val ClSym.cell -&gt; ClVal.cl_stream
  val <a href="#val-makebroadcaststream">makeBroadcastStream</a> : ClVal.cl_stream list -&gt; ClVal.cl_stream
  val <a href="#val-makeconcatenatedstream">makeConcatenatedStream</a> : ClVal.cl_stream list -&gt; ClVal.cl_stream
  val <a href="#val-maketwowaystream">makeTwoWayStream</a> : ClVal.cl_stream * ClVal.cl_stream -&gt; ClVal.cl_stream
  val <a href="#val-makeechostream">makeEchoStream</a> : ClVal.cl_stream * ClVal.cl_stream -&gt; ClVal.cl_stream
  val <a href="#val-closestream">closeStream</a> : ClVal.cl_stream * bool -&gt; bool
  val <a href="#val-synonymstreamsymbol">synonymStreamSymbol</a> : ClVal.cl_stream -&gt; ClVal.cl_val
  val <a href="#val-broadcaststreamstreams">broadcastStreamStreams</a> : ClVal.cl_stream -&gt; ClVal.cl_stream list
  val <a href="#val-concatenatedstreamstreams">concatenatedStreamStreams</a> : ClVal.cl_stream -&gt; ClVal.cl_stream list
  val <a href="#val-twowaystreaminputstream">twoWayStreamInputStream</a> : ClVal.cl_stream -&gt; ClVal.cl_stream
  val <a href="#val-twowaystreamoutputstream">twoWayStreamOutputStream</a> : ClVal.cl_stream -&gt; ClVal.cl_stream
  val <a href="#val-echostreaminputstream">echoStreamInputStream</a> : ClVal.cl_stream -&gt; ClVal.cl_stream
  val <a href="#val-echostreamoutputstream">echoStreamOutputStream</a> : ClVal.cl_stream -&gt; ClVal.cl_stream
  val <a href="#val-inputstreamp">inputStreamP</a> : ClVal.cl_stream -&gt; bool
  val <a href="#val-outputstreamp">outputStreamP</a> : ClVal.cl_stream -&gt; bool
  val <a href="#val-openstreamp">openStreamP</a> : ClVal.cl_stream -&gt; bool
  val <a href="#val-interactivestreamp">interactiveStreamP</a> : ClVal.cl_stream -&gt; bool
  val <a href="#val-streamelementtype">streamElementType</a> : ClVal.cl_stream -&gt; ClVal.cl_val
  val <a href="#val-streamexternalformat">streamExternalFormat</a> : ClVal.cl_stream -&gt; ClVal.cl_val
  val <a href="#val-filelength">fileLength</a> : ClVal.cl_stream -&gt; IntInf.int option
  val <a href="#val-filepositionget">filePositionGet</a> : ClVal.cl_stream -&gt; IntInf.int option
  val <a href="#val-filepositionset">filePositionSet</a> : ClVal.cl_stream * ClVal.cl_val -&gt; bool
  val <a href="#val-filestringlength">fileStringLength</a> : ClVal.cl_stream * ClVal.cl_val -&gt; IntInf.int option
  val <a href="#val-readchar">readChar</a> : ClVal.cl_stream -&gt; int option
  val <a href="#val-readcharnohang">readCharNoHang</a> : ClVal.cl_stream -&gt; {<a href="#fld-readcharnohang.eof">eof</a> : bool, <a href="#fld-readcharnohang.ch">ch</a> : int option}
  val <a href="#val-unreadchar">unreadChar</a> : int * ClVal.cl_stream -&gt; unit
  val <a href="#val-peekchar">peekChar</a> : ClVal.cl_val * ClVal.cl_stream -&gt; int option
  val <a href="#val-readline">readLine</a> : ClVal.cl_stream -&gt; (string * bool) option
  val <a href="#val-listen">listen</a> : ClVal.cl_stream -&gt; bool
  val <a href="#val-clearinput">clearInput</a> : ClVal.cl_stream -&gt; unit
  val <a href="#val-writechar">writeChar</a> : int * ClVal.cl_stream -&gt; unit
  val <a href="#val-writestring">writeString</a> : string * ClVal.cl_stream -&gt; unit
  val <a href="#val-writeline">writeLine</a> : string * ClVal.cl_stream -&gt; unit
  val <a href="#val-terpri">terpri</a> : ClVal.cl_stream -&gt; unit
  val <a href="#val-freshline">freshLine</a> : ClVal.cl_stream -&gt; bool
  val <a href="#val-finishoutput">finishOutput</a> : ClVal.cl_stream -&gt; unit
  val <a href="#val-forceoutput">forceOutput</a> : ClVal.cl_stream -&gt; unit
  val <a href="#val-clearoutput">clearOutput</a> : ClVal.cl_stream -&gt; unit
  val <a href="#val-readbyte">readByte</a> : ClVal.cl_stream -&gt; Word8.word option
  val <a href="#val-writebyte">writeByte</a> : Word8.word * ClVal.cl_stream -&gt; unit
  val <a href="#val-readbyteint">readByteInt</a> : ClVal.cl_stream -&gt; IntInf.int option
  val <a href="#val-writebyteint">writeByteInt</a> : IntInf.int * ClVal.cl_stream -&gt; unit
  val <a href="#val-formatsimple">formatSimple</a> : ClVal.cl_val -&gt; string
  type <a href="#type-gray_read_ops">gray_read_ops</a> = {
    <a href="#fld-gray_read_ops.readchar">readChar</a> : unit -&gt; int option,
    <a href="#fld-gray_read_ops.unreadchar">unreadChar</a> : int -&gt; unit,
    <a href="#fld-gray_read_ops.peekchar">peekChar</a> : unit -&gt; int option
  }
  type <a href="#type-gray_read_ops_hook">gray_read_ops_hook</a> = exn -&gt; gray_read_ops option
  val <a href="#val-grayreadopshook">grayReadOpsHook</a> : gray_read_ops_hook ref
  type <a href="#type-readtable_whitespace_hook">readtable_whitespace_hook</a> = int -&gt; bool
  val <a href="#val-readtablewhitespacehook">readtableWhitespaceHook</a> : readtable_whitespace_hook ref
  datatype <a href="#type-raw_char_source">raw_char_source</a> =
    <a href="#con-rawbytes">RawBytes</a> of {
      <a href="#fld-rawbytes.buf">buf</a> : Word8Vector.vector ref,
      <a href="#fld-rawbytes.pos">pos</a> : int ref,
      <a href="#fld-rawbytes.unread">unread</a> : int list ref,
      <a href="#fld-rawbytes.latin1">latin1</a> : bool,
      <a href="#fld-rawbytes.refill">refill</a> : unit -&gt; bool,
      <a href="#fld-rawbytes.readslow">readSlow</a> : unit -&gt; int option,
      <a href="#fld-rawbytes.unreadslow">unreadSlow</a> : int -&gt; unit
    }
  | <a href="#con-rawcodearray">RawCodeArray</a> of {
      <a href="#fld-rawcodearray.codes">codes</a> : int array,
      <a href="#fld-rawcodearray.cursor">cursor</a> : int ref,
      <a href="#fld-rawcodearray.endidx">endIdx</a> : int,
      <a href="#fld-rawcodearray.unread">unread</a> : int list ref
    }
  | <a href="#con-rawcallbacks">RawCallbacks</a> of {
      <a href="#fld-rawcallbacks.readchar">readChar</a> : unit -&gt; int option,
      <a href="#fld-rawcallbacks.unreadchar">unreadChar</a> : int -&gt; unit,
      <a href="#fld-rawcallbacks.peekchar">peekChar</a> : unit -&gt; int option
    }
  val <a href="#val-openrawcharsource">openRawCharSource</a> : ClVal.cl_stream -&gt; raw_char_source
  val <a href="#val-streamcolumn">streamColumn</a> : ClVal.cl_stream -&gt; int
  val <a href="#val-writeobjectfast">writeObjectFast</a> : {
    <a href="#fld-writeobjectfast.obj">obj</a> : ClVal.cl_val,
    <a href="#fld-writeobjectfast.escape">escape</a> : bool,
    <a href="#fld-writeobjectfast.readably">readably</a> : bool,
    <a href="#fld-writeobjectfast.base">base</a> : int,
    <a href="#fld-writeobjectfast.radix">radix</a> : bool,
    <a href="#fld-writeobjectfast.casemode">caseMode</a> : string,
    <a href="#fld-writeobjectfast.level">level</a> : int option,
    <a href="#fld-writeobjectfast.length">length</a> : int option,
    <a href="#fld-writeobjectfast.array">array</a> : bool,
    <a href="#fld-writeobjectfast.gensym">gensym</a> : bool,
    <a href="#fld-writeobjectfast.defaultfloat">defaultFloat</a> : string,
    <a href="#fld-writeobjectfast.readbase">readBase</a> : int,
    <a href="#fld-writeobjectfast.curpkg">curPkg</a> : ClPackage.package option
  } -&gt; string option
end
</pre>

## Standard streams and lifecycle

### <a name="val-stdinstream"></a>`stdInStream`

```sml
val stdInStream : ClVal.cl_stream
```

Global `*STANDARD-INPUT*` stream value.

### <a name="val-stdoutstream"></a>`stdOutStream`

```sml
val stdOutStream : ClVal.cl_stream
```

Global `*STANDARD-OUTPUT*` stream value.

### <a name="val-stderrstream"></a>`stdErrStream`

```sml
val stdErrStream : ClVal.cl_stream
```

Global `*ERROR-OUTPUT*` stream value.

### <a name="val-resetstandardstreams"></a>`resetStandardStreams`

```sml
val resetStandardStreams : unit -> unit
```

`resetStandardStreams ()` resets standard stream symbols in [`ClVal.symRegistry`](../sig/CL_VAL.md#val-symregistry).

### <a name="val-currentstandardinput"></a>`currentStandardInput`

```sml
val currentStandardInput : unit -> ClVal.cl_stream
```

`currentStandardInput ()` resolves the active `*STANDARD-INPUT*` stream.

### <a name="val-currentstandardoutput"></a>`currentStandardOutput`

```sml
val currentStandardOutput : unit -> ClVal.cl_stream
```

`currentStandardOutput ()` resolves the active `*STANDARD-OUTPUT*` stream.

### <a name="val-currenterroroutput"></a>`currentErrorOutput`

```sml
val currentErrorOutput : unit -> ClVal.cl_stream
```

`currentErrorOutput ()` resolves the active `*ERROR-OUTPUT*` stream.

### <a name="val-currenttraceoutput"></a>`currentTraceOutput`

```sml
val currentTraceOutput : unit -> ClVal.cl_stream
```

`currentTraceOutput ()` resolves the active `*TRACE-OUTPUT*` stream.

### <a name="val-currentterminalio"></a>`currentTerminalIo`

```sml
val currentTerminalIo : unit -> ClVal.cl_stream
```

`currentTerminalIo ()` resolves the active `*TERMINAL-IO*` stream.

### <a name="val-currentdebugio"></a>`currentDebugIo`

```sml
val currentDebugIo : unit -> ClVal.cl_stream
```

`currentDebugIo ()` resolves the active `*DEBUG-IO*` stream.

### <a name="val-currentqueryio"></a>`currentQueryIo`

```sml
val currentQueryIo : unit -> ClVal.cl_stream
```

`currentQueryIo ()` resolves the active `*QUERY-IO*` stream.

## Stream constructors and lifecycle

### <a name="val-openfilestream"></a>`openFileStream`

```sml
val openFileStream : string * ClVal.stream_dir * bool * string * string -> ClVal.cl_stream
```

`openFileStream (path, dir, binaryP, ifExists, ifDoesNotExist)` opens a file stream.

### <a name="val-openfilestreamopts"></a>`openFileStreamOpts`

```sml
val openFileStreamOpts : {
  path : string,
  dir : ClVal.stream_dir,
  elemBits : int,
  signedP : bool,
  elemCharP : bool,
  ifExists : string,
  ifDoesNotExist : string,
  externalFormat : string
} -> ClVal.cl_stream option
```

`openFileStreamOpts opts` opens a `FILE-STREAM` with full ANSI keyword options,
returning `NONE` when `:if-exists nil` or `:if-does-not-exist nil` declines opening.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openfilestreamopts.path"></a>`path` | `string` |  |
| <a name="fld-openfilestreamopts.dir"></a>`dir` | `ClVal.stream_dir` |  |
| <a name="fld-openfilestreamopts.elembits"></a>`elemBits` | `int` |  |
| <a name="fld-openfilestreamopts.signedp"></a>`signedP` | `bool` |  |
| <a name="fld-openfilestreamopts.elemcharp"></a>`elemCharP` | `bool` |  |
| <a name="fld-openfilestreamopts.ifexists"></a>`ifExists` | `string` |  |
| <a name="fld-openfilestreamopts.ifdoesnotexist"></a>`ifDoesNotExist` | `string` |  |
| <a name="fld-openfilestreamopts.externalformat"></a>`externalFormat` | `string` |  |

### <a name="val-makestringinputstream"></a>`makeStringInputStream`

```sml
val makeStringInputStream : string * int * int option -> ClVal.cl_stream
```

`makeStringInputStream (s, startIdx, endOpt)` creates an input `STRING-STREAM`.

### <a name="val-makestringoutputstream"></a>`makeStringOutputStream`

```sml
val makeStringOutputStream : unit -> ClVal.cl_stream
```

`makeStringOutputStream ()` creates a buffered output `STRING-STREAM`.

### <a name="val-makestringoutputstreamwithtype"></a>`makeStringOutputStreamWithType`

```sml
val makeStringOutputStreamWithType : ClVal.cl_val -> ClVal.cl_stream
```

`makeStringOutputStreamWithType et` creates an output `STRING-STREAM` recording element type `et`.

### <a name="val-getoutputstreamstring"></a>`getOutputStreamString`

```sml
val getOutputStreamString : ClVal.cl_stream -> string
```

`getOutputStreamString strm` extracts and clears accumulated output of a string output stream.

### <a name="val-makesynonymstream"></a>`makeSynonymStream`

```sml
val makeSynonymStream : ClVal.cl_val ClSym.cell -> ClVal.cl_stream
```

`makeSynonymStream symCell` creates a `SYNONYM-STREAM` delegating to `symCell`.

### <a name="val-makebroadcaststream"></a>`makeBroadcastStream`

```sml
val makeBroadcastStream : ClVal.cl_stream list -> ClVal.cl_stream
```

`makeBroadcastStream streams` creates a `BROADCAST-STREAM` fanning output to `streams`.

### <a name="val-makeconcatenatedstream"></a>`makeConcatenatedStream`

```sml
val makeConcatenatedStream : ClVal.cl_stream list -> ClVal.cl_stream
```

`makeConcatenatedStream streams` creates a `CONCATENATED-STREAM` reading `streams` in sequence.

### <a name="val-maketwowaystream"></a>`makeTwoWayStream`

```sml
val makeTwoWayStream : ClVal.cl_stream * ClVal.cl_stream -> ClVal.cl_stream
```

`makeTwoWayStream (inp, outp)` creates a bidirectional `TWO-WAY-STREAM`.

### <a name="val-makeechostream"></a>`makeEchoStream`

```sml
val makeEchoStream : ClVal.cl_stream * ClVal.cl_stream -> ClVal.cl_stream
```

`makeEchoStream (inp, outp)` creates an `ECHO-STREAM` echoing reads from `inp` to `outp`.

### <a name="val-closestream"></a>`closeStream`

```sml
val closeStream : ClVal.cl_stream * bool -> bool
```

`closeStream (strm, abortP)` closes `strm`, returning `true` if previously open.

## Composite stream accessors

### <a name="val-synonymstreamsymbol"></a>`synonymStreamSymbol`

```sml
val synonymStreamSymbol : ClVal.cl_stream -> ClVal.cl_val
```

`synonymStreamSymbol strm` returns the symbol referenced by `SYNONYM-STREAM` `strm`.

### <a name="val-broadcaststreamstreams"></a>`broadcastStreamStreams`

```sml
val broadcastStreamStreams : ClVal.cl_stream -> ClVal.cl_stream list
```

`broadcastStreamStreams strm` returns the component output streams of `BROADCAST-STREAM` `strm`.

### <a name="val-concatenatedstreamstreams"></a>`concatenatedStreamStreams`

```sml
val concatenatedStreamStreams : ClVal.cl_stream -> ClVal.cl_stream list
```

`concatenatedStreamStreams strm` returns the remaining unread input streams of `CONCATENATED-STREAM` `strm`.

### <a name="val-twowaystreaminputstream"></a>`twoWayStreamInputStream`

```sml
val twoWayStreamInputStream : ClVal.cl_stream -> ClVal.cl_stream
```

`twoWayStreamInputStream strm` returns the input component of `TWO-WAY-STREAM` `strm`.

### <a name="val-twowaystreamoutputstream"></a>`twoWayStreamOutputStream`

```sml
val twoWayStreamOutputStream : ClVal.cl_stream -> ClVal.cl_stream
```

`twoWayStreamOutputStream strm` returns the output component of `TWO-WAY-STREAM` `strm`.

### <a name="val-echostreaminputstream"></a>`echoStreamInputStream`

```sml
val echoStreamInputStream : ClVal.cl_stream -> ClVal.cl_stream
```

`echoStreamInputStream strm` returns the input component of `ECHO-STREAM` `strm`.

### <a name="val-echostreamoutputstream"></a>`echoStreamOutputStream`

```sml
val echoStreamOutputStream : ClVal.cl_stream -> ClVal.cl_stream
```

`echoStreamOutputStream strm` returns the output component of `ECHO-STREAM` `strm`.

## Predicates and stream properties

### <a name="val-inputstreamp"></a>`inputStreamP`

```sml
val inputStreamP : ClVal.cl_stream -> bool
```

`inputStreamP strm` returns `true` iff `strm` supports input operations.

### <a name="val-outputstreamp"></a>`outputStreamP`

```sml
val outputStreamP : ClVal.cl_stream -> bool
```

`outputStreamP strm` returns `true` iff `strm` supports output operations.

### <a name="val-openstreamp"></a>`openStreamP`

```sml
val openStreamP : ClVal.cl_stream -> bool
```

`openStreamP strm` returns `true` iff `strm` has not been closed.

### <a name="val-interactivestreamp"></a>`interactiveStreamP`

```sml
val interactiveStreamP : ClVal.cl_stream -> bool
```

`interactiveStreamP strm` returns `true` iff `strm` is interactive.

### <a name="val-streamelementtype"></a>`streamElementType`

```sml
val streamElementType : ClVal.cl_stream -> ClVal.cl_val
```

`streamElementType strm` returns the ANSI element type specifier for `strm`.

### <a name="val-streamexternalformat"></a>`streamExternalFormat`

```sml
val streamExternalFormat : ClVal.cl_stream -> ClVal.cl_val
```

`streamExternalFormat strm` returns the ANSI external format designator for `strm`.

### <a name="val-filelength"></a>`fileLength`

```sml
val fileLength : ClVal.cl_stream -> IntInf.int option
```

`fileLength strm` returns the element length of `strm` or `NONE` if indeterminate.

### <a name="val-filepositionget"></a>`filePositionGet`

```sml
val filePositionGet : ClVal.cl_stream -> IntInf.int option
```

`filePositionGet strm` returns the current element position of `strm` or `NONE`.

### <a name="val-filepositionset"></a>`filePositionSet`

```sml
val filePositionSet : ClVal.cl_stream * ClVal.cl_val -> bool
```

`filePositionSet (strm, posSpec)` moves `strm` to `:start`, `:end`, or an integer index.

### <a name="val-filestringlength"></a>`fileStringLength`

```sml
val fileStringLength : ClVal.cl_stream * ClVal.cl_val -> IntInf.int option
```

`fileStringLength (strm, charOrStr)` returns the position delta for writing `charOrStr` to `strm`.

## Character and binary I/O

### <a name="val-readchar"></a>`readChar`

```sml
val readChar : ClVal.cl_stream -> int option
```

`readChar strm` reads one Unicode codepoint or returns `NONE` at EOF.

### <a name="val-readcharnohang"></a>`readCharNoHang`

```sml
val readCharNoHang : ClVal.cl_stream -> {eof : bool, ch : int option}
```

`readCharNoHang strm` reads an immediately available codepoint without blocking.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readcharnohang.eof"></a>`eof` | `bool` |  |
| <a name="fld-readcharnohang.ch"></a>`ch` | `int option` |  |

### <a name="val-unreadchar"></a>`unreadChar`

```sml
val unreadChar : int * ClVal.cl_stream -> unit
```

`unreadChar (ch, strm)` pushes codepoint `ch` back onto `strm`'s input buffer.

### <a name="val-peekchar"></a>`peekChar`

```sml
val peekChar : ClVal.cl_val * ClVal.cl_stream -> int option
```

`peekChar (peekType, strm)` inspects the next character without consuming it.

### <a name="val-readline"></a>`readLine`

```sml
val readLine : ClVal.cl_stream -> (string * bool) option
```

`readLine strm` reads up to newline, returning `SOME (line, missingNewlineP)` or `NONE` at EOF.

### <a name="val-listen"></a>`listen`

```sml
val listen : ClVal.cl_stream -> bool
```

`listen strm` returns `true` iff an input character is immediately available.

### <a name="val-clearinput"></a>`clearInput`

```sml
val clearInput : ClVal.cl_stream -> unit
```

`clearInput strm` clears any buffered lookahead input on `strm`.

### <a name="val-writechar"></a>`writeChar`

```sml
val writeChar : int * ClVal.cl_stream -> unit
```

`writeChar (ch, strm)` writes Unicode codepoint `ch` to `strm`.

### <a name="val-writestring"></a>`writeString`

```sml
val writeString : string * ClVal.cl_stream -> unit
```

`writeString (s, strm)` writes UTF-8 string `s` to `strm`.

### <a name="val-writeline"></a>`writeLine`

```sml
val writeLine : string * ClVal.cl_stream -> unit
```

`writeLine (s, strm)` writes `s` followed by newline to `strm`.

### <a name="val-terpri"></a>`terpri`

```sml
val terpri : ClVal.cl_stream -> unit
```

`terpri strm` writes a newline character to `strm`.

### <a name="val-freshline"></a>`freshLine`

```sml
val freshLine : ClVal.cl_stream -> bool
```

`freshLine strm` writes a newline only if `strm` is not already at column 0.

### <a name="val-finishoutput"></a>`finishOutput`

```sml
val finishOutput : ClVal.cl_stream -> unit
```

`finishOutput strm` flushes buffered output synchronously.

### <a name="val-forceoutput"></a>`forceOutput`

```sml
val forceOutput : ClVal.cl_stream -> unit
```

`forceOutput strm` initiates flushing of buffered output.

### <a name="val-clearoutput"></a>`clearOutput`

```sml
val clearOutput : ClVal.cl_stream -> unit
```

`clearOutput strm` clears buffered output if applicable.

### <a name="val-readbyte"></a>`readByte`

```sml
val readByte : ClVal.cl_stream -> Word8.word option
```

`readByte strm` reads one unsigned byte from binary `strm` or `NONE` at EOF.

### <a name="val-writebyte"></a>`writeByte`

```sml
val writeByte : Word8.word * ClVal.cl_stream -> unit
```

`writeByte (b, strm)` writes one unsigned byte `b` to binary `strm`.

### <a name="val-readbyteint"></a>`readByteInt`

```sml
val readByteInt : ClVal.cl_stream -> IntInf.int option
```

`readByteInt strm` reads an integer element respecting `strm`'s signedness and bit width.

### <a name="val-writebyteint"></a>`writeByteInt`

```sml
val writeByteInt : IntInf.int * ClVal.cl_stream -> unit
```

`writeByteInt (z, strm)` writes integer `z` respecting `strm`'s signedness and bit width.

## Simple runtime diagnostic value formatter

### <a name="val-formatsimple"></a>`formatSimple`

```sml
val formatSimple : ClVal.cl_val -> string
```

`formatSimple v` formats `v` safely (cycle-aware) for diagnostics and base printing.

### <a name="type-gray_read_ops"></a>`gray_read_ops`

```sml
type gray_read_ops = {
  readChar : unit -> int option,
  unreadChar : int -> unit,
  peekChar : unit -> int option
}
```

Character input operations record supplied for a `StreamGray` carrier.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gray_read_ops.readchar"></a>`readChar` | `unit -> int option` |  |
| <a name="fld-gray_read_ops.unreadchar"></a>`unreadChar` | `int -> unit` |  |
| <a name="fld-gray_read_ops.peekchar"></a>`peekChar` | `unit -> int option` |  |

### <a name="type-gray_read_ops_hook"></a>`gray_read_ops_hook`

```sml
type gray_read_ops_hook = exn -> gray_read_ops option
```

Callback type supplying character input ops for `StreamGray` carriers.

### <a name="val-grayreadopshook"></a>`grayReadOpsHook`

```sml
val grayReadOpsHook : gray_read_ops_hook ref
```

Hook allowing `ClEvalBridge` to supply character input ops for `StreamGray` carriers.

### <a name="type-readtable_whitespace_hook"></a>`readtable_whitespace_hook`

```sml
type readtable_whitespace_hook = int -> bool
```

Callback type testing whether a codepoint has whitespace syntax in `*READTABLE*`.

### <a name="val-readtablewhitespacehook"></a>`readtableWhitespaceHook`

```sml
val readtableWhitespaceHook : readtable_whitespace_hook ref
```

Hook allowing `ClEvalBridge` to query whitespace syntax in `*READTABLE*` for `PEEK-CHAR`.

## Fast M6 reader/printer interfaces

### <a name="type-raw_char_source"></a>`raw_char_source`

```sml
datatype raw_char_source =
  RawBytes of {
    buf : Word8Vector.vector ref,
    pos : int ref,
    unread : int list ref,
    latin1 : bool,
    refill : unit -> bool,
    readSlow : unit -> int option,
    unreadSlow : int -> unit
  }
| RawCodeArray of {
    codes : int array,
    cursor : int ref,
    endIdx : int,
    unread : int list ref
  }
| RawCallbacks of {
    readChar : unit -> int option,
    unreadChar : int -> unit,
    peekChar : unit -> int option
  }
```

Raw character input carrier exposing internal stream buffers for fast scanning.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rawbytes"></a>`RawBytes` | `{ buf : Word8Vector.vector ref, pos : int ref, unread : int list ref, latin1 : bool, refill : unit -> bool, readSlow : unit -> int option, unreadSlow : int -> unit }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawbytes.buf"></a>`buf` | `Word8Vector.vector ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawbytes.pos"></a>`pos` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawbytes.unread"></a>`unread` | `int list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawbytes.latin1"></a>`latin1` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawbytes.refill"></a>`refill` | `unit -> bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawbytes.readslow"></a>`readSlow` | `unit -> int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawbytes.unreadslow"></a>`unreadSlow` | `int -> unit` |  |
| <a name="con-rawcodearray"></a>`RawCodeArray` | `{ codes : int array, cursor : int ref, endIdx : int, unread : int list ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawcodearray.codes"></a>`codes` | `int array` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawcodearray.cursor"></a>`cursor` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawcodearray.endidx"></a>`endIdx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawcodearray.unread"></a>`unread` | `int list ref` |  |
| <a name="con-rawcallbacks"></a>`RawCallbacks` | `{ readChar : unit -> int option, unreadChar : int -> unit, peekChar : unit -> int option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawcallbacks.readchar"></a>`readChar` | `unit -> int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawcallbacks.unreadchar"></a>`unreadChar` | `int -> unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rawcallbacks.peekchar"></a>`peekChar` | `unit -> int option` |  |

### <a name="val-openrawcharsource"></a>`openRawCharSource`

```sml
val openRawCharSource : ClVal.cl_stream -> raw_char_source
```

`openRawCharSource strm` validates open input stream `strm` and returns a
direct buffer-backed [`raw_char_source`](#type-raw_char_source) for fast character scanning.

### <a name="val-streamcolumn"></a>`streamColumn`

```sml
val streamColumn : ClVal.cl_stream -> int
```

`streamColumn strm` returns the tracked 0-based output column of `strm`.

### <a name="val-writeobjectfast"></a>`writeObjectFast`

```sml
val writeObjectFast : {
  obj : ClVal.cl_val,
  escape : bool,
  readably : bool,
  base : int,
  radix : bool,
  caseMode : string,
  level : int option,
  length : int option,
  array : bool,
  gensym : bool,
  defaultFloat : string,
  readBase : int,
  curPkg : ClPackage.package option
} -> string option
```

`writeObjectFast opts` serializes `obj` directly without pretty-printing or
circularity tracking, returning `NONE` when Lisp fallback is required.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writeobjectfast.obj"></a>`obj` | `ClVal.cl_val` |  |
| <a name="fld-writeobjectfast.escape"></a>`escape` | `bool` |  |
| <a name="fld-writeobjectfast.readably"></a>`readably` | `bool` |  |
| <a name="fld-writeobjectfast.base"></a>`base` | `int` |  |
| <a name="fld-writeobjectfast.radix"></a>`radix` | `bool` |  |
| <a name="fld-writeobjectfast.casemode"></a>`caseMode` | `string` |  |
| <a name="fld-writeobjectfast.level"></a>`level` | `int option` |  |
| <a name="fld-writeobjectfast.length"></a>`length` | `int option` |  |
| <a name="fld-writeobjectfast.array"></a>`array` | `bool` |  |
| <a name="fld-writeobjectfast.gensym"></a>`gensym` | `bool` |  |
| <a name="fld-writeobjectfast.defaultfloat"></a>`defaultFloat` | `string` |  |
| <a name="fld-writeobjectfast.readbase"></a>`readBase` | `int` |  |
| <a name="fld-writeobjectfast.curpkg"></a>`curPkg` | `ClPackage.package option` |  |

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_stream\_sig.sml; do not edit.</sub>
