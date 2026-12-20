# structure ScmPorts

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmPorts**

|  |  |
| --- | --- |
| Signature | [`SCM_PORTS`](../sig/SCM_PORTS.md) |
| Status | required |
| Members | 63 |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_ports.sml](../../../../../lib/language/scheme/runtime/scm_ports.sml) |

## Synopsis

```sml
structure ScmPorts :> SCM_PORTS
```

## Members

What each means is on [`SCM_PORTS`](../sig/SCM_PORTS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`port_res`](../sig/SCM_PORTS.md#type-port_res) | `PortOk` &#124; `PortErr` |
| datatype | [`write_mode`](../sig/SCM_PORTS.md#type-write_mode) | `ModeWrite` &#124; `ModeWriteShared` &#124; `ModeWriteSimple` &#124; `ModeDisplay` |
| val | [`closePort`](../sig/SCM_PORTS.md#val-closeport) | `ScmVal.scm_val -> unit port_res` |
| val | [`currentErrorPort`](../sig/SCM_PORTS.md#val-currenterrorport) | `ScmVal.scm_val ref` |
| val | [`currentInputPort`](../sig/SCM_PORTS.md#val-currentinputport) | `ScmVal.scm_val ref` |
| val | [`currentOutputPort`](../sig/SCM_PORTS.md#val-currentoutputport) | `ScmVal.scm_val ref` |
| val | [`flushOutputPort`](../sig/SCM_PORTS.md#val-flushoutputport) | `ScmVal.scm_val -> unit port_res` |
| val | [`formatValue`](../sig/SCM_PORTS.md#val-formatvalue) | `write_mode -> ScmVal.scm_val -> string` |
| val | [`getBytevectorAll`](../sig/SCM_PORTS.md#val-getbytevectorall) | `ScmVal.scm_val -> ScmVal.scm_val port_res` |
| val | [`getBytevectorN`](../sig/SCM_PORTS.md#val-getbytevectorn) | `ScmVal.scm_val * int -> ScmVal.scm_val port_res` |
| val | [`getBytevectorNMut`](../sig/SCM_PORTS.md#val-getbytevectornmut) | `ScmVal.scm_val * Word8Array.array * int * int -> ScmVal.scm_val port_res` |
| val | [`getBytevectorSome`](../sig/SCM_PORTS.md#val-getbytevectorsome) | `ScmVal.scm_val -> ScmVal.scm_val port_res` |
| val | [`getChar`](../sig/SCM_PORTS.md#val-getchar) | `ScmVal.scm_val -> ScmVal.scm_val port_res` |
| val | [`getLine`](../sig/SCM_PORTS.md#val-getline) | `ScmVal.scm_val -> ScmVal.scm_val port_res` |
| val | [`getStringAll`](../sig/SCM_PORTS.md#val-getstringall) | `ScmVal.scm_val -> ScmVal.scm_val port_res` |
| val | [`getStringN`](../sig/SCM_PORTS.md#val-getstringn) | `ScmVal.scm_val * int -> ScmVal.scm_val port_res` |
| val | [`getStringNMut`](../sig/SCM_PORTS.md#val-getstringnmut) | `ScmVal.scm_val * int array * int * int -> ScmVal.scm_val port_res` |
| val | [`getU8`](../sig/SCM_PORTS.md#val-getu8) | `ScmVal.scm_val -> ScmVal.scm_val port_res` |
| val | [`isBinaryPort`](../sig/SCM_PORTS.md#val-isbinaryport) | `ScmVal.scm_val -> bool` |
| val | [`isCharReady`](../sig/SCM_PORTS.md#val-ischarready) | `ScmVal.scm_val -> bool port_res` |
| val | [`isInputPort`](../sig/SCM_PORTS.md#val-isinputport) | `ScmVal.scm_val -> bool` |
| val | [`isOutputPort`](../sig/SCM_PORTS.md#val-isoutputport) | `ScmVal.scm_val -> bool` |
| val | [`isPort`](../sig/SCM_PORTS.md#val-isport) | `ScmVal.scm_val -> bool` |
| val | [`isPortClosed`](../sig/SCM_PORTS.md#val-isportclosed) | `ScmVal.scm_val -> bool port_res` |
| val | [`isPortEof`](../sig/SCM_PORTS.md#val-isporteof) | `ScmVal.scm_val -> bool port_res` |
| val | [`isTextualPort`](../sig/SCM_PORTS.md#val-istextualport) | `ScmVal.scm_val -> bool` |
| val | [`isU8Ready`](../sig/SCM_PORTS.md#val-isu8ready) | `ScmVal.scm_val -> bool port_res` |
| val | [`latin1Codec`](../sig/SCM_PORTS.md#val-latin1codec) | `ScmVal.port_codec` |
| val | [`lookaheadChar`](../sig/SCM_PORTS.md#val-lookaheadchar) | `ScmVal.scm_val -> ScmVal.scm_val port_res` |
| val | [`lookaheadU8`](../sig/SCM_PORTS.md#val-lookaheadu8) | `ScmVal.scm_val -> ScmVal.scm_val port_res` |
| val | [`makeCustomBinaryInputOutputPort`](../sig/SCM_PORTS.md#val-makecustombinaryinputoutputport) | `string * (Word8Array.array * int * int -> int) * (Word8Vector.vector * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val` |
| val | [`makeCustomBinaryInputPort`](../sig/SCM_PORTS.md#val-makecustombinaryinputport) | `string * (Word8Array.array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val` |
| val | [`makeCustomBinaryOutputPort`](../sig/SCM_PORTS.md#val-makecustombinaryoutputport) | `string * (Word8Vector.vector * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val` |
| val | [`makeCustomTextualInputOutputPort`](../sig/SCM_PORTS.md#val-makecustomtextualinputoutputport) | `string * (int array * int * int -> int) * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val` |
| val | [`makeCustomTextualInputPort`](../sig/SCM_PORTS.md#val-makecustomtextualinputport) | `string * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val` |
| val | [`makeCustomTextualOutputPort`](../sig/SCM_PORTS.md#val-makecustomtextualoutputport) | `string * (int array * int * int -> int) * (unit -> int) option * (int -> unit) option * (unit -> unit) option -> ScmVal.scm_val` |
| val | [`makeTranscoder`](../sig/SCM_PORTS.md#val-maketranscoder) | `ScmVal.port_codec * ScmVal.port_eol * ScmVal.port_err_mode -> ScmVal.transcoder` |
| val | [`nativeEolStyle`](../sig/SCM_PORTS.md#val-nativeeolstyle) | `ScmVal.port_eol` |
| val | [`nativeTranscoder`](../sig/SCM_PORTS.md#val-nativetranscoder) | `ScmVal.transcoder` |
| val | [`openBytevectorInputPort`](../sig/SCM_PORTS.md#val-openbytevectorinputport) | `Word8Vector.vector * ScmVal.transcoder option -> ScmVal.scm_val` |
| val | [`openBytevectorOutputPort`](../sig/SCM_PORTS.md#val-openbytevectoroutputport) | `ScmVal.transcoder option -> ScmVal.scm_val * (unit -> ScmVal.scm_val)` |
| val | [`openFileInputOutputPort`](../sig/SCM_PORTS.md#val-openfileinputoutputport) | `string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res` |
| val | [`openFileInputPort`](../sig/SCM_PORTS.md#val-openfileinputport) | `string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res` |
| val | [`openFileOutputPort`](../sig/SCM_PORTS.md#val-openfileoutputport) | `string * string list * ScmVal.buffer_mode * ScmVal.transcoder option -> ScmVal.scm_val port_res` |
| val | [`openStringInputPort`](../sig/SCM_PORTS.md#val-openstringinputport) | `string -> ScmVal.scm_val` |
| val | [`openStringOutputPort`](../sig/SCM_PORTS.md#val-openstringoutputport) | `unit -> ScmVal.scm_val * (unit -> string)` |
| val | [`outputPortBufferMode`](../sig/SCM_PORTS.md#val-outputportbuffermode) | `ScmVal.scm_val -> ScmVal.buffer_mode port_res` |
| val | [`portHasPosition`](../sig/SCM_PORTS.md#val-porthasposition) | `ScmVal.scm_val -> bool` |
| val | [`portHasSetPosition`](../sig/SCM_PORTS.md#val-porthassetposition) | `ScmVal.scm_val -> bool` |
| val | [`portPosition`](../sig/SCM_PORTS.md#val-portposition) | `ScmVal.scm_val -> int port_res` |
| val | [`portTranscoder`](../sig/SCM_PORTS.md#val-porttranscoder) | `ScmVal.scm_val -> ScmVal.transcoder option port_res` |
| val | [`putBytevector`](../sig/SCM_PORTS.md#val-putbytevector) | `ScmVal.scm_val * Word8Vector.vector * int * int -> unit port_res` |
| val | [`putChar`](../sig/SCM_PORTS.md#val-putchar) | `ScmVal.scm_val * int -> unit port_res` |
| val | [`putString`](../sig/SCM_PORTS.md#val-putstring) | `ScmVal.scm_val * int array * int * int -> unit port_res` |
| val | [`putU8`](../sig/SCM_PORTS.md#val-putu8) | `ScmVal.scm_val * int -> unit port_res` |
| val | [`resetStandardPorts`](../sig/SCM_PORTS.md#val-resetstandardports) | `unit -> unit` |
| val | [`setPortPosition`](../sig/SCM_PORTS.md#val-setportposition) | `ScmVal.scm_val * int -> unit port_res` |
| val | [`transcodedPort`](../sig/SCM_PORTS.md#val-transcodedport) | `ScmVal.scm_val * ScmVal.transcoder -> ScmVal.scm_val port_res` |
| val | [`transcriptOff`](../sig/SCM_PORTS.md#val-transcriptoff) | `unit -> unit` |
| val | [`transcriptOn`](../sig/SCM_PORTS.md#val-transcripton) | `string -> unit port_res` |
| val | [`utf16Codec`](../sig/SCM_PORTS.md#val-utf16codec) | `ScmVal.port_codec` |
| val | [`utf8Codec`](../sig/SCM_PORTS.md#val-utf8codec) | `ScmVal.port_codec` |
| val | [`writeValue`](../sig/SCM_PORTS.md#val-writevalue) | `write_mode * ScmVal.scm_val * ScmVal.scm_val -> unit port_res` |

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_ports.sml; do not edit.</sub>
