# signature SCM_PORTS

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_PORTS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 63 of 63 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_ports\_sig.sml](../../../../../lib/language/scheme/runtime/scm_ports_sig.sml) |

## Synopsis

```sml
signature SCM_PORTS
structure ScmPorts :> SCM_PORTS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmPorts`](../str/ScmPorts.md) |  | [lib/language/scheme/runtime/scm\_ports.sml](../../../../../lib/language/scheme/runtime/scm_ports.sml) |

Scheme I/O ports, transcoders (UTF-8, UTF-16 LE/BE/BOM, Latin-1, all 7 EOL
styles, all 3 error modes), custom/bytevector/string/file/standard ports,
positioning, and cycle-safe `write`/`write-shared`/`write-simple`/`display`
formatting (docs/plans/language/scheme.md, M7).

## Contents

[Transcoders](#transcoders) &middot;
[Standard &amp; file/memory/custom ports](#standard--filememorycustom-ports) &middot;
[Port predicates, positioning &amp; control](#port-predicates-positioning--control) &middot;
[Binary I/O](#binary-io) &middot;
[Textual I/O &amp; value formatting](#textual-io--value-formatting)

## Interface

<pre>
signature SCM_PORTS =
sig
  datatype 'a <a href="#type-port_res">port_res</a> =
      <a href="#con-portok">PortOk</a> of 'a
    | <a href="#con-porterr">PortErr</a> of ScmVal.rtd * string * string * ScmVal.scm_val list
  datatype <a href="#type-write_mode">write_mode</a> =
      <a href="#con-modewrite">ModeWrite</a>
    | <a href="#con-modewriteshared">ModeWriteShared</a>
    | <a href="#con-modewritesimple">ModeWriteSimple</a>
    | <a href="#con-modedisplay">ModeDisplay</a>
  val <a href="#val-latin1codec">latin1Codec</a> : ScmVal.port_codec
  val <a href="#val-utf8codec">utf8Codec</a> : ScmVal.port_codec
  val <a href="#val-utf16codec">utf16Codec</a> : ScmVal.port_codec
  val <a href="#val-nativeeolstyle">nativeEolStyle</a> : ScmVal.port_eol
  val <a href="#val-nativetranscoder">nativeTranscoder</a> : ScmVal.transcoder
  val <a href="#val-maketranscoder">makeTranscoder</a> : ScmVal.port_codec * ScmVal.port_eol * ScmVal.port_err_mode -&gt; ScmVal.transcoder
  val <a href="#val-currentinputport">currentInputPort</a> : ScmVal.scm_val ref
  val <a href="#val-currentoutputport">currentOutputPort</a> : ScmVal.scm_val ref
  val <a href="#val-currenterrorport">currentErrorPort</a> : ScmVal.scm_val ref
  val <a href="#val-resetstandardports">resetStandardPorts</a> : unit -&gt; unit
  val <a href="#val-openfileinputport">openFileInputPort</a> : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -&gt; ScmVal.scm_val port_res
  val <a href="#val-openfileoutputport">openFileOutputPort</a> : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -&gt; ScmVal.scm_val port_res
  val <a href="#val-openfileinputoutputport">openFileInputOutputPort</a> : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -&gt; ScmVal.scm_val port_res
  val <a href="#val-openbytevectorinputport">openBytevectorInputPort</a> : Word8Vector.vector * ScmVal.transcoder option -&gt; ScmVal.scm_val
  val <a href="#val-openbytevectoroutputport">openBytevectorOutputPort</a> : ScmVal.transcoder option -&gt; ScmVal.scm_val * (unit -&gt; ScmVal.scm_val)
  val <a href="#val-openstringinputport">openStringInputPort</a> : string -&gt; ScmVal.scm_val
  val <a href="#val-openstringoutputport">openStringOutputPort</a> : unit -&gt; ScmVal.scm_val * (unit -&gt; string)
  val <a href="#val-makecustombinaryinputport">makeCustomBinaryInputPort</a> : string * (Word8Array.array * int * int -&gt; int) * (unit -&gt; int) option * (int -&gt; unit) option * (unit -&gt; unit) option -&gt; ScmVal.scm_val
  val <a href="#val-makecustombinaryoutputport">makeCustomBinaryOutputPort</a> : string * (Word8Vector.vector * int * int -&gt; int) * (unit -&gt; int) option * (int -&gt; unit) option * (unit -&gt; unit) option -&gt; ScmVal.scm_val
  val <a href="#val-makecustombinaryinputoutputport">makeCustomBinaryInputOutputPort</a> : string * (Word8Array.array * int * int -&gt; int) * (Word8Vector.vector * int * int -&gt; int) * (unit -&gt; int) option * (int -&gt; unit) option * (unit -&gt; unit) option -&gt; ScmVal.scm_val
  val <a href="#val-makecustomtextualinputport">makeCustomTextualInputPort</a> : string * (int array * int * int -&gt; int) * (unit -&gt; int) option * (int -&gt; unit) option * (unit -&gt; unit) option -&gt; ScmVal.scm_val
  val <a href="#val-makecustomtextualoutputport">makeCustomTextualOutputPort</a> : string * (int array * int * int -&gt; int) * (unit -&gt; int) option * (int -&gt; unit) option * (unit -&gt; unit) option -&gt; ScmVal.scm_val
  val <a href="#val-makecustomtextualinputoutputport">makeCustomTextualInputOutputPort</a> : string * (int array * int * int -&gt; int) * (int array * int * int -&gt; int) * (unit -&gt; int) option * (int -&gt; unit) option * (unit -&gt; unit) option -&gt; ScmVal.scm_val
  val <a href="#val-transcodedport">transcodedPort</a> : ScmVal.scm_val * ScmVal.transcoder -&gt; ScmVal.scm_val port_res
  val <a href="#val-isport">isPort</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isinputport">isInputPort</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isoutputport">isOutputPort</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isbinaryport">isBinaryPort</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-istextualport">isTextualPort</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isportclosed">isPortClosed</a> : ScmVal.scm_val -&gt; bool port_res
  val <a href="#val-porttranscoder">portTranscoder</a> : ScmVal.scm_val -&gt; ScmVal.transcoder option port_res
  val <a href="#val-outputportbuffermode">outputPortBufferMode</a> : ScmVal.scm_val -&gt; ScmVal.buffer_mode port_res
  val <a href="#val-porthasposition">portHasPosition</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-porthassetposition">portHasSetPosition</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-portposition">portPosition</a> : ScmVal.scm_val -&gt; int port_res
  val <a href="#val-setportposition">setPortPosition</a> : ScmVal.scm_val * int -&gt; unit port_res
  val <a href="#val-closeport">closePort</a> : ScmVal.scm_val -&gt; unit port_res
  val <a href="#val-flushoutputport">flushOutputPort</a> : ScmVal.scm_val -&gt; unit port_res
  val <a href="#val-transcripton">transcriptOn</a> : string -&gt; unit port_res
  val <a href="#val-transcriptoff">transcriptOff</a> : unit -&gt; unit
  val <a href="#val-getu8">getU8</a> : ScmVal.scm_val -&gt; ScmVal.scm_val port_res
  val <a href="#val-lookaheadu8">lookaheadU8</a> : ScmVal.scm_val -&gt; ScmVal.scm_val port_res
  val <a href="#val-getbytevectorn">getBytevectorN</a> : ScmVal.scm_val * int -&gt; ScmVal.scm_val port_res
  val <a href="#val-getbytevectornmut">getBytevectorNMut</a> : ScmVal.scm_val * Word8Array.array * int * int -&gt; ScmVal.scm_val port_res
  val <a href="#val-getbytevectorsome">getBytevectorSome</a> : ScmVal.scm_val -&gt; ScmVal.scm_val port_res
  val <a href="#val-getbytevectorall">getBytevectorAll</a> : ScmVal.scm_val -&gt; ScmVal.scm_val port_res
  val <a href="#val-putu8">putU8</a> : ScmVal.scm_val * int -&gt; unit port_res
  val <a href="#val-putbytevector">putBytevector</a> : ScmVal.scm_val * Word8Vector.vector * int * int -&gt; unit port_res
  val <a href="#val-isu8ready">isU8Ready</a> : ScmVal.scm_val -&gt; bool port_res
  val <a href="#val-getchar">getChar</a> : ScmVal.scm_val -&gt; ScmVal.scm_val port_res
  val <a href="#val-lookaheadchar">lookaheadChar</a> : ScmVal.scm_val -&gt; ScmVal.scm_val port_res
  val <a href="#val-getstringn">getStringN</a> : ScmVal.scm_val * int -&gt; ScmVal.scm_val port_res
  val <a href="#val-getstringnmut">getStringNMut</a> : ScmVal.scm_val * int array * int * int -&gt; ScmVal.scm_val port_res
  val <a href="#val-getstringall">getStringAll</a> : ScmVal.scm_val -&gt; ScmVal.scm_val port_res
  val <a href="#val-getline">getLine</a> : ScmVal.scm_val -&gt; ScmVal.scm_val port_res
  val <a href="#val-putchar">putChar</a> : ScmVal.scm_val * int -&gt; unit port_res
  val <a href="#val-putstring">putString</a> : ScmVal.scm_val * int array * int * int -&gt; unit port_res
  val <a href="#val-ischarready">isCharReady</a> : ScmVal.scm_val -&gt; bool port_res
  val <a href="#val-isporteof">isPortEof</a> : ScmVal.scm_val -&gt; bool port_res
  val <a href="#val-formatvalue">formatValue</a> : write_mode -&gt; ScmVal.scm_val -&gt; string
  val <a href="#val-writevalue">writeValue</a> : write_mode * ScmVal.scm_val * ScmVal.scm_val -&gt; unit port_res
end
</pre>

### <a name="type-port_res"></a>`port_res`

```sml
datatype 'a port_res =
    PortOk of 'a
  | PortErr of ScmVal.rtd * string * string * ScmVal.scm_val list
```

Result of a port I/O operation: either a value or structured I/O error details.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-portok"></a>`PortOk` | `'a` |  |
| <a name="con-porterr"></a>`PortErr` | `ScmVal.rtd * string * string * ScmVal.scm_val list` |  |

### <a name="type-write_mode"></a>`write_mode`

```sml
datatype write_mode =
    ModeWrite
  | ModeWriteShared
  | ModeWriteSimple
  | ModeDisplay
```

Output serialization mode for Scheme value printers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-modewrite"></a>`ModeWrite` |  |  |
| <a name="con-modewriteshared"></a>`ModeWriteShared` |  |  |
| <a name="con-modewritesimple"></a>`ModeWriteSimple` |  |  |
| <a name="con-modedisplay"></a>`ModeDisplay` |  |  |

## Transcoders

### <a name="val-latin1codec"></a>`latin1Codec`

```sml
val latin1Codec : ScmVal.port_codec
```

ISO-8859-1 (Latin-1) byte codec.

### <a name="val-utf8codec"></a>`utf8Codec`

```sml
val utf8Codec : ScmVal.port_codec
```

UTF-8 byte codec.

### <a name="val-utf16codec"></a>`utf16Codec`

```sml
val utf16Codec : ScmVal.port_codec
```

UTF-16 byte codec with BOM detection.

### <a name="val-nativeeolstyle"></a>`nativeEolStyle`

```sml
val nativeEolStyle : ScmVal.port_eol
```

Default host end-of-line normalization style.

### <a name="val-nativetranscoder"></a>`nativeTranscoder`

```sml
val nativeTranscoder : ScmVal.transcoder
```

Default host textual transcoder (UTF-8, native EOL, replace errors).

### <a name="val-maketranscoder"></a>`makeTranscoder`

```sml
val makeTranscoder : ScmVal.port_codec * ScmVal.port_eol * ScmVal.port_err_mode -> ScmVal.transcoder
```

`makeTranscoder (codec, eol, errMode)` constructs a port transcoder.

## Standard &amp; file/memory/custom ports

### <a name="val-currentinputport"></a>`currentInputPort`

```sml
val currentInputPort : ScmVal.scm_val ref
```

Mutable cell holding the active `current-input-port`.

### <a name="val-currentoutputport"></a>`currentOutputPort`

```sml
val currentOutputPort : ScmVal.scm_val ref
```

Mutable cell holding the active `current-output-port`.

### <a name="val-currenterrorport"></a>`currentErrorPort`

```sml
val currentErrorPort : ScmVal.scm_val ref
```

Mutable cell holding the active `current-error-port`.

### <a name="val-resetstandardports"></a>`resetStandardPorts`

```sml
val resetStandardPorts : unit -> unit
```

`resetStandardPorts ()` resets standard ports to stdin, stdout, stderr.

### <a name="val-openfileinputport"></a>`openFileInputPort`

```sml
val openFileInputPort : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res
```

`openFileInputPort (path, opts, bufMode, transOpt)` opens a file for reading.

### <a name="val-openfileoutputport"></a>`openFileOutputPort`

```sml
val openFileOutputPort : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res
```

`openFileOutputPort (path, opts, bufMode, transOpt)` opens a file for writing.

### <a name="val-openfileinputoutputport"></a>`openFileInputOutputPort`

```sml
val openFileInputOutputPort : string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res
```

`openFileInputOutputPort (path, opts, bufMode, transOpt)` opens a file for read/write.

### <a name="val-openbytevectorinputport"></a>`openBytevectorInputPort`

```sml
val openBytevectorInputPort : Word8Vector.vector * ScmVal.transcoder option -> ScmVal.scm_val
```

`openBytevectorInputPort (bv, transOpt)` opens an input port over bytes `bv`.

### <a name="val-openbytevectoroutputport"></a>`openBytevectorOutputPort`

```sml
val openBytevectorOutputPort : ScmVal.transcoder option -> ScmVal.scm_val * (unit -> ScmVal.scm_val)
```

`openBytevectorOutputPort transOpt` opens an accumulating bytevector output port.

### <a name="val-openstringinputport"></a>`openStringInputPort`

```sml
val openStringInputPort : string -> ScmVal.scm_val
```

`openStringInputPort s` opens a textual input port reading UTF-8 string `s`.

### <a name="val-openstringoutputport"></a>`openStringOutputPort`

```sml
val openStringOutputPort : unit -> ScmVal.scm_val * (unit -> string)
```

`openStringOutputPort ()` opens a string output port and returns its extractor.

### <a name="val-makecustombinaryinputport"></a>`makeCustomBinaryInputPort`

```sml
val makeCustomBinaryInputPort : string * (Word8Array.array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val
```

`makeCustomBinaryInputPort (id, readFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port.

### <a name="val-makecustombinaryoutputport"></a>`makeCustomBinaryOutputPort`

```sml
val makeCustomBinaryOutputPort : string * (Word8Vector.vector * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val
```

`makeCustomBinaryOutputPort (id, writeFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port.

### <a name="val-makecustombinaryinputoutputport"></a>`makeCustomBinaryInputOutputPort`

```sml
val makeCustomBinaryInputOutputPort : string * (Word8Array.array * int * int -> int) * (Word8Vector.vector * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val
```

`makeCustomBinaryInputOutputPort (id, readFn, writeFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port.

### <a name="val-makecustomtextualinputport"></a>`makeCustomTextualInputPort`

```sml
val makeCustomTextualInputPort : string * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val
```

`makeCustomTextualInputPort (id, readFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port.

### <a name="val-makecustomtextualoutputport"></a>`makeCustomTextualOutputPort`

```sml
val makeCustomTextualOutputPort : string * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val
```

`makeCustomTextualOutputPort (id, writeFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port.

### <a name="val-makecustomtextualinputoutputport"></a>`makeCustomTextualInputOutputPort`

```sml
val makeCustomTextualInputOutputPort : string * (int array * int * int -> int) * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val
```

`makeCustomTextualInputOutputPort (id, readFn, writeFn, getPosOpt, setPosOpt, closeOpt)` builds a custom port.

### <a name="val-transcodedport"></a>`transcodedPort`

```sml
val transcodedPort : ScmVal.scm_val * ScmVal.transcoder -> ScmVal.scm_val port_res
```

`transcodedPort (binPort, trans)` wraps binary port `binPort` with transcoder `trans`.

## Port predicates, positioning &amp; control

### <a name="val-isport"></a>`isPort`

```sml
val isPort : ScmVal.scm_val -> bool
```

`isPort v` tests whether `v` is a Scheme port.

### <a name="val-isinputport"></a>`isInputPort`

```sml
val isInputPort : ScmVal.scm_val -> bool
```

`isInputPort v` tests whether `v` is an input port.

### <a name="val-isoutputport"></a>`isOutputPort`

```sml
val isOutputPort : ScmVal.scm_val -> bool
```

`isOutputPort v` tests whether `v` is an output port.

### <a name="val-isbinaryport"></a>`isBinaryPort`

```sml
val isBinaryPort : ScmVal.scm_val -> bool
```

`isBinaryPort v` tests whether `v` is a binary port.

### <a name="val-istextualport"></a>`isTextualPort`

```sml
val isTextualPort : ScmVal.scm_val -> bool
```

`isTextualPort v` tests whether `v` is a textual port.

### <a name="val-isportclosed"></a>`isPortClosed`

```sml
val isPortClosed : ScmVal.scm_val -> bool port_res
```

`isPortClosed p` returns whether port `p` has been closed.

### <a name="val-porttranscoder"></a>`portTranscoder`

```sml
val portTranscoder : ScmVal.scm_val -> ScmVal.transcoder option port_res
```

`portTranscoder p` returns the transcoder of `p`, or `NONE` for binary ports.

### <a name="val-outputportbuffermode"></a>`outputPortBufferMode`

```sml
val outputPortBufferMode : ScmVal.scm_val -> ScmVal.buffer_mode port_res
```

`outputPortBufferMode p` returns the buffer mode of output port `p`.

### <a name="val-porthasposition"></a>`portHasPosition`

```sml
val portHasPosition : ScmVal.scm_val -> bool
```

`portHasPosition p` tests whether `p` supports querying its position.

### <a name="val-porthassetposition"></a>`portHasSetPosition`

```sml
val portHasSetPosition : ScmVal.scm_val -> bool
```

`portHasSetPosition p` tests whether `p` supports seeking to a position.

### <a name="val-portposition"></a>`portPosition`

```sml
val portPosition : ScmVal.scm_val -> int port_res
```

`portPosition p` returns the current byte or character offset of `p`.

### <a name="val-setportposition"></a>`setPortPosition`

```sml
val setPortPosition : ScmVal.scm_val * int -> unit port_res
```

`setPortPosition (p, pos)` seeks `p` to position `pos`.

### <a name="val-closeport"></a>`closePort`

```sml
val closePort : ScmVal.scm_val -> unit port_res
```

`closePort p` flushes and closes `p`.

### <a name="val-flushoutputport"></a>`flushOutputPort`

```sml
val flushOutputPort : ScmVal.scm_val -> unit port_res
```

`flushOutputPort p` flushes any buffered output on `p`.

### <a name="val-transcripton"></a>`transcriptOn`

```sml
val transcriptOn : string -> unit port_res
```

`transcriptOn path` opens transcript mirroring of standard output to `path`.

### <a name="val-transcriptoff"></a>`transcriptOff`

```sml
val transcriptOff : unit -> unit
```

`transcriptOff ()` closes any active transcript file.

## Binary I/O

### <a name="val-getu8"></a>`getU8`

```sml
val getU8 : ScmVal.scm_val -> ScmVal.scm_val port_res
```

`getU8 p` reads and consumes the next byte (or `Eof`) from binary input port `p`.

### <a name="val-lookaheadu8"></a>`lookaheadU8`

```sml
val lookaheadU8 : ScmVal.scm_val -> ScmVal.scm_val port_res
```

`lookaheadU8 p` peeks the next byte (or `Eof`) on binary input port `p`.

### <a name="val-getbytevectorn"></a>`getBytevectorN`

```sml
val getBytevectorN : ScmVal.scm_val * int -> ScmVal.scm_val port_res
```

`getBytevectorN (p, n)` reads up to `n` bytes from binary input port `p`.

### <a name="val-getbytevectornmut"></a>`getBytevectorNMut`

```sml
val getBytevectorNMut : ScmVal.scm_val * Word8Array.array * int * int -> ScmVal.scm_val port_res
```

`getBytevectorNMut (p, arr, start, count)` reads into `arr` at `start`.

### <a name="val-getbytevectorsome"></a>`getBytevectorSome`

```sml
val getBytevectorSome : ScmVal.scm_val -> ScmVal.scm_val port_res
```

`getBytevectorSome p` reads one or more available bytes from `p`.

### <a name="val-getbytevectorall"></a>`getBytevectorAll`

```sml
val getBytevectorAll : ScmVal.scm_val -> ScmVal.scm_val port_res
```

`getBytevectorAll p` reads all remaining bytes until EOF from `p`.

### <a name="val-putu8"></a>`putU8`

```sml
val putU8 : ScmVal.scm_val * int -> unit port_res
```

`putU8 (p, b)` writes octet `b` to binary output port `p`.

### <a name="val-putbytevector"></a>`putBytevector`

```sml
val putBytevector : ScmVal.scm_val * Word8Vector.vector * int * int -> unit port_res
```

`putBytevector (p, vec, start, count)` writes a slice of `vec` to `p`.

### <a name="val-isu8ready"></a>`isU8Ready`

```sml
val isU8Ready : ScmVal.scm_val -> bool port_res
```

`isU8Ready p` tests whether a byte can be read from `p` without blocking.

## Textual I/O &amp; value formatting

### <a name="val-getchar"></a>`getChar`

```sml
val getChar : ScmVal.scm_val -> ScmVal.scm_val port_res
```

`getChar p` reads and consumes the next character (or `Eof`) from textual port `p`.

### <a name="val-lookaheadchar"></a>`lookaheadChar`

```sml
val lookaheadChar : ScmVal.scm_val -> ScmVal.scm_val port_res
```

`lookaheadChar p` peeks the next character (or `Eof`) on textual port `p`.

### <a name="val-getstringn"></a>`getStringN`

```sml
val getStringN : ScmVal.scm_val * int -> ScmVal.scm_val port_res
```

`getStringN (p, n)` reads up to `n` characters from textual input port `p`.

### <a name="val-getstringnmut"></a>`getStringNMut`

```sml
val getStringNMut : ScmVal.scm_val * int array * int * int -> ScmVal.scm_val port_res
```

`getStringNMut (p, arr, start, count)` reads up to `count` characters into `arr`.

### <a name="val-getstringall"></a>`getStringAll`

```sml
val getStringAll : ScmVal.scm_val -> ScmVal.scm_val port_res
```

`getStringAll p` reads all remaining characters until EOF from `p`.

### <a name="val-getline"></a>`getLine`

```sml
val getLine : ScmVal.scm_val -> ScmVal.scm_val port_res
```

`getLine p` reads the next line (excluding EOL) or `Eof` from textual port `p`.

### <a name="val-putchar"></a>`putChar`

```sml
val putChar : ScmVal.scm_val * int -> unit port_res
```

`putChar (p, cp)` writes Unicode scalar `cp` to textual output port `p`.

### <a name="val-putstring"></a>`putString`

```sml
val putString : ScmVal.scm_val * int array * int * int -> unit port_res
```

`putString (p, arr, start, count)` writes a slice of scalar array `arr` to `p`.

### <a name="val-ischarready"></a>`isCharReady`

```sml
val isCharReady : ScmVal.scm_val -> bool port_res
```

`isCharReady p` tests whether a character can be read from `p` without blocking.

### <a name="val-isporteof"></a>`isPortEof`

```sml
val isPortEof : ScmVal.scm_val -> bool port_res
```

`isPortEof p` tests whether the next read on `p` would yield EOF.

### <a name="val-formatvalue"></a>`formatValue`

```sml
val formatValue : write_mode -> ScmVal.scm_val -> string
```

`formatValue (mode, v)` renders `v` as a string using `mode` (with datum labels on cycles).

### <a name="val-writevalue"></a>`writeValue`

```sml
val writeValue : write_mode * ScmVal.scm_val * ScmVal.scm_val -> unit port_res
```

`writeValue (mode, v, p)` writes `v` formatted in `mode` to textual output port `p`.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_ports\_sig.sml; do not edit.</sub>
