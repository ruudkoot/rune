# signature SCM_CORE

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_CORE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/core/scm\_core\_sig.sml](../../../../../lib/language/scheme/core/scm_core_sig.sml) |

## Synopsis

```sml
signature SCM_CORE
structure ScmCore :> SCM_CORE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmCore`](../str/ScmCore.md) |  | [lib/language/scheme/core/scm\_core.sml](../../../../../lib/language/scheme/core/scm_core.sml) |

Core intermediate representation for rscheme
(docs/plans/language/scheme.md, D3 and M6).

Defines source spans, procedure arities, constant datum graphs, library
global references, the core expression AST, top-level programs, primitive
arity specifications, and pure AST traversal utilities.

## Contents

[Source spans and arities](#source-spans-and-arities) &middot;
[Constant datums and global references](#constant-datums-and-global-references) &middot;
[Core expressions and programs](#core-expressions-and-programs) &middot;
[Primitive metadata and AST utilities](#primitive-metadata-and-ast-utilities)

## Interface

<pre>
signature SCM_CORE =
sig
  type <a href="#type-span">span</a> = {<a href="#fld-span.file">file</a> : string, <a href="#fld-span.line">line</a> : int, <a href="#fld-span.col">col</a> : int}
  val <a href="#val-nospan">noSpan</a> : span
  val <a href="#val-formatspan">formatSpan</a> : span -&gt; string
  datatype <a href="#type-arity">arity</a> =
      <a href="#con-fixed">Fixed</a> of int
    | <a href="#con-atleast">AtLeast</a> of int
  val <a href="#val-arityaccepts">arityAccepts</a> : arity * int -&gt; bool
  val <a href="#val-arityparamcount">arityParamCount</a> : arity -&gt; int
  val <a href="#val-aritytostring">arityToString</a> : arity -&gt; string
  datatype <a href="#type-graph_node">graph_node</a> =
      <a href="#con-gatom">GAtom</a> of const_datum
    | <a href="#con-gpair">GPair</a> of int * int
    | <a href="#con-gvec">GVec</a> of int vector
  and <a href="#type-const_datum">const_datum</a> =
      <a href="#con-cnull">CNull</a>
    | <a href="#con-cbool">CBool</a> of bool
    | <a href="#con-cvoid">CVoid</a>
    | <a href="#con-ceof">CEof</a>
    | <a href="#con-cchar">CChar</a> of int
    | <a href="#con-csym">CSym</a> of string
    | <a href="#con-cstr">CStr</a> of string
    | <a href="#con-cbytes">CBytes</a> of Word8Vector.vector
    | <a href="#con-cint">CInt</a> of IntInf.int
    | <a href="#con-crat">CRat</a> of IntInf.int * IntInf.int
    | <a href="#con-cflo">CFlo</a> of real
    | <a href="#con-ccomp">CComp</a> of const_datum * const_datum
    | <a href="#con-cpair">CPair</a> of const_datum * const_datum
    | <a href="#con-cvec">CVec</a> of const_datum vector
    | <a href="#con-cgraph">CGraph</a> of {<a href="#fld-cgraph.root">root</a> : int, <a href="#fld-cgraph.nodes">nodes</a> : graph_node vector}
  type <a href="#type-lib_ref">lib_ref</a> = {<a href="#fld-lib_ref.libpath">libPath</a> : string list, <a href="#fld-lib_ref.name">name</a> : string}
  val <a href="#val-librefeq">libRefEq</a> : lib_ref * lib_ref -&gt; bool
  val <a href="#val-librefcompare">libRefCompare</a> : lib_ref * lib_ref -&gt; order
  val <a href="#val-libreftostring">libRefToString</a> : lib_ref -&gt; string
  datatype <a href="#type-core_exp">core_exp</a> =
      <a href="#con-lit">Lit</a> of const_datum
    | <a href="#con-var">Var</a> of int
    | <a href="#con-global">Global</a> of lib_ref * int
    | <a href="#con-setvar">SetVar</a> of int * core_exp
    | <a href="#con-setglobal">SetGlobal</a> of lib_ref * int * core_exp
    | <a href="#con-lam">Lam</a> of {
        <a href="#fld-lam.id">id</a> : int,
        <a href="#fld-lam.name">name</a> : string option,
        <a href="#fld-lam.clauses">clauses</a> : (arity * int list * core_exp) list,
        <a href="#fld-lam.span">span</a> : span
      }
    | <a href="#con-app">App</a> of core_exp * core_exp list * span
    | <a href="#con-if">If</a> of core_exp * core_exp * core_exp
    | <a href="#con-begin">Begin</a> of core_exp list
    | <a href="#con-let">Let</a> of (int * core_exp) list * core_exp
    | <a href="#con-letrecstar">LetrecStar</a> of (int * core_exp) list * core_exp
    | <a href="#con-primop">PrimOp</a> of string * core_exp list * span
    | <a href="#con-callcc">CallCC</a> of core_exp * span
    | <a href="#con-values">Values</a> of core_exp list
    | <a href="#con-callwithvalues">CallWithValues</a> of core_exp * core_exp * span
    | <a href="#con-dynamicwind">DynamicWind</a> of core_exp * core_exp * core_exp * span
    | <a href="#con-withexnhandler">WithExnHandler</a> of core_exp * core_exp * span
    | <a href="#con-raise">Raise</a> of core_exp * span
    | <a href="#con-raisecontinuable">RaiseContinuable</a> of core_exp * span
  type <a href="#type-program">program</a> = {
    <a href="#fld-program.globals">globals</a> : (lib_ref * int * string) list,
    <a href="#fld-program.init">init</a> : core_exp
  }
  datatype <a href="#type-prim_arity">prim_arity</a> =
      <a href="#con-primexact">PrimExact</a> of int
    | <a href="#con-primrange">PrimRange</a> of int * int
    | <a href="#con-primatleast">PrimAtLeast</a> of int
  val <a href="#val-primoparity">primOpArity</a> : string -&gt; prim_arity option
  val <a href="#val-primopaccepts">primOpAccepts</a> : string * int -&gt; bool
  val <a href="#val-ispureprimop">isPurePrimOp</a> : string -&gt; bool
  val <a href="#val-istotalprimop">isTotalPrimOp</a> : string -&gt; bool
  val <a href="#val-freevars">freeVars</a> : core_exp -&gt; IntSet.set
  val <a href="#val-assignedvars">assignedVars</a> : core_exp -&gt; IntSet.set
  val <a href="#val-maxstampexp">maxStampExp</a> : core_exp -&gt; int
  val <a href="#val-maxstampprog">maxStampProg</a> : program -&gt; int
  val <a href="#val-maxlamidexp">maxLamIdExp</a> : core_exp -&gt; int
  val <a href="#val-maxlamidprog">maxLamIdProg</a> : program -&gt; int
  val <a href="#val-mapchildren">mapChildren</a> : (core_exp -&gt; core_exp) -&gt; core_exp -&gt; core_exp
end
</pre>

## Source spans and arities

### <a name="type-span"></a>`span`

```sml
type span = {file : string, line : int, col : int}
```

Lightweight source location attached to core forms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-span.file"></a>`file` | `string` |  |
| <a name="fld-span.line"></a>`line` | `int` |  |
| <a name="fld-span.col"></a>`col` | `int` |  |

### <a name="val-nospan"></a>`noSpan`

```sml
val noSpan : span
```

Empty synthetic source span.

### <a name="val-formatspan"></a>`formatSpan`

```sml
val formatSpan : span -> string
```

`formatSpan sp` formats `sp` as `"file:line:col"` or `"<unknown>"`.

### <a name="type-arity"></a>`arity`

```sml
datatype arity =
    Fixed of int
  | AtLeast of int
```

Procedure formal arity: exact argument count or minimum plus rest list.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fixed"></a>`Fixed` | `int` | fixed count `n >= 0` |
| <a name="con-atleast"></a>`AtLeast` | `int` | `n >= 0` required parameters plus one rest list parameter |

### <a name="val-arityaccepts"></a>`arityAccepts`

```sml
val arityAccepts : arity * int -> bool
```

`arityAccepts (ar, n)` returns `true` iff `ar` accepts `n` arguments.

### <a name="val-arityparamcount"></a>`arityParamCount`

```sml
val arityParamCount : arity -> int
```

`arityParamCount ar` returns the formal parameter list length required by `ar`.

### <a name="val-aritytostring"></a>`arityToString`

```sml
val arityToString : arity -> string
```

`arityToString ar` formats `ar` in human-readable form.

## Constant datums and global references

### <a name="type-graph_node"></a>`graph_node`

```sml
datatype graph_node =
    GAtom of const_datum
  | GPair of int * int
  | GVec of int vector
```

Node inside an explicit cyclic/shared constant datum graph.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gatom"></a>`GAtom` | `const_datum` | non-graph leaf datum |
| <a name="con-gpair"></a>`GPair` | `int * int` | pair referencing `(carNodeIdx, cdrNodeIdx)` |
| <a name="con-gvec"></a>`GVec` | `int vector` | vector referencing element node indices |

### <a name="type-const_datum"></a>`const_datum`

```sml
datatype const_datum =
    CNull
  | CBool of bool
  | CVoid
  | CEof
  | CChar of int
  | CSym of string
  | CStr of string
  | CBytes of Word8Vector.vector
  | CInt of IntInf.int
  | CRat of IntInf.int * IntInf.int
  | CFlo of real
  | CComp of const_datum * const_datum
  | CPair of const_datum * const_datum
  | CVec of const_datum vector
  | CGraph of {root : int, nodes : graph_node vector}
```

Immutable constant datum in [`Lit`](#con-lit).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cnull"></a>`CNull` |  | empty list `()` |
| <a name="con-cbool"></a>`CBool` | `bool` | `#t` or `#f` |
| <a name="con-cvoid"></a>`CVoid` |  | unspecified value |
| <a name="con-ceof"></a>`CEof` |  | end-of-file object |
| <a name="con-cchar"></a>`CChar` | `int` | Unicode scalar value |
| <a name="con-csym"></a>`CSym` | `string` | symbol spelling |
| <a name="con-cstr"></a>`CStr` | `string` | UTF-8 string literal |
| <a name="con-cbytes"></a>`CBytes` | `Word8Vector.vector` | immutable bytevector literal |
| <a name="con-cint"></a>`CInt` | `IntInf.int` | exact integer |
| <a name="con-crat"></a>`CRat` | `IntInf.int * IntInf.int` | exact rational `num / den` |
| <a name="con-cflo"></a>`CFlo` | `real` | IEEE-754 binary64 flonum |
| <a name="con-ccomp"></a>`CComp` | `const_datum * const_datum` | complex `re + im*i` |
| <a name="con-cpair"></a>`CPair` | `const_datum * const_datum` | immutable pair |
| <a name="con-cvec"></a>`CVec` | `const_datum vector` | immutable vector |
| <a name="con-cgraph"></a>`CGraph` | `{root : int, nodes : graph_node vector}` | cyclic/shared datum graph |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cgraph.root"></a>`root` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cgraph.nodes"></a>`nodes` | `graph_node vector` |  |

### <a name="type-lib_ref"></a>`lib_ref`

```sml
type lib_ref = {libPath : string list, name : string}
```

Qualified library identifier and binding name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lib_ref.libpath"></a>`libPath` | `string list` |  |
| <a name="fld-lib_ref.name"></a>`name` | `string` |  |

### <a name="val-librefeq"></a>`libRefEq`

```sml
val libRefEq : lib_ref * lib_ref -> bool
```

`libRefEq (a, b)` returns `true` iff `a` and `b` denote the same global reference.

### <a name="val-librefcompare"></a>`libRefCompare`

```sml
val libRefCompare : lib_ref * lib_ref -> order
```

`libRefCompare (a, b)` orders two library references lexicographically.

### <a name="val-libreftostring"></a>`libRefToString`

```sml
val libRefToString : lib_ref -> string
```

`libRefToString r` formats `r` as `"((p1 ...) name)"`.

## Core expressions and programs

### <a name="type-core_exp"></a>`core_exp`

```sml
datatype core_exp =
    Lit of const_datum
  | Var of int
  | Global of lib_ref * int
  | SetVar of int * core_exp
  | SetGlobal of lib_ref * int * core_exp
  | Lam of {
      id : int,
      name : string option,
      clauses : (arity * int list * core_exp) list,
      span : span
    }
  | App of core_exp * core_exp list * span
  | If of core_exp * core_exp * core_exp
  | Begin of core_exp list
  | Let of (int * core_exp) list * core_exp
  | LetrecStar of (int * core_exp) list * core_exp
  | PrimOp of string * core_exp list * span
  | CallCC of core_exp * span
  | Values of core_exp list
  | CallWithValues of core_exp * core_exp * span
  | DynamicWind of core_exp * core_exp * core_exp * span
  | WithExnHandler of core_exp * core_exp * span
  | Raise of core_exp * span
  | RaiseContinuable of core_exp * span
```

Scheme core expression AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lit"></a>`Lit` | `const_datum` |  |
| <a name="con-var"></a>`Var` | `int` |  |
| <a name="con-global"></a>`Global` | `lib_ref * int` |  |
| <a name="con-setvar"></a>`SetVar` | `int * core_exp` |  |
| <a name="con-setglobal"></a>`SetGlobal` | `lib_ref * int * core_exp` |  |
| <a name="con-lam"></a>`Lam` | `{ id : int, name : string option, clauses : (arity * int list * core_exp) list, span : span }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.clauses"></a>`clauses` | `(arity * int list * core_exp) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lam.span"></a>`span` | `span` |  |
| <a name="con-app"></a>`App` | `core_exp * core_exp list * span` |  |
| <a name="con-if"></a>`If` | `core_exp * core_exp * core_exp` |  |
| <a name="con-begin"></a>`Begin` | `core_exp list` |  |
| <a name="con-let"></a>`Let` | `(int * core_exp) list * core_exp` |  |
| <a name="con-letrecstar"></a>`LetrecStar` | `(int * core_exp) list * core_exp` |  |
| <a name="con-primop"></a>`PrimOp` | `string * core_exp list * span` |  |
| <a name="con-callcc"></a>`CallCC` | `core_exp * span` |  |
| <a name="con-values"></a>`Values` | `core_exp list` |  |
| <a name="con-callwithvalues"></a>`CallWithValues` | `core_exp * core_exp * span` |  |
| <a name="con-dynamicwind"></a>`DynamicWind` | `core_exp * core_exp * core_exp * span` |  |
| <a name="con-withexnhandler"></a>`WithExnHandler` | `core_exp * core_exp * span` |  |
| <a name="con-raise"></a>`Raise` | `core_exp * span` |  |
| <a name="con-raisecontinuable"></a>`RaiseContinuable` | `core_exp * span` |  |

### <a name="type-program"></a>`program`

```sml
type program = {
  globals : (lib_ref * int * string) list,
  init : core_exp
}
```

Top-level core program: declared global slots and initialization expression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-program.globals"></a>`globals` | `(lib_ref * int * string) list` |  |
| <a name="fld-program.init"></a>`init` | `core_exp` |  |

## Primitive metadata and AST utilities

### <a name="type-prim_arity"></a>`prim_arity`

```sml
datatype prim_arity =
    PrimExact of int
  | PrimRange of int * int
  | PrimAtLeast of int
```

Admissible argument count for a [`PrimOp`](#con-primop).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-primexact"></a>`PrimExact` | `int` |  |
| <a name="con-primrange"></a>`PrimRange` | `int * int` |  |
| <a name="con-primatleast"></a>`PrimAtLeast` | `int` |  |

### <a name="val-primoparity"></a>`primOpArity`

```sml
val primOpArity : string -> prim_arity option
```

`primOpArity name` returns `SOME spec` for a known primitive `name`, else `NONE`.

### <a name="val-primopaccepts"></a>`primOpAccepts`

```sml
val primOpAccepts : string * int -> bool
```

`primOpAccepts (name, argc)` returns `true` iff `name` is a known primitive accepting `argc` arguments.

### <a name="val-ispureprimop"></a>`isPurePrimOp`

```sml
val isPurePrimOp : string -> bool
```

`isPurePrimOp name` returns `true` iff `name` neither mutates state nor raises on valid total inputs nor captures continuations.

### <a name="val-istotalprimop"></a>`isTotalPrimOp`

```sml
val isTotalPrimOp : string -> bool
```

`isTotalPrimOp name` returns `true` iff `name` is pure and never raises runtime exceptions.

### <a name="val-freevars"></a>`freeVars`

```sml
val freeVars : core_exp -> IntSet.set
```

`freeVars e` returns the set of free lexical variable stamps in `e`.

### <a name="val-assignedvars"></a>`assignedVars`

```sml
val assignedVars : core_exp -> IntSet.set
```

`assignedVars e` returns the set of lexical variable stamps assigned by [`SetVar`](#con-setvar) anywhere in `e`.

### <a name="val-maxstampexp"></a>`maxStampExp`

```sml
val maxStampExp : core_exp -> int
```

`maxStampExp e` returns the maximum variable stamp appearing in `e`, or `0` if none.

### <a name="val-maxstampprog"></a>`maxStampProg`

```sml
val maxStampProg : program -> int
```

`maxStampProg p` returns the maximum variable stamp appearing in `p`, or `0` if none.

### <a name="val-maxlamidexp"></a>`maxLamIdExp`

```sml
val maxLamIdExp : core_exp -> int
```

`maxLamIdExp e` returns the maximum [`Lam`](#con-lam) identifier appearing in `e`, or `0` if none.

### <a name="val-maxlamidprog"></a>`maxLamIdProg`

```sml
val maxLamIdProg : program -> int
```

`maxLamIdProg p` returns the maximum [`Lam`](#con-lam) identifier appearing in `p`, or `0` if none.

### <a name="val-mapchildren"></a>`mapChildren`

```sml
val mapChildren : (core_exp -> core_exp) -> core_exp -> core_exp
```

`mapChildren f e` applies `f` to every immediate child expression of `e`.

---

<sub>Generated by runedoc from lib/language/scheme/core/scm\_core\_sig.sml; do not edit.</sub>
