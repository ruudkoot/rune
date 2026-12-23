# signature CL_READTABLE

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_READTABLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/syntax/cl\_readtable\_sig.sml](../../../../../lib/language/lisp/syntax/cl_readtable_sig.sml) |

## Synopsis

```sml
signature CL_READTABLE
structure ClReadtable :> CL_READTABLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClReadtable`](../str/ClReadtable.md) | Programmable ANSI Common Lisp Chapter 2/23 readtables. | [lib/language/lisp/syntax/cl\_readtable.sml](../../../../../lib/language/lisp/syntax/cl_readtable.sml) |

Programmable ANSI Common Lisp Chapter 2/23 readtables, syntactic traits,
`readtable-case` modes, and macro/dispatch-macro tables
(docs/plans/language/lisp.md, M4).

Models standard and user-extensible readtables parameterized over the
target datum representation `'d` so user macro callbacks interoperate with
[`ClReader`](../str/ClReader.md) streams without circular dependencies.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Standard readtable and copying](#standard-readtable-and-copying) &middot;
[Readtable case](#readtable-case) &middot;
[Syntactic traits and macro character operations](#syntactic-traits-and-macro-character-operations)

## Interface

<pre>
signature CL_READTABLE =
sig
  datatype <a href="#type-syntax_trait">syntax_trait</a> =
      <a href="#con-constituent">Constituent</a>
    | <a href="#con-whitespace">Whitespace</a>
    | <a href="#con-singleescape">SingleEscape</a>
    | <a href="#con-multipleescape">MultipleEscape</a>
    | <a href="#con-terminatingmacro">TerminatingMacro</a>
    | <a href="#con-nonterminatingmacro">NonTerminatingMacro</a>
  datatype <a href="#type-readtable_case">readtable_case</a> =
      <a href="#con-upcase">Upcase</a>
    | <a href="#con-downcase">Downcase</a>
    | <a href="#con-preserve">Preserve</a>
    | <a href="#con-invert">Invert</a>
  datatype 'd <a href="#type-macro_result">macro_result</a> =
      <a href="#con-macronovalue">MacroNoValue</a>
    | <a href="#con-macrovalue">MacroValue</a> of 'd
  datatype <a href="#type-std_macro">std_macro</a> =
      <a href="#con-stdlparen">StdLParen</a>
    | <a href="#con-stdrparen">StdRParen</a>
    | <a href="#con-stdquote">StdQuote</a>
    | <a href="#con-stdsemicolon">StdSemicolon</a>
    | <a href="#con-stdstring">StdString</a>
    | <a href="#con-stdbackquote">StdBackquote</a>
    | <a href="#con-stdcomma">StdComma</a>
    | <a href="#con-stddispatch">StdDispatch</a>
  datatype <a href="#type-std_dispatch">std_dispatch</a> =
      <a href="#con-dispsharpquote">DispSharpQuote</a>
    | <a href="#con-displparen">DispLParen</a>
    | <a href="#con-dispstar">DispStar</a>
    | <a href="#con-dispcolon">DispColon</a>
    | <a href="#con-dispdot">DispDot</a>
    | <a href="#con-dispradix">DispRadix</a> of int
    | <a href="#con-dispcomplex">DispComplex</a>
    | <a href="#con-disparray">DispArray</a>
    | <a href="#con-dispstruct">DispStruct</a>
    | <a href="#con-disppathname">DispPathname</a>
    | <a href="#con-displabeldef">DispLabelDef</a>
    | <a href="#con-displabelref">DispLabelRef</a>
    | <a href="#con-dispfeature">DispFeature</a> of bool
    | <a href="#con-dispblockcomment">DispBlockComment</a>
    | <a href="#con-dispchar">DispChar</a>
    | <a href="#con-dispunknown">DispUnknown</a>
  type 'd <a href="#type-stream_ops">stream_ops</a> = {
    <a href="#fld-stream_ops.peekchar">peekChar</a> : unit -&gt; int option,
    <a href="#fld-stream_ops.readchar">readChar</a> : unit -&gt; int option,
    <a href="#fld-stream_ops.unreadchar">unreadChar</a> : int -&gt; unit,
    <a href="#fld-stream_ops.read">read</a> : unit -&gt; 'd,
    <a href="#fld-stream_ops.readpreservingwhitespace">readPreservingWhitespace</a> : unit -&gt; 'd,
    <a href="#fld-stream_ops.readdelimitedlist">readDelimitedList</a> : int * bool -&gt; 'd list,
    <a href="#fld-stream_ops.readsuppress">readSuppress</a> : unit -&gt; bool,
    <a href="#fld-stream_ops.span">span</a> : unit -&gt; ClSource.span
  }
  datatype 'd <a href="#type-macro_handler">macro_handler</a> =
      <a href="#con-builtinmacro">BuiltinMacro</a> of std_macro
    | <a href="#con-usermacro">UserMacro</a> of ('d stream_ops * int -&gt; 'd macro_result)
  datatype 'd <a href="#type-dispatch_handler">dispatch_handler</a> =
      <a href="#con-builtindispatch">BuiltinDispatch</a> of std_dispatch
    | <a href="#con-userdispatch">UserDispatch</a> of ('d stream_ops * int * IntInf.int option -&gt; 'd macro_result)
  type 'd <a href="#type-readtable">readtable</a>
  exception <a href="#exn-readtableerror">ReadtableError</a> of string
  val <a href="#val-standardreadtable">standardReadtable</a> : unit -&gt; 'd readtable
  val <a href="#val-copyreadtable">copyReadtable</a> : 'd readtable option -&gt; 'd readtable
  val <a href="#val-copyreadtableinto">copyReadtableInto</a> : 'd readtable option * 'd readtable -&gt; 'd readtable
  val <a href="#val-isstandard">isStandard</a> : 'd readtable -&gt; bool
  val <a href="#val-readtablecase">readtableCase</a> : 'd readtable -&gt; readtable_case
  val <a href="#val-setreadtablecase">setReadtableCase</a> : 'd readtable * readtable_case -&gt; unit
  val <a href="#val-applycase">applyCase</a> : readtable_case * (int * bool) list -&gt; string
  val <a href="#val-syntaxtrait">syntaxTrait</a> : 'd readtable * int -&gt; syntax_trait
  val <a href="#val-isinvalidconstituent">isInvalidConstituent</a> : int -&gt; bool
  val <a href="#val-isdispatchmacrochar">isDispatchMacroChar</a> : 'd readtable * int -&gt; bool
  val <a href="#val-getmacrocharacter">getMacroCharacter</a> : 'd readtable * int -&gt; 'd macro_handler option * bool
  val <a href="#val-setmacrocharacter">setMacroCharacter</a> : 'd readtable * int * 'd macro_handler * bool -&gt; unit
  val <a href="#val-clearmacrocharacter">clearMacroCharacter</a> : 'd readtable * int -&gt; unit
  val <a href="#val-makedispatchmacrocharacter">makeDispatchMacroCharacter</a> : 'd readtable * int * bool -&gt; unit
  val <a href="#val-getdispatchmacrocharacter">getDispatchMacroCharacter</a> : 'd readtable * int * int -&gt; 'd dispatch_handler option
  val <a href="#val-setdispatchmacrocharacter">setDispatchMacroCharacter</a> : 'd readtable * int * int * 'd dispatch_handler option -&gt; unit
  val <a href="#val-setsyntaxfromchar">setSyntaxFromChar</a> : 'd readtable * int * 'd readtable * int -&gt; unit
end
</pre>

## Types and exceptions

### <a name="type-syntax_trait"></a>`syntax_trait`

```sml
datatype syntax_trait =
    Constituent
  | Whitespace
  | SingleEscape
  | MultipleEscape
  | TerminatingMacro
  | NonTerminatingMacro
```

ANSI CLHS section 2.1.4 character syntax types.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-constituent"></a>`Constituent` |  |  |
| <a name="con-whitespace"></a>`Whitespace` |  |  |
| <a name="con-singleescape"></a>`SingleEscape` |  |  |
| <a name="con-multipleescape"></a>`MultipleEscape` |  |  |
| <a name="con-terminatingmacro"></a>`TerminatingMacro` |  |  |
| <a name="con-nonterminatingmacro"></a>`NonTerminatingMacro` |  |  |

### <a name="type-readtable_case"></a>`readtable_case`

```sml
datatype readtable_case =
    Upcase
  | Downcase
  | Preserve
  | Invert
```

ANSI CLHS section 23.1.2 `readtable-case` case-conversion modes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-upcase"></a>`Upcase` |  |  |
| <a name="con-downcase"></a>`Downcase` |  |  |
| <a name="con-preserve"></a>`Preserve` |  |  |
| <a name="con-invert"></a>`Invert` |  |  |

### <a name="type-macro_result"></a>`macro_result`

```sml
datatype 'd macro_result =
    MacroNoValue
  | MacroValue of 'd
```

Result of invoking a reader macro or dispatch macro function.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-macronovalue"></a>`MacroNoValue` |  | macro produced no object (e.g. comment or skipped `#+`) |
| <a name="con-macrovalue"></a>`MacroValue` | `'d` | macro produced one datum |

### <a name="type-std_macro"></a>`std_macro`

```sml
datatype std_macro =
    StdLParen
  | StdRParen
  | StdQuote
  | StdSemicolon
  | StdString
  | StdBackquote
  | StdComma
  | StdDispatch
```

Built-in standard ANSI reader macro dispatch tags.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stdlparen"></a>`StdLParen` |  |  |
| <a name="con-stdrparen"></a>`StdRParen` |  |  |
| <a name="con-stdquote"></a>`StdQuote` |  |  |
| <a name="con-stdsemicolon"></a>`StdSemicolon` |  |  |
| <a name="con-stdstring"></a>`StdString` |  |  |
| <a name="con-stdbackquote"></a>`StdBackquote` |  |  |
| <a name="con-stdcomma"></a>`StdComma` |  |  |
| <a name="con-stddispatch"></a>`StdDispatch` |  |  |

### <a name="type-std_dispatch"></a>`std_dispatch`

```sml
datatype std_dispatch =
    DispSharpQuote
  | DispLParen
  | DispStar
  | DispColon
  | DispDot
  | DispRadix of int
  | DispComplex
  | DispArray
  | DispStruct
  | DispPathname
  | DispLabelDef
  | DispLabelRef
  | DispFeature of bool
  | DispBlockComment
  | DispChar
  | DispUnknown
```

Built-in standard ANSI `#` dispatching macro tags.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dispsharpquote"></a>`DispSharpQuote` |  |  |
| <a name="con-displparen"></a>`DispLParen` |  |  |
| <a name="con-dispstar"></a>`DispStar` |  |  |
| <a name="con-dispcolon"></a>`DispColon` |  |  |
| <a name="con-dispdot"></a>`DispDot` |  |  |
| <a name="con-dispradix"></a>`DispRadix` | `int` |  |
| <a name="con-dispcomplex"></a>`DispComplex` |  |  |
| <a name="con-disparray"></a>`DispArray` |  |  |
| <a name="con-dispstruct"></a>`DispStruct` |  |  |
| <a name="con-disppathname"></a>`DispPathname` |  |  |
| <a name="con-displabeldef"></a>`DispLabelDef` |  |  |
| <a name="con-displabelref"></a>`DispLabelRef` |  |  |
| <a name="con-dispfeature"></a>`DispFeature` | `bool` |  |
| <a name="con-dispblockcomment"></a>`DispBlockComment` |  |  |
| <a name="con-dispchar"></a>`DispChar` |  |  |
| <a name="con-dispunknown"></a>`DispUnknown` |  |  |

### <a name="type-stream_ops"></a>`stream_ops`

```sml
type 'd stream_ops = {
  peekChar : unit -> int option,
  readChar : unit -> int option,
  unreadChar : int -> unit,
  read : unit -> 'd,
  readPreservingWhitespace : unit -> 'd,
  readDelimitedList : int * bool -> 'd list,
  readSuppress : unit -> bool,
  span : unit -> ClSource.span
}
```

Reader stream callback interface passed to programmable macro functions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_ops.peekchar"></a>`peekChar` | `unit -> int option` |  |
| <a name="fld-stream_ops.readchar"></a>`readChar` | `unit -> int option` |  |
| <a name="fld-stream_ops.unreadchar"></a>`unreadChar` | `int -> unit` |  |
| <a name="fld-stream_ops.read"></a>`read` | `unit -> 'd` |  |
| <a name="fld-stream_ops.readpreservingwhitespace"></a>`readPreservingWhitespace` | `unit -> 'd` |  |
| <a name="fld-stream_ops.readdelimitedlist"></a>`readDelimitedList` | `int * bool -> 'd list` |  |
| <a name="fld-stream_ops.readsuppress"></a>`readSuppress` | `unit -> bool` |  |
| <a name="fld-stream_ops.span"></a>`span` | `unit -> ClSource.span` |  |

### <a name="type-macro_handler"></a>`macro_handler`

```sml
datatype 'd macro_handler =
    BuiltinMacro of std_macro
  | UserMacro of ('d stream_ops * int -> 'd macro_result)
```

Macro character handler: either a standard built-in tag or user callback.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-builtinmacro"></a>`BuiltinMacro` | `std_macro` |  |
| <a name="con-usermacro"></a>`UserMacro` | `'d stream_ops * int -> 'd macro_result` |  |

### <a name="type-dispatch_handler"></a>`dispatch_handler`

```sml
datatype 'd dispatch_handler =
    BuiltinDispatch of std_dispatch
  | UserDispatch of ('d stream_ops * int * IntInf.int option -> 'd macro_result)
```

Dispatch macro handler: either a standard built-in tag or user callback.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-builtindispatch"></a>`BuiltinDispatch` | `std_dispatch` |  |
| <a name="con-userdispatch"></a>`UserDispatch` | `'d stream_ops * int * IntInf.int option -> 'd macro_result` |  |

### <a name="type-readtable"></a>`readtable`

```sml
type 'd readtable
```

Mutable ANSI Common Lisp readtable parameterized over datum type `'d`.

### <a name="exn-readtableerror"></a>`ReadtableError`

```sml
exception ReadtableError of string
```

Raised on invalid readtable operations (e.g. non-dispatch character or
digit subcharacter).

## Standard readtable and copying

### <a name="val-standardreadtable"></a>`standardReadtable`

```sml
val standardReadtable : unit -> 'd readtable
```

`standardReadtable ()` constructs a fresh readtable initialized with ANSI
standard syntax (`:upcase`, `(`, `)`, `'`, `;`, `"`, backquote, `,`, `#`).

### <a name="val-copyreadtable"></a>`copyReadtable`

```sml
val copyReadtable : 'd readtable option -> 'd readtable
```

`copyReadtable rtOpt` returns a fresh copy of `rtOpt` (or of the standard
readtable when `rtOpt` is `NONE`).

### <a name="val-copyreadtableinto"></a>`copyReadtableInto`

```sml
val copyReadtableInto : 'd readtable option * 'd readtable -> 'd readtable
```

`copyReadtableInto (fromOpt, toRt)` copies `fromOpt` (or the standard
readtable when `NONE`) destructively into `toRt` and returns `toRt`.

### <a name="val-isstandard"></a>`isStandard`

```sml
val isStandard : 'd readtable -> bool
```

`isStandard rt` returns `true` iff `rt` has unmodified standard readtable
traits, macros, and `:upcase` case sensitivity.

## Readtable case

### <a name="val-readtablecase"></a>`readtableCase`

```sml
val readtableCase : 'd readtable -> readtable_case
```

`readtableCase rt` returns the current `readtable-case` mode of `rt`.

### <a name="val-setreadtablecase"></a>`setReadtableCase`

```sml
val setReadtableCase : 'd readtable * readtable_case -> unit
```

`setReadtableCase (rt, mode)` sets the `readtable-case` mode of `rt`.

### <a name="val-applycase"></a>`applyCase`

```sml
val applyCase : readtable_case * (int * bool) list -> string
```

`applyCase (mode, chars)` converts extended token `(cp, escaped)` pairs
into a UTF-8 symbol/package name string according to `mode`.

## Syntactic traits and macro character operations

### <a name="val-syntaxtrait"></a>`syntaxTrait`

```sml
val syntaxTrait : 'd readtable * int -> syntax_trait
```

`syntaxTrait (rt, cp)` returns the CLHS section 2.1.4 syntactic trait of code
point `cp` in `rt`.

### <a name="val-isinvalidconstituent"></a>`isInvalidConstituent`

```sml
val isInvalidConstituent : int -> bool
```

`isInvalidConstituent cp` returns `true` iff `cp` is an unescaped invalid
constituent character (Backspace, Rubout, or non-whitespace C0 control).

### <a name="val-isdispatchmacrochar"></a>`isDispatchMacroChar`

```sml
val isDispatchMacroChar : 'd readtable * int -> bool
```

`isDispatchMacroChar (rt, cp)` returns `true` iff `cp` is configured as a
dispatching macro character in `rt`.

### <a name="val-getmacrocharacter"></a>`getMacroCharacter`

```sml
val getMacroCharacter : 'd readtable * int -> 'd macro_handler option * bool
```

`getMacroCharacter (rt, cp)` returns `(handlerOpt, nonTerminatingP)` for
`cp` in `rt`.

### <a name="val-setmacrocharacter"></a>`setMacroCharacter`

```sml
val setMacroCharacter : 'd readtable * int * 'd macro_handler * bool -> unit
```

`setMacroCharacter (rt, cp, handler, nonTerminatingP)` installs `handler`
on `cp` in `rt` as a terminating or non-terminating macro character.

### <a name="val-clearmacrocharacter"></a>`clearMacroCharacter`

```sml
val clearMacroCharacter : 'd readtable * int -> unit
```

`clearMacroCharacter (rt, cp)` resets `cp` in `rt` to a plain
[`Constituent`](#con-constituent) without a macro handler.

### <a name="val-makedispatchmacrocharacter"></a>`makeDispatchMacroCharacter`

```sml
val makeDispatchMacroCharacter : 'd readtable * int * bool -> unit
```

`makeDispatchMacroCharacter (rt, cp, nonTerminatingP)` registers `cp` as a
dispatching macro character with an empty subcharacter table.

### <a name="val-getdispatchmacrocharacter"></a>`getDispatchMacroCharacter`

```sml
val getDispatchMacroCharacter : 'd readtable * int * int -> 'd dispatch_handler option
```

`getDispatchMacroCharacter (rt, dispCp, subCp)` returns the dispatch
handler for `(dispCp, subCp)` in `rt` (case-folding `subCp` to upper).

**Raises** [`ReadtableError`](#exn-readtableerror) if `dispCp` is not a dispatch macro character or
`subCp` is an ASCII decimal digit.

### <a name="val-setdispatchmacrocharacter"></a>`setDispatchMacroCharacter`

```sml
val setDispatchMacroCharacter : 'd readtable * int * int * 'd dispatch_handler option -> unit
```

`setDispatchMacroCharacter (rt, dispCp, subCp, handlerOpt)` installs or
clears the dispatch handler for `(dispCp, subCp)` in `rt`.

**Raises** [`ReadtableError`](#exn-readtableerror) if `dispCp` is not a dispatch macro character or
`subCp` is an ASCII decimal digit.

### <a name="val-setsyntaxfromchar"></a>`setSyntaxFromChar`

```sml
val setSyntaxFromChar : 'd readtable * int * 'd readtable * int -> unit
```

`setSyntaxFromChar (toRt, toCp, fromRt, fromCp)` copies the syntactic trait,
macro handler, and dispatch table (if any) of `fromCp` in `fromRt` onto
`toCp` in `toRt`.

---

<sub>Generated by runedoc from lib/language/lisp/syntax/cl\_readtable\_sig.sml; do not edit.</sub>
