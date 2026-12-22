# structure ClStream

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClStream**

|  |  |
| --- | --- |
| Signature | [`CL_STREAM`](../sig/CL_STREAM.md) |
| Status | required |
| Members | 69 |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_stream.sml](../../../../../lib/language/lisp/runtime/cl_stream.sml) |

## Synopsis

```sml
structure ClStream :> CL_STREAM
```

All 7 ANSI Common Lisp stream classes and core I/O ([`CL_STREAM`](../sig/CL_STREAM.md)).

## Members

What each means is on [`CL_STREAM`](../sig/CL_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`gray_read_ops`](../sig/CL_STREAM.md#type-gray_read_ops) | `{peekChar : unit -> int option, readChar : unit -> int option, unreadChar : int -> unit}` |
| type | [`gray_read_ops_hook`](../sig/CL_STREAM.md#type-gray_read_ops_hook) | `exn -> gray_read_ops option` |
| datatype | [`raw_char_source`](../sig/CL_STREAM.md#type-raw_char_source) | `RawBytes` &#124; `RawCodeArray` &#124; `RawCallbacks` |
| type | [`readtable_whitespace_hook`](../sig/CL_STREAM.md#type-readtable_whitespace_hook) | `int -> bool` |
| val | [`broadcastStreamStreams`](../sig/CL_STREAM.md#val-broadcaststreamstreams) | `ClVal.cl_stream -> ClVal.cl_stream list` |
| val | [`clearInput`](../sig/CL_STREAM.md#val-clearinput) | `ClVal.cl_stream -> unit` |
| val | [`clearOutput`](../sig/CL_STREAM.md#val-clearoutput) | `ClVal.cl_stream -> unit` |
| val | [`closeStream`](../sig/CL_STREAM.md#val-closestream) | `ClVal.cl_stream * bool -> bool` |
| val | [`concatenatedStreamStreams`](../sig/CL_STREAM.md#val-concatenatedstreamstreams) | `ClVal.cl_stream -> ClVal.cl_stream list` |
| val | [`currentDebugIo`](../sig/CL_STREAM.md#val-currentdebugio) | `unit -> ClVal.cl_stream` |
| val | [`currentErrorOutput`](../sig/CL_STREAM.md#val-currenterroroutput) | `unit -> ClVal.cl_stream` |
| val | [`currentQueryIo`](../sig/CL_STREAM.md#val-currentqueryio) | `unit -> ClVal.cl_stream` |
| val | [`currentStandardInput`](../sig/CL_STREAM.md#val-currentstandardinput) | `unit -> ClVal.cl_stream` |
| val | [`currentStandardOutput`](../sig/CL_STREAM.md#val-currentstandardoutput) | `unit -> ClVal.cl_stream` |
| val | [`currentTerminalIo`](../sig/CL_STREAM.md#val-currentterminalio) | `unit -> ClVal.cl_stream` |
| val | [`currentTraceOutput`](../sig/CL_STREAM.md#val-currenttraceoutput) | `unit -> ClVal.cl_stream` |
| val | [`echoStreamInputStream`](../sig/CL_STREAM.md#val-echostreaminputstream) | `ClVal.cl_stream -> ClVal.cl_stream` |
| val | [`echoStreamOutputStream`](../sig/CL_STREAM.md#val-echostreamoutputstream) | `ClVal.cl_stream -> ClVal.cl_stream` |
| val | [`fileLength`](../sig/CL_STREAM.md#val-filelength) | `ClVal.cl_stream -> IntInf.int option` |
| val | [`filePositionGet`](../sig/CL_STREAM.md#val-filepositionget) | `ClVal.cl_stream -> IntInf.int option` |
| val | [`filePositionSet`](../sig/CL_STREAM.md#val-filepositionset) | `ClVal.cl_stream * ClVal.cl_val -> bool` |
| val | [`fileStringLength`](../sig/CL_STREAM.md#val-filestringlength) | `ClVal.cl_stream * ClVal.cl_val -> IntInf.int option` |
| val | [`finishOutput`](../sig/CL_STREAM.md#val-finishoutput) | `ClVal.cl_stream -> unit` |
| val | [`forceOutput`](../sig/CL_STREAM.md#val-forceoutput) | `ClVal.cl_stream -> unit` |
| val | [`formatSimple`](../sig/CL_STREAM.md#val-formatsimple) | `ClVal.cl_val -> string` |
| val | [`freshLine`](../sig/CL_STREAM.md#val-freshline) | `ClVal.cl_stream -> bool` |
| val | [`getOutputStreamString`](../sig/CL_STREAM.md#val-getoutputstreamstring) | `ClVal.cl_stream -> string` |
| val | [`grayReadOpsHook`](../sig/CL_STREAM.md#val-grayreadopshook) | `gray_read_ops_hook ref` |
| val | [`inputStreamP`](../sig/CL_STREAM.md#val-inputstreamp) | `ClVal.cl_stream -> bool` |
| val | [`interactiveStreamP`](../sig/CL_STREAM.md#val-interactivestreamp) | `ClVal.cl_stream -> bool` |
| val | [`listen`](../sig/CL_STREAM.md#val-listen) | `ClVal.cl_stream -> bool` |
| val | [`makeBroadcastStream`](../sig/CL_STREAM.md#val-makebroadcaststream) | `ClVal.cl_stream list -> ClVal.cl_stream` |
| val | [`makeConcatenatedStream`](../sig/CL_STREAM.md#val-makeconcatenatedstream) | `ClVal.cl_stream list -> ClVal.cl_stream` |
| val | [`makeEchoStream`](../sig/CL_STREAM.md#val-makeechostream) | `ClVal.cl_stream * ClVal.cl_stream -> ClVal.cl_stream` |
| val | [`makeStringInputStream`](../sig/CL_STREAM.md#val-makestringinputstream) | `string * int * int option -> ClVal.cl_stream` |
| val | [`makeStringOutputStream`](../sig/CL_STREAM.md#val-makestringoutputstream) | `unit -> ClVal.cl_stream` |
| val | [`makeStringOutputStreamWithType`](../sig/CL_STREAM.md#val-makestringoutputstreamwithtype) | `ClVal.cl_val -> ClVal.cl_stream` |
| val | [`makeSynonymStream`](../sig/CL_STREAM.md#val-makesynonymstream) | `ClVal.cl_val ClSym.cell -> ClVal.cl_stream` |
| val | [`makeTwoWayStream`](../sig/CL_STREAM.md#val-maketwowaystream) | `ClVal.cl_stream * ClVal.cl_stream -> ClVal.cl_stream` |
| val | [`openFileStream`](../sig/CL_STREAM.md#val-openfilestream) | `string * ClVal.stream_dir * bool * string * string -> ClVal.cl_stream` |
| val | [`openFileStreamOpts`](../sig/CL_STREAM.md#val-openfilestreamopts) | `{dir : ClVal.stream_dir, elemBits : int, elemCharP : bool, externalFormat : string, ifDoesNotExist : string, ifExists : string, path : string, signedP : bool} -> ClVal.cl_stream option` |
| val | [`openRawCharSource`](../sig/CL_STREAM.md#val-openrawcharsource) | `ClVal.cl_stream -> raw_char_source` |
| val | [`openStreamP`](../sig/CL_STREAM.md#val-openstreamp) | `ClVal.cl_stream -> bool` |
| val | [`outputStreamP`](../sig/CL_STREAM.md#val-outputstreamp) | `ClVal.cl_stream -> bool` |
| val | [`peekChar`](../sig/CL_STREAM.md#val-peekchar) | `ClVal.cl_val * ClVal.cl_stream -> int option` |
| val | [`readByte`](../sig/CL_STREAM.md#val-readbyte) | `ClVal.cl_stream -> Word8.word option` |
| val | [`readByteInt`](../sig/CL_STREAM.md#val-readbyteint) | `ClVal.cl_stream -> IntInf.int option` |
| val | [`readChar`](../sig/CL_STREAM.md#val-readchar) | `ClVal.cl_stream -> int option` |
| val | [`readCharNoHang`](../sig/CL_STREAM.md#val-readcharnohang) | `ClVal.cl_stream -> {ch : int option, eof : bool}` |
| val | [`readLine`](../sig/CL_STREAM.md#val-readline) | `ClVal.cl_stream -> (string * bool) option` |
| val | [`readtableWhitespaceHook`](../sig/CL_STREAM.md#val-readtablewhitespacehook) | `readtable_whitespace_hook ref` |
| val | [`resetStandardStreams`](../sig/CL_STREAM.md#val-resetstandardstreams) | `unit -> unit` |
| val | [`stdErrStream`](../sig/CL_STREAM.md#val-stderrstream) | `ClVal.cl_stream` |
| val | [`stdInStream`](../sig/CL_STREAM.md#val-stdinstream) | `ClVal.cl_stream` |
| val | [`stdOutStream`](../sig/CL_STREAM.md#val-stdoutstream) | `ClVal.cl_stream` |
| val | [`streamColumn`](../sig/CL_STREAM.md#val-streamcolumn) | `ClVal.cl_stream -> int` |
| val | [`streamElementType`](../sig/CL_STREAM.md#val-streamelementtype) | `ClVal.cl_stream -> ClVal.cl_val` |
| val | [`streamExternalFormat`](../sig/CL_STREAM.md#val-streamexternalformat) | `ClVal.cl_stream -> ClVal.cl_val` |
| val | [`synonymStreamSymbol`](../sig/CL_STREAM.md#val-synonymstreamsymbol) | `ClVal.cl_stream -> ClVal.cl_val` |
| val | [`terpri`](../sig/CL_STREAM.md#val-terpri) | `ClVal.cl_stream -> unit` |
| val | [`twoWayStreamInputStream`](../sig/CL_STREAM.md#val-twowaystreaminputstream) | `ClVal.cl_stream -> ClVal.cl_stream` |
| val | [`twoWayStreamOutputStream`](../sig/CL_STREAM.md#val-twowaystreamoutputstream) | `ClVal.cl_stream -> ClVal.cl_stream` |
| val | [`unreadChar`](../sig/CL_STREAM.md#val-unreadchar) | `int * ClVal.cl_stream -> unit` |
| val | [`writeByte`](../sig/CL_STREAM.md#val-writebyte) | `Word8.word * ClVal.cl_stream -> unit` |
| val | [`writeByteInt`](../sig/CL_STREAM.md#val-writebyteint) | `IntInf.int * ClVal.cl_stream -> unit` |
| val | [`writeChar`](../sig/CL_STREAM.md#val-writechar) | `int * ClVal.cl_stream -> unit` |
| val | [`writeLine`](../sig/CL_STREAM.md#val-writeline) | `string * ClVal.cl_stream -> unit` |
| val | [`writeObjectFast`](../sig/CL_STREAM.md#val-writeobjectfast) | `{array : bool, base : int, caseMode : string, curPkg : ClPackage.package option, defaultFloat : string, escape : bool, gensym : bool, length : int option, level : int option, obj : ClVal.cl_val, radix : bool, readBase : int, readably : bool} -> string option` |
| val | [`writeString`](../sig/CL_STREAM.md#val-writestring) | `string * ClVal.cl_stream -> unit` |

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_stream.sml; do not edit.</sub>
