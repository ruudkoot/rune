# structure PlIo

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlIo**

|  |  |
| --- | --- |
| Signature | [`PL_IO`](../sig/PL_IO.md) |
| Status | required |
| Members | 53 |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_io.sml](../../../../../lib/language/prolog/runtime/pl_io.sml) |

## Synopsis

```sml
structure PlIo : PL_IO
```

ISO/IEC 13211-1 Clauses 8.11-8.14 stream manager and term I/O
(pl\_io\_sig.sml).

## Members

What each means is on [`PL_IO`](../sig/PL_IO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`eof_action`](../sig/PL_IO.md#type-eof_action) | `EofError` &#124; `EofCode` &#124; `EofReset` |
| datatype | [`eof_state`](../sig/PL_IO.md#type-eof_state) | `EofNot` &#124; `EofAt` &#124; `EofPast` |
| datatype | [`io_mode`](../sig/PL_IO.md#type-io_mode) | `ModeRead` &#124; `ModeWrite` &#124; `ModeAppend` |
| type | [`open_opts`](../sig/PL_IO.md#type-open_opts) | `{alias : string option, eofAction : eof_action, reposition : bool, streamType : stream_type}` |
| type | [`position`](../sig/PL_IO.md#type-position) | `{byteOffset : int, charCount : int, lineCount : int, linePos : int}` |
| type | [`read_result`](../sig/PL_IO.md#type-read_result) | `{singletons : (string * PlTerm.term) list, term : PlTerm.term, variableNames : (string * PlTerm.term) list, variables : PlTerm.term list}` |
| type | [`state`](../sig/PL_IO.md#type-state) | `{aliases : (string * int) list ref, curIn : int ref, curOut : int ref, streams : {backend : backend, byteOffset : int ref, charCount : int ref, closed : bool ref, eofAction : eof_action, eofState : eof_state ref, fileName : string option, id : int, isStandard : bool, lineCount : int ref, linePos : int ref, mode : io_mode, peekBuf : int list ref, reposition : bool, streamType : stream_type} option DynArray.t}` |
| type | [`stream_id`](../sig/PL_IO.md#type-stream_id) | `int` |
| datatype | [`stream_prop`](../sig/PL_IO.md#type-stream_prop) | `PropFileName` &#124; `PropMode` &#124; `PropInput` &#124; `PropOutput` &#124; `PropAlias` &#124; `PropPosition` &#124; `PropEndOfStream` &#124; `PropEofAction` &#124; `PropReposition` &#124; `PropType` |
| datatype | [`stream_type`](../sig/PL_IO.md#type-stream_type) | `TypeText` &#124; `TypeBinary` |
| type | [`write_opts`](../sig/PL_IO.md#type-write_opts) | `{ignoreOps : bool, maxDepth : int option, numbervars : bool, opTable : PlOp.table, quoted : bool, variableNames : (string * PlTerm.term) list}` |
| exception | [`IoError`](../sig/PL_IO.md#exn-ioerror) | `of PlTerm.term` |
| val | [`allStreams`](../sig/PL_IO.md#val-allstreams) | `state -> int list` |
| val | [`astToTerm`](../sig/PL_IO.md#val-asttoterm) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlAst.term -> read_result` |
| val | [`atEndOfStream`](../sig/PL_IO.md#val-atendofstream) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> eof_state` |
| val | [`close`](../sig/PL_IO.md#val-close) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int * bool -> unit` |
| val | [`create`](../sig/PL_IO.md#val-create) | `unit -> state` |
| val | [`currentInput`](../sig/PL_IO.md#val-currentinput) | `state -> int` |
| val | [`currentOutput`](../sig/PL_IO.md#val-currentoutput) | `state -> int` |
| val | [`defaultOpenOpts`](../sig/PL_IO.md#val-defaultopenopts) | `open_opts` |
| val | [`defaultWriteOpts`](../sig/PL_IO.md#val-defaultwriteopts) | `write_opts` |
| val | [`flushAll`](../sig/PL_IO.md#val-flushall) | `state -> unit` |
| val | [`flushOutput`](../sig/PL_IO.md#val-flushoutput) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> unit` |
| val | [`formatTerm`](../sig/PL_IO.md#val-formatterm) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term * write_opts -> string` |
| val | [`getByte`](../sig/PL_IO.md#val-getbyte) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> int` |
| val | [`getChar`](../sig/PL_IO.md#val-getchar) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> string` |
| val | [`getCode`](../sig/PL_IO.md#val-getcode) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> int` |
| val | [`getPosition`](../sig/PL_IO.md#val-getposition) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> position` |
| val | [`getStringOut`](../sig/PL_IO.md#val-getstringout) | `state * int -> string` |
| val | [`openFile`](../sig/PL_IO.md#val-openfile) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * string * io_mode * open_opts -> int` |
| val | [`openStringIn`](../sig/PL_IO.md#val-openstringin) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * string * open_opts -> int` |
| val | [`openStringOut`](../sig/PL_IO.md#val-openstringout) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * open_opts -> int` |
| val | [`peekByte`](../sig/PL_IO.md#val-peekbyte) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> int` |
| val | [`peekChar`](../sig/PL_IO.md#val-peekchar) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> string` |
| val | [`peekCode`](../sig/PL_IO.md#val-peekcode) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> int` |
| val | [`positionToTerm`](../sig/PL_IO.md#val-positiontoterm) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * position -> PlTerm.term` |
| val | [`putByte`](../sig/PL_IO.md#val-putbyte) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int * int -> unit` |
| val | [`putChar`](../sig/PL_IO.md#val-putchar) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int * string -> unit` |
| val | [`putCode`](../sig/PL_IO.md#val-putcode) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int * int -> unit` |
| val | [`putString`](../sig/PL_IO.md#val-putstring) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int * string -> unit` |
| val | [`readTerm`](../sig/PL_IO.md#val-readterm) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int * {lexer : {backQuotes : PlLexer.back_quotes, charConvTable : PlLexer.char_conv, charConversion : bool, characterEscapes : bool, doubleQuotes : PlLexer.double_quotes, rationals : bool, swiDicts : bool, swiStrings : bool, unicodeIdentifiers : bool}, ops : PlOp.table} -> read_result` |
| val | [`resolveStream`](../sig/PL_IO.md#val-resolvestream) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * PlTerm.term * string -> int` |
| val | [`setCurrentInput`](../sig/PL_IO.md#val-setcurrentinput) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> unit` |
| val | [`setCurrentOutput`](../sig/PL_IO.md#val-setcurrentoutput) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> unit` |
| val | [`setPosition`](../sig/PL_IO.md#val-setposition) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int * position -> unit` |
| val | [`streamProperties`](../sig/PL_IO.md#val-streamproperties) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int -> stream_prop list` |
| val | [`streamTerm`](../sig/PL_IO.md#val-streamterm) | `int -> PlTerm.term` |
| val | [`termToAst`](../sig/PL_IO.md#val-termtoast) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term * write_opts -> PlAst.term` |
| val | [`termToPosition`](../sig/PL_IO.md#val-termtoposition) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term * string -> position` |
| val | [`userErrorId`](../sig/PL_IO.md#val-usererrorid) | `int` |
| val | [`userInputId`](../sig/PL_IO.md#val-userinputid) | `int` |
| val | [`userOutputId`](../sig/PL_IO.md#val-useroutputid) | `int` |
| val | [`writeTerm`](../sig/PL_IO.md#val-writeterm) | `{atoms : StringIntern.table, cp_gen : int ref, functors : table, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option DynArray.t, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * state * int * PlTerm.term * write_opts -> unit` |

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_io.sml; do not edit.</sub>
