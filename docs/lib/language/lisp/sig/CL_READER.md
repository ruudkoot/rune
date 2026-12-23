# signature CL_READER

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_READER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/syntax/cl\_reader\_sig.sml](../../../../../lib/language/lisp/syntax/cl_reader_sig.sml) |

## Synopsis

```sml
signature CL_READER
structure ClReader :> CL_READER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClReader`](../str/ClReader.md) | Full ANSI Common Lisp Chapter 2/23 programmable reader, span-preserving datum AST, numeric literal parser, `#` dispatch macros, `#n=`/`#n#` datum labels, and interactive completeness probe. | [lib/language/lisp/syntax/cl\_reader.sml](../../../../../lib/language/lisp/syntax/cl_reader.sml) |

Full ANSI Common Lisp Chapter 2/23 programmable reader, span-preserving
datum AST, numeric literal parser, `#` dispatch macros, `#n=`/`#n#` datum
labels, and interactive completeness probe (docs/plans/language/lisp.md, M4).

## Contents

[Numeric and datum AST types](#numeric-and-datum-ast-types) &middot;
[Errors and reader configuration](#errors-and-reader-configuration) &middot;
[Canonical backquote marker symbols](#canonical-backquote-marker-symbols) &middot;
[Configuration and stream construction](#configuration-and-stream-construction) &middot;
[ANSI reader entry points](#ansi-reader-entry-points) &middot;
[Interactive REPL completeness and datum utilities](#interactive-repl-completeness-and-datum-utilities)

## Interface

<pre>
signature CL_READER =
sig
  datatype <a href="#type-float_format">float_format</a> =
      <a href="#con-shortfloat">ShortFloat</a>
    | <a href="#con-singlefloat">SingleFloat</a>
    | <a href="#con-doublefloat">DoubleFloat</a>
    | <a href="#con-longfloat">LongFloat</a>
  datatype <a href="#type-num_lit">num_lit</a> =
      <a href="#con-numint">NumInt</a> of IntInf.int
    | <a href="#con-numrat">NumRat</a> of IntInf.int * IntInf.int
    | <a href="#con-numsfloat">NumSFloat</a> of real
    | <a href="#con-numdfloat">NumDFloat</a> of real
    | <a href="#con-numcomp">NumComp</a> of num_lit * num_lit
  datatype <a href="#type-atom">atom</a> =
      <a href="#con-anil">ANil</a>
    | <a href="#con-at">AT</a>
    | <a href="#con-asym">ASym</a> of ClSym.sym
    | <a href="#con-achar">AChar</a> of int
    | <a href="#con-anum">ANum</a> of num_lit
  datatype <a href="#type-datum">datum</a> =
      <a href="#con-datom">DAtom</a> of atom
    | <a href="#con-dstr">DStr</a> of string
    | <a href="#con-dcons">DCons</a> of datum * datum
    | <a href="#con-dvec">DVec</a> of datum vector
    | <a href="#con-dbitvec">DBitVec</a> of bool vector
    | <a href="#con-dpath">DPath</a> of string
    | <a href="#con-dstruct">DStruct</a> of {<a href="#fld-dstruct.typename">typeName</a> : ClSym.sym, <a href="#fld-dstruct.slots">slots</a> : (ClSym.sym * datum) list}
    | <a href="#con-darray">DArray</a> of {<a href="#fld-darray.rank">rank</a> : int, <a href="#fld-darray.dims">dims</a> : int list, <a href="#fld-darray.elems">elems</a> : datum vector}
    | <a href="#con-dlabeldef">DLabelDef</a> of int * datum
    | <a href="#con-dlabelref">DLabelRef</a> of int
  datatype <a href="#type-spanned_node">spanned_node</a> =
      <a href="#con-satom">SAtom</a> of atom
    | <a href="#con-sstr">SStr</a> of string
    | <a href="#con-scons">SCons</a> of spanned * spanned
    | <a href="#con-svec">SVec</a> of spanned vector
    | <a href="#con-sbitvec">SBitVec</a> of bool vector
    | <a href="#con-spath">SPath</a> of string
    | <a href="#con-sstruct">SStruct</a> of {<a href="#fld-sstruct.typename">typeName</a> : ClSym.sym, <a href="#fld-sstruct.slots">slots</a> : (ClSym.sym * spanned) list}
    | <a href="#con-sarray">SArray</a> of {<a href="#fld-sarray.rank">rank</a> : int, <a href="#fld-sarray.dims">dims</a> : int list, <a href="#fld-sarray.elems">elems</a> : spanned vector}
    | <a href="#con-slabeldef">SLabelDef</a> of int * spanned
    | <a href="#con-slabelref">SLabelRef</a> of int
  and <a href="#type-spanned">spanned</a> = <a href="#con-spanned">Spanned</a> of spanned_node * ClSource.span
  datatype <a href="#type-err_kind">err_kind</a> =
      <a href="#con-erreof">ErrEof</a>
    | <a href="#con-errsyntax">ErrSyntax</a>
    | <a href="#con-errpackage">ErrPackage</a>
    | <a href="#con-errreadeval">ErrReadEval</a>
  exception <a href="#exn-readerror">ReadError</a> of {<a href="#fld-readerror.span">span</a> : ClSource.span, <a href="#fld-readerror.kind">kind</a> : err_kind, <a href="#fld-readerror.message">message</a> : string}
  datatype <a href="#type-completeness_status">completeness_status</a> =
      <a href="#con-complete">Complete</a>
    | <a href="#con-incomplete">Incomplete</a>
    | <a href="#con-invalid">Invalid</a> of ClSource.span * string
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.pkgreg">pkgReg</a> : ClPackage.registry,
    <a href="#fld-config.package">package</a> : ClPackage.package ref,
    <a href="#fld-config.readtable">readtable</a> : spanned ClReadtable.readtable ref,
    <a href="#fld-config.readbase">readBase</a> : int ref,
    <a href="#fld-config.readsuppress">readSuppress</a> : bool ref,
    <a href="#fld-config.readeval">readEval</a> : bool ref,
    <a href="#fld-config.defaultfloatformat">defaultFloatFormat</a> : float_format ref,
    <a href="#fld-config.features">features</a> : ClSym.sym list ref,
    <a href="#fld-config.evalhook">evalHook</a> : (spanned -&gt; spanned) option ref
  }
  type <a href="#type-stream">stream</a>
  datatype <a href="#type-input_source">input_source</a> =
    <a href="#con-srcbytes">SrcBytes</a> of {
      <a href="#fld-srcbytes.buf">buf</a> : Word8Vector.vector ref,
      <a href="#fld-srcbytes.pos">pos</a> : int ref,
      <a href="#fld-srcbytes.unread">unread</a> : int list ref,
      <a href="#fld-srcbytes.latin1">latin1</a> : bool,
      <a href="#fld-srcbytes.refill">refill</a> : unit -&gt; bool,
      <a href="#fld-srcbytes.readslow">readSlow</a> : unit -&gt; int option,
      <a href="#fld-srcbytes.unreadslow">unreadSlow</a> : int -&gt; unit
    }
  | <a href="#con-srccodearray">SrcCodeArray</a> of {
      <a href="#fld-srccodearray.codes">codes</a> : int array,
      <a href="#fld-srccodearray.cursor">cursor</a> : int ref,
      <a href="#fld-srccodearray.endidx">endIdx</a> : int,
      <a href="#fld-srccodearray.unread">unread</a> : int list ref
    }
  | <a href="#con-srccallbacks">SrcCallbacks</a> of {
      <a href="#fld-srccallbacks.readchar">readChar</a> : unit -&gt; int option,
      <a href="#fld-srccallbacks.unreadchar">unreadChar</a> : int -&gt; unit,
      <a href="#fld-srccallbacks.peekchar">peekChar</a> : unit -&gt; int option
    }
  val <a href="#val-quasiquotesym">quasiquoteSym</a> : ClSym.sym
  val <a href="#val-unquotesym">unquoteSym</a> : ClSym.sym
  val <a href="#val-unquotesplicingsym">unquoteSplicingSym</a> : ClSym.sym
  val <a href="#val-unquotensplicingsym">unquoteNsplicingSym</a> : ClSym.sym
  val <a href="#val-defaultconfig">defaultConfig</a> : ClPackage.registry -&gt; config
  val <a href="#val-openstring">openString</a> : config * string * string -&gt; stream
  val <a href="#val-openinstream">openInStream</a> : config * string * TextIO.instream -&gt; stream
  val <a href="#val-openinputsource">openInputSource</a> : config * string * input_source * bool -&gt; stream
  val <a href="#val-streampos">streamPos</a> : stream -&gt; {<a href="#fld-streampos.line">line</a> : int, <a href="#fld-streampos.col">col</a> : int, <a href="#fld-streampos.offset">offset</a> : int}
  val <a href="#val-read">read</a> : stream -&gt; spanned option
  val <a href="#val-readpreservingwhitespace">readPreservingWhitespace</a> : stream -&gt; spanned option
  val <a href="#val-readdelimitedlist">readDelimitedList</a> : stream * int * bool -&gt; spanned list
  val <a href="#val-readfromstring">readFromString</a> : config * string -&gt; spanned option * int
  val <a href="#val-readfromstringrange">readFromStringRange</a> : config * string * int * int option * bool -&gt; spanned option * int
  val <a href="#val-readall">readAll</a> : config * string * string -&gt; spanned list
  val <a href="#val-readallplain">readAllPlain</a> : config * string * string -&gt; datum list
  val <a href="#val-iscomplete">isComplete</a> : config * string -&gt; bool
  val <a href="#val-completeness">completeness</a> : config * string -&gt; completeness_status
  val <a href="#val-spanof">spanOf</a> : spanned -&gt; ClSource.span
  val <a href="#val-nodeof">nodeOf</a> : spanned -&gt; spanned_node
  val <a href="#val-toplain">toPlain</a> : spanned -&gt; datum
  val <a href="#val-fromplain">fromPlain</a> : datum -&gt; spanned
  val <a href="#val-numliteq">numLitEq</a> : num_lit * num_lit -&gt; bool
  val <a href="#val-equal">equal</a> : datum * datum -&gt; bool
  val <a href="#val-formaterror">formatError</a> : {<a href="#fld-formaterror.span">span</a> : ClSource.span, <a href="#fld-formaterror.kind">kind</a> : err_kind, <a href="#fld-formaterror.message">message</a> : string} -&gt; string
  val <a href="#val-setopaqueseqhook">setOpaqueSeqHook</a> : (ClSym.sym -&gt; spanned list option) -&gt; unit
  val <a href="#val-setopaquestrhook">setOpaqueStrHook</a> : (ClSym.sym -&gt; string option) -&gt; unit
end
</pre>

## Numeric and datum AST types

### <a name="type-float_format"></a>`float_format`

```sml
datatype float_format =
    ShortFloat
  | SingleFloat
  | DoubleFloat
  | LongFloat
```

CLHS section 23.1.1 `*read-default-float-format*` float format selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shortfloat"></a>`ShortFloat` |  |  |
| <a name="con-singlefloat"></a>`SingleFloat` |  |  |
| <a name="con-doublefloat"></a>`DoubleFloat` |  |  |
| <a name="con-longfloat"></a>`LongFloat` |  |  |

### <a name="type-num_lit"></a>`num_lit`

```sml
datatype num_lit =
    NumInt of IntInf.int
  | NumRat of IntInf.int * IntInf.int
  | NumSFloat of real
  | NumDFloat of real
  | NumComp of num_lit * num_lit
```

Common Lisp numeric literal preserving exactness and float precision.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-numint"></a>`NumInt` | `IntInf.int` |  |
| <a name="con-numrat"></a>`NumRat` | `IntInf.int * IntInf.int` |  |
| <a name="con-numsfloat"></a>`NumSFloat` | `real` |  |
| <a name="con-numdfloat"></a>`NumDFloat` | `real` |  |
| <a name="con-numcomp"></a>`NumComp` | `num_lit * num_lit` |  |

### <a name="type-atom"></a>`atom`

```sml
datatype atom =
    ANil
  | AT
  | ASym of ClSym.sym
  | AChar of int
  | ANum of num_lit
```

Atomic Common Lisp datum.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-anil"></a>`ANil` |  |  |
| <a name="con-at"></a>`AT` |  |  |
| <a name="con-asym"></a>`ASym` | `ClSym.sym` |  |
| <a name="con-achar"></a>`AChar` | `int` |  |
| <a name="con-anum"></a>`ANum` | `num_lit` |  |

### <a name="type-datum"></a>`datum`

```sml
datatype datum =
    DAtom of atom
  | DStr of string
  | DCons of datum * datum
  | DVec of datum vector
  | DBitVec of bool vector
  | DPath of string
  | DStruct of {typeName : ClSym.sym, slots : (ClSym.sym * datum) list}
  | DArray of {rank : int, dims : int list, elems : datum vector}
  | DLabelDef of int * datum
  | DLabelRef of int
```

Unspanned Common Lisp datum, including `#S`, `#A`, `#P`, `#B`/`#*`, and
`#n=`/`#n#` graph nodes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-datom"></a>`DAtom` | `atom` |  |
| <a name="con-dstr"></a>`DStr` | `string` |  |
| <a name="con-dcons"></a>`DCons` | `datum * datum` |  |
| <a name="con-dvec"></a>`DVec` | `datum vector` |  |
| <a name="con-dbitvec"></a>`DBitVec` | `bool vector` |  |
| <a name="con-dpath"></a>`DPath` | `string` |  |
| <a name="con-dstruct"></a>`DStruct` | `{typeName : ClSym.sym, slots : (ClSym.sym * datum) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dstruct.typename"></a>`typeName` | `ClSym.sym` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dstruct.slots"></a>`slots` | `(ClSym.sym * datum) list` |  |
| <a name="con-darray"></a>`DArray` | `{rank : int, dims : int list, elems : datum vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-darray.rank"></a>`rank` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-darray.dims"></a>`dims` | `int list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-darray.elems"></a>`elems` | `datum vector` |  |
| <a name="con-dlabeldef"></a>`DLabelDef` | `int * datum` |  |
| <a name="con-dlabelref"></a>`DLabelRef` | `int` |  |

### <a name="type-spanned_node"></a>`spanned_node`

```sml
datatype spanned_node =
    SAtom of atom
  | SStr of string
  | SCons of spanned * spanned
  | SVec of spanned vector
  | SBitVec of bool vector
  | SPath of string
  | SStruct of {typeName : ClSym.sym, slots : (ClSym.sym * spanned) list}
  | SArray of {rank : int, dims : int list, elems : spanned vector}
  | SLabelDef of int * spanned
  | SLabelRef of int
```

Spanned Common Lisp datum node paired with its [`ClSource.span`](../sig/CL_SOURCE.md#type-span).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-satom"></a>`SAtom` | `atom` |  |
| <a name="con-sstr"></a>`SStr` | `string` |  |
| <a name="con-scons"></a>`SCons` | `spanned * spanned` |  |
| <a name="con-svec"></a>`SVec` | `spanned vector` |  |
| <a name="con-sbitvec"></a>`SBitVec` | `bool vector` |  |
| <a name="con-spath"></a>`SPath` | `string` |  |
| <a name="con-sstruct"></a>`SStruct` | `{typeName : ClSym.sym, slots : (ClSym.sym * spanned) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sstruct.typename"></a>`typeName` | `ClSym.sym` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sstruct.slots"></a>`slots` | `(ClSym.sym * spanned) list` |  |
| <a name="con-sarray"></a>`SArray` | `{rank : int, dims : int list, elems : spanned vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sarray.rank"></a>`rank` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sarray.dims"></a>`dims` | `int list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sarray.elems"></a>`elems` | `spanned vector` |  |
| <a name="con-slabeldef"></a>`SLabelDef` | `int * spanned` |  |
| <a name="con-slabelref"></a>`SLabelRef` | `int` |  |

### <a name="type-spanned"></a>`spanned`

```sml
datatype spanned = Spanned of spanned_node * ClSource.span
```

Datum node annotated with source span information.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-spanned"></a>`Spanned` | `spanned_node * ClSource.span` |  |

## Errors and reader configuration

### <a name="type-err_kind"></a>`err_kind`

```sml
datatype err_kind =
    ErrEof
  | ErrSyntax
  | ErrPackage
  | ErrReadEval
```

Classification of reader failures (used by [`isComplete`](#val-iscomplete) and diagnostics).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-erreof"></a>`ErrEof` |  |  |
| <a name="con-errsyntax"></a>`ErrSyntax` |  |  |
| <a name="con-errpackage"></a>`ErrPackage` |  |  |
| <a name="con-errreadeval"></a>`ErrReadEval` |  |  |

### <a name="exn-readerror"></a>`ReadError`

```sml
exception ReadError of {span : ClSource.span, kind : err_kind, message : string}
```

Raised on any lexical, syntactic, package-visibility, or `#.` error.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readerror.span"></a>`span` | `ClSource.span` |  |
| <a name="fld-readerror.kind"></a>`kind` | `err_kind` |  |
| <a name="fld-readerror.message"></a>`message` | `string` |  |

### <a name="type-completeness_status"></a>`completeness_status`

```sml
datatype completeness_status =
    Complete
  | Incomplete
  | Invalid of ClSource.span * string
```

Interactive multi-line completeness status for REPL input scanning.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-complete"></a>`Complete` |  |  |
| <a name="con-incomplete"></a>`Incomplete` |  |  |
| <a name="con-invalid"></a>`Invalid` | `ClSource.span * string` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  pkgReg : ClPackage.registry,
  package : ClPackage.package ref,
  readtable : spanned ClReadtable.readtable ref,
  readBase : int ref,
  readSuppress : bool ref,
  readEval : bool ref,
  defaultFloatFormat : float_format ref,
  features : ClSym.sym list ref,
  evalHook : (spanned -> spanned) option ref
}
```

Mutable dynamic reader state for the Common Lisp reader.

Mirrors ANSI `*package*`, `*readtable*`, `*read-base*`, `*read-suppress*`,
`*read-eval*`, `*read-default-float-format*`, `*features*`, and the `#.`
evaluation hook.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.pkgreg"></a>`pkgReg` | `ClPackage.registry` |  |
| <a name="fld-config.package"></a>`package` | `ClPackage.package ref` |  |
| <a name="fld-config.readtable"></a>`readtable` | `spanned ClReadtable.readtable ref` |  |
| <a name="fld-config.readbase"></a>`readBase` | `int ref` |  |
| <a name="fld-config.readsuppress"></a>`readSuppress` | `bool ref` |  |
| <a name="fld-config.readeval"></a>`readEval` | `bool ref` |  |
| <a name="fld-config.defaultfloatformat"></a>`defaultFloatFormat` | `float_format ref` |  |
| <a name="fld-config.features"></a>`features` | `ClSym.sym list ref` |  |
| <a name="fld-config.evalhook"></a>`evalHook` | `(spanned -> spanned) option ref` |  |

### <a name="type-stream"></a>`stream`

```sml
type stream
```

Imperative UTF-8 character/datum reader stream.

### <a name="type-input_source"></a>`input_source`

```sml
datatype input_source =
  SrcBytes of {
    buf : Word8Vector.vector ref,
    pos : int ref,
    unread : int list ref,
    latin1 : bool,
    refill : unit -> bool,
    readSlow : unit -> int option,
    unreadSlow : int -> unit
  }
| SrcCodeArray of {
    codes : int array,
    cursor : int ref,
    endIdx : int,
    unread : int list ref
  }
| SrcCallbacks of {
    readChar : unit -> int option,
    unreadChar : int -> unit,
    peekChar : unit -> int option
  }
```

Direct buffer-backed character source descriptor for fast reading.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-srcbytes"></a>`SrcBytes` | `{ buf : Word8Vector.vector ref, pos : int ref, unread : int list ref, latin1 : bool, refill : unit -> bool, readSlow : unit -> int option, unreadSlow : int -> unit }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srcbytes.buf"></a>`buf` | `Word8Vector.vector ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srcbytes.pos"></a>`pos` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srcbytes.unread"></a>`unread` | `int list ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srcbytes.latin1"></a>`latin1` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srcbytes.refill"></a>`refill` | `unit -> bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srcbytes.readslow"></a>`readSlow` | `unit -> int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srcbytes.unreadslow"></a>`unreadSlow` | `int -> unit` |  |
| <a name="con-srccodearray"></a>`SrcCodeArray` | `{ codes : int array, cursor : int ref, endIdx : int, unread : int list ref }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srccodearray.codes"></a>`codes` | `int array` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srccodearray.cursor"></a>`cursor` | `int ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srccodearray.endidx"></a>`endIdx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srccodearray.unread"></a>`unread` | `int list ref` |  |
| <a name="con-srccallbacks"></a>`SrcCallbacks` | `{ readChar : unit -> int option, unreadChar : int -> unit, peekChar : unit -> int option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srccallbacks.readchar"></a>`readChar` | `unit -> int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srccallbacks.unreadchar"></a>`unreadChar` | `int -> unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-srccallbacks.peekchar"></a>`peekChar` | `unit -> int option` |  |

## Canonical backquote marker symbols

### <a name="val-quasiquotesym"></a>`quasiquoteSym`

```sml
val quasiquoteSym : ClSym.sym
```

Canonical marker symbol emitted for backquote syntax.

### <a name="val-unquotesym"></a>`unquoteSym`

```sml
val unquoteSym : ClSym.sym
```

Canonical marker symbol emitted for unquote `,x`.

### <a name="val-unquotesplicingsym"></a>`unquoteSplicingSym`

```sml
val unquoteSplicingSym : ClSym.sym
```

Canonical marker symbol emitted for splicing unquote `,@x`.

### <a name="val-unquotensplicingsym"></a>`unquoteNsplicingSym`

```sml
val unquoteNsplicingSym : ClSym.sym
```

Canonical marker symbol emitted for destructive splicing `,.x`.

## Configuration and stream construction

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : ClPackage.registry -> config
```

`defaultConfig reg` creates a fresh ANSI reader config over `reg`.

Initializes `*package* = CL-USER`, `*read-base* = 10`,
`*read-eval* = true`, and `*read-default-float-format* = SingleFloat`.

### <a name="val-openstring"></a>`openString`

```sml
val openString : config * string * string -> stream
```

`openString (cfg, file, src)` opens a reader stream over UTF-8 string
`src` with source file name `file`.

### <a name="val-openinstream"></a>`openInStream`

```sml
val openInStream : config * string * TextIO.instream -> stream
```

`openInStream (cfg, file, ins)` opens a reader stream over `ins`.

### <a name="val-openinputsource"></a>`openInputSource`

```sml
val openInputSource : config * string * input_source * bool -> stream
```

`openInputSource (cfg, file, src, trackSpans)` opens a reader stream backed
by `src`, optionally skipping span tracking when `trackSpans` is `false`.

### <a name="val-streampos"></a>`streamPos`

```sml
val streamPos : stream -> {line : int, col : int, offset : int}
```

`streamPos strm` returns the current 1-based line, 1-based column, and
0-based byte offset of `strm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streampos.line"></a>`line` | `int` |  |
| <a name="fld-streampos.col"></a>`col` | `int` |  |
| <a name="fld-streampos.offset"></a>`offset` | `int` |  |

## ANSI reader entry points

### <a name="val-read"></a>`read`

```sml
val read : stream -> spanned option
```

`read strm` reads the next spanned datum from `strm`, consuming trailing
terminating whitespace, or returns `NONE` at end of input.

**Raises** [`ReadError`](#exn-readerror) on premature EOF, syntax, package, or `#.` errors.

### <a name="val-readpreservingwhitespace"></a>`readPreservingWhitespace`

```sml
val readPreservingWhitespace : stream -> spanned option
```

`readPreservingWhitespace strm` reads the next spanned datum without
consuming terminating whitespace, returning `NONE` at end of input.

**Raises** [`ReadError`](#exn-readerror) on premature EOF, syntax, package, or `#.` errors.

### <a name="val-readdelimitedlist"></a>`readDelimitedList`

```sml
val readDelimitedList : stream * int * bool -> spanned list
```

`readDelimitedList (strm, delimCp, recursiveP)` reads forms up to closing
code point `delimCp`, sharing `#n=`/`#n#` labels when `recursiveP` is `true`.

**Raises** [`ReadError`](#exn-readerror) on premature EOF or syntax errors.

### <a name="val-readfromstring"></a>`readFromString`

```sml
val readFromString : config * string -> spanned option * int
```

`readFromString (cfg, src)` reads one datum from `src`, returning
`(datumOpt, nextByteOffset)`.

**Raises** [`ReadError`](#exn-readerror) on syntax, package, or `#.` errors.

### <a name="val-readfromstringrange"></a>`readFromStringRange`

```sml
val readFromStringRange : config * string * int * int option * bool -> spanned option * int
```

`readFromStringRange (cfg, src, startByte, endByteOpt, preserveWs)` reads
one datum from the slice `[startByte, endByteOpt)` of `src`.

**Raises** [`ReadError`](#exn-readerror) on invalid slice bounds or reader errors.

### <a name="val-readall"></a>`readAll`

```sml
val readAll : config * string * string -> spanned list
```

`readAll (cfg, file, src)` reads every top-level spanned datum in `src`.

**Raises** [`ReadError`](#exn-readerror) on any reader error.

### <a name="val-readallplain"></a>`readAllPlain`

```sml
val readAllPlain : config * string * string -> datum list
```

`readAllPlain (cfg, file, src)` reads every top-level unspanned [`datum`](#type-datum)
in `src`.

**Raises** [`ReadError`](#exn-readerror) on any reader error.

## Interactive REPL completeness and datum utilities

### <a name="val-iscomplete"></a>`isComplete`

```sml
val isComplete : config * string -> bool
```

`isComplete (cfg, src)` returns `true` iff `src` contains no unterminated
lists, strings, comments, escapes, or prefix reader macros.

### <a name="val-completeness"></a>`completeness`

```sml
val completeness : config * string -> completeness_status
```

`completeness (cfg, src)` classifies `src` as [`Complete`](#con-complete), [`Incomplete`](#con-incomplete), or
`Invalid (span, msg)` for interactive REPL scanning.

### <a name="val-spanof"></a>`spanOf`

```sml
val spanOf : spanned -> ClSource.span
```

`spanOf sp` returns the [`ClSource.span`](../sig/CL_SOURCE.md#type-span) attached to `sp`.

### <a name="val-nodeof"></a>`nodeOf`

```sml
val nodeOf : spanned -> spanned_node
```

`nodeOf sp` returns the underlying [`spanned_node`](#type-spanned_node) of `sp`.

### <a name="val-toplain"></a>`toPlain`

```sml
val toPlain : spanned -> datum
```

`toPlain sp` strips all source spans from `sp` recursively.

### <a name="val-fromplain"></a>`fromPlain`

```sml
val fromPlain : datum -> spanned
```

`fromPlain d` wraps `d` with [`ClSource.noSpan`](../sig/CL_SOURCE.md#val-nospan) at every node.

### <a name="val-numliteq"></a>`numLitEq`

```sml
val numLitEq : num_lit * num_lit -> bool
```

`numLitEq (a, b)` tests structural equality of numeric literals,
distinguishing `+0.0` from `-0.0` and float precisions.

### <a name="val-equal"></a>`equal`

```sml
val equal : datum * datum -> bool
```

`equal (a, b)` tests structural equality of two unspanned datums.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : {span : ClSource.span, kind : err_kind, message : string} -> string
```

`formatError err` formats a [`ReadError`](#exn-readerror) payload as a human-readable
diagnostic string.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formaterror.span"></a>`span` | `ClSource.span` |  |
| <a name="fld-formaterror.kind"></a>`kind` | `err_kind` |  |
| <a name="fld-formaterror.message"></a>`message` | `string` |  |

### <a name="val-setopaqueseqhook"></a>`setOpaqueSeqHook`

```sml
val setOpaqueSeqHook : (ClSym.sym -> spanned list option) -> unit
```

`setOpaqueSeqHook f` installs a runtime hook that unpacks an opaque marker
symbol produced by `#.` into its sequence elements for `#nA`.

### <a name="val-setopaquestrhook"></a>`setOpaqueStrHook`

```sml
val setOpaqueStrHook : (ClSym.sym -> string option) -> unit
```

`setOpaqueStrHook f` installs a runtime hook that extracts a UTF-8 string
from an opaque marker symbol produced by `#.` for `#P` and `#S`.

---

<sub>Generated by runedoc from lib/language/lisp/syntax/cl\_reader\_sig.sml; do not edit.</sub>
