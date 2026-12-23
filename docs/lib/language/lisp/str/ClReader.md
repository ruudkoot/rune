# structure ClReader

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClReader**

|  |  |
| --- | --- |
| Signature | [`CL_READER`](../sig/CL_READER.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/language/lisp/syntax/cl\_reader.sml](../../../../../lib/language/lisp/syntax/cl_reader.sml) |

## Synopsis

```sml
structure ClReader :> CL_READER
```

Full ANSI Common Lisp Chapter 2/23 programmable reader, span-preserving
datum AST, numeric literal parser, `#` dispatch macros, `#n=`/`#n#` datum
labels, and interactive completeness probe.

## Members

What each means is on [`CL_READER`](../sig/CL_READER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`atom`](../sig/CL_READER.md#type-atom) | `ANil` &#124; `AT` &#124; `ASym` &#124; `AChar` &#124; `ANum` |
| datatype | [`completeness_status`](../sig/CL_READER.md#type-completeness_status) | `Complete` &#124; `Incomplete` &#124; `Invalid` |
| type | [`config`](../sig/CL_READER.md#type-config) | `{defaultFloatFormat : float_format ref, evalHook : (spanned -> spanned) option ref, features : ClSym.sym list ref, package : ClPackage.package ref, pkgReg : ClPackage.registry, readBase : int ref, readEval : bool ref, readSuppress : bool ref, readtable : spanned ClReadtable.readtable ref}` |
| datatype | [`datum`](../sig/CL_READER.md#type-datum) | `DAtom` &#124; `DStr` &#124; `DCons` &#124; `DVec` &#124; `DBitVec` &#124; `DPath` &#124; `DStruct` &#124; `DArray` &#124; `DLabelDef` &#124; `DLabelRef` |
| datatype | [`err_kind`](../sig/CL_READER.md#type-err_kind) | `ErrEof` &#124; `ErrSyntax` &#124; `ErrPackage` &#124; `ErrReadEval` |
| datatype | [`float_format`](../sig/CL_READER.md#type-float_format) | `ShortFloat` &#124; `SingleFloat` &#124; `DoubleFloat` &#124; `LongFloat` |
| datatype | [`input_source`](../sig/CL_READER.md#type-input_source) | `SrcBytes` &#124; `SrcCodeArray` &#124; `SrcCallbacks` |
| datatype | [`num_lit`](../sig/CL_READER.md#type-num_lit) | `NumInt` &#124; `NumRat` &#124; `NumSFloat` &#124; `NumDFloat` &#124; `NumComp` |
| datatype | [`spanned`](../sig/CL_READER.md#type-spanned) | `Spanned` |
| datatype | [`spanned_node`](../sig/CL_READER.md#type-spanned_node) | `SAtom` &#124; `SStr` &#124; `SCons` &#124; `SVec` &#124; `SBitVec` &#124; `SPath` &#124; `SStruct` &#124; `SArray` &#124; `SLabelDef` &#124; `SLabelRef` |
| type | [`stream`](../sig/CL_READER.md#type-stream) | *a type of its own* |
| exception | [`ReadError`](../sig/CL_READER.md#exn-readerror) | `of {kind : err_kind, message : string, span : {col : int, endCol : int, endLine : int, file : string, line : int}}` |
| val | [`completeness`](../sig/CL_READER.md#val-completeness) | `config * string -> completeness_status` |
| val | [`defaultConfig`](../sig/CL_READER.md#val-defaultconfig) | `ClPackage.registry -> config` |
| val | [`equal`](../sig/CL_READER.md#val-equal) | `datum * datum -> bool` |
| val | [`formatError`](../sig/CL_READER.md#val-formaterror) | `{kind : err_kind, message : string, span : {col : int, endCol : int, endLine : int, file : string, line : int}} -> string` |
| val | [`fromPlain`](../sig/CL_READER.md#val-fromplain) | `datum -> spanned` |
| val | [`isComplete`](../sig/CL_READER.md#val-iscomplete) | `config * string -> bool` |
| val | [`nodeOf`](../sig/CL_READER.md#val-nodeof) | `spanned -> spanned_node` |
| val | [`numLitEq`](../sig/CL_READER.md#val-numliteq) | `num_lit * num_lit -> bool` |
| val | [`openInStream`](../sig/CL_READER.md#val-openinstream) | `config * string * TextIO.instream -> stream` |
| val | [`openInputSource`](../sig/CL_READER.md#val-openinputsource) | `config * string * input_source * bool -> stream` |
| val | [`openString`](../sig/CL_READER.md#val-openstring) | `config * string * string -> stream` |
| val | [`quasiquoteSym`](../sig/CL_READER.md#val-quasiquotesym) | `ClSym.sym` |
| val | [`read`](../sig/CL_READER.md#val-read) | `stream -> spanned option` |
| val | [`readAll`](../sig/CL_READER.md#val-readall) | `config * string * string -> spanned list` |
| val | [`readAllPlain`](../sig/CL_READER.md#val-readallplain) | `config * string * string -> datum list` |
| val | [`readDelimitedList`](../sig/CL_READER.md#val-readdelimitedlist) | `stream * int * bool -> spanned list` |
| val | [`readFromString`](../sig/CL_READER.md#val-readfromstring) | `config * string -> spanned option * int` |
| val | [`readFromStringRange`](../sig/CL_READER.md#val-readfromstringrange) | `config * string * int * int option * bool -> spanned option * int` |
| val | [`readPreservingWhitespace`](../sig/CL_READER.md#val-readpreservingwhitespace) | `stream -> spanned option` |
| val | [`setOpaqueSeqHook`](../sig/CL_READER.md#val-setopaqueseqhook) | `(ClSym.sym -> spanned list option) -> unit` |
| val | [`setOpaqueStrHook`](../sig/CL_READER.md#val-setopaquestrhook) | `(ClSym.sym -> string option) -> unit` |
| val | [`spanOf`](../sig/CL_READER.md#val-spanof) | `spanned -> {col : int, endCol : int, endLine : int, file : string, line : int}` |
| val | [`streamPos`](../sig/CL_READER.md#val-streampos) | `stream -> {col : int, line : int, offset : int}` |
| val | [`toPlain`](../sig/CL_READER.md#val-toplain) | `spanned -> datum` |
| val | [`unquoteNsplicingSym`](../sig/CL_READER.md#val-unquotensplicingsym) | `ClSym.sym` |
| val | [`unquoteSplicingSym`](../sig/CL_READER.md#val-unquotesplicingsym) | `ClSym.sym` |
| val | [`unquoteSym`](../sig/CL_READER.md#val-unquotesym) | `ClSym.sym` |

---

<sub>Generated by runedoc from lib/language/lisp/syntax/cl\_reader.sml; do not edit.</sub>
