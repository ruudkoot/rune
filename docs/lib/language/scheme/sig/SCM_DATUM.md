# signature SCM_DATUM

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_DATUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/syntax/scm\_datum\_sig.sml](../../../../../lib/language/scheme/syntax/scm_datum_sig.sml) |

## Synopsis

```sml
signature SCM_DATUM
structure ScmDatum :> SCM_DATUM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmDatum`](../str/ScmDatum.md) |  | [lib/language/scheme/syntax/scm\_datum.sml](../../../../../lib/language/scheme/syntax/scm_datum.sml) |

Scheme external datum representation and spanned syntax nodes
(docs/plans/language/scheme.md, M4).

Covers the full numeric literal tower (exact integers/rationals, binary64
flonums, exact/inexact complex numbers), bytevectors, pairs, vectors,
datum label definitions/references for cyclic and shared graphs, and
source-spanned datum wrappers.

## Contents

[Numeric literals](#numeric-literals) &middot;
[Datums and spanned wrappers](#datums-and-spanned-wrappers) &middot;
[Conversions and structural equality](#conversions-and-structural-equality)

## Interface

<pre>
signature SCM_DATUM =
sig
  datatype <a href="#type-exact_num">exact_num</a> =
      <a href="#con-exint">ExInt</a> of IntInf.int
    | <a href="#con-exrat">ExRat</a> of IntInf.int * IntInf.int
  datatype <a href="#type-real_lit">real_lit</a> =
      <a href="#con-litexact">LitExact</a> of exact_num
    | <a href="#con-litinexact">LitInexact</a> of real
  datatype <a href="#type-num_lit">num_lit</a> =
      <a href="#con-litreal">LitReal</a> of real_lit
    | <a href="#con-litcomp">LitComp</a> of real_lit * real_lit
  datatype <a href="#type-datum">datum</a> =
      <a href="#con-dnull">DNull</a>
    | <a href="#con-dbool">DBool</a> of bool
    | <a href="#con-dchar">DChar</a> of int
    | <a href="#con-dstr">DStr</a> of string
    | <a href="#con-dsym">DSym</a> of string
    | <a href="#con-dnum">DNum</a> of num_lit
    | <a href="#con-dbytevec">DBytevec</a> of Word8Vector.vector
    | <a href="#con-dpair">DPair</a> of datum * datum
    | <a href="#con-dvec">DVec</a> of datum vector
    | <a href="#con-dlabeldef">DLabelDef</a> of int * datum
    | <a href="#con-dlabelref">DLabelRef</a> of int
  datatype <a href="#type-spanned_node">spanned_node</a> =
      <a href="#con-snull">SNull</a>
    | <a href="#con-sbool">SBool</a> of bool
    | <a href="#con-schar">SChar</a> of int
    | <a href="#con-sstr">SStr</a> of string
    | <a href="#con-ssym">SSym</a> of string
    | <a href="#con-snum">SNum</a> of num_lit
    | <a href="#con-sbytevec">SBytevec</a> of Word8Vector.vector
    | <a href="#con-spair">SPair</a> of spanned * spanned
    | <a href="#con-svec">SVec</a> of spanned vector
    | <a href="#con-slabeldef">SLabelDef</a> of int * spanned
    | <a href="#con-slabelref">SLabelRef</a> of int
  and <a href="#type-spanned">spanned</a> = <a href="#con-spanned">Spanned</a> of spanned_node * ScmSource.span
  val <a href="#val-spanof">spanOf</a> : spanned -&gt; ScmSource.span
  val <a href="#val-nodeof">nodeOf</a> : spanned -&gt; spanned_node
  val <a href="#val-todatum">toDatum</a> : spanned -&gt; datum
  val <a href="#val-fromdatum">fromDatum</a> : datum -&gt; spanned
  val <a href="#val-realliteq">realLitEq</a> : real_lit * real_lit -&gt; bool
  val <a href="#val-numliteq">numLitEq</a> : num_lit * num_lit -&gt; bool
  val <a href="#val-equal">equal</a> : datum * datum -&gt; bool
end
</pre>

## Numeric literals

### <a name="type-exact_num"></a>`exact_num`

```sml
datatype exact_num =
    ExInt of IntInf.int
  | ExRat of IntInf.int * IntInf.int
```

Exact integer or canonical reduced rational `(num, den)` with `den > 1`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exint"></a>`ExInt` | `IntInf.int` |  |
| <a name="con-exrat"></a>`ExRat` | `IntInf.int * IntInf.int` |  |

### <a name="type-real_lit"></a>`real_lit`

```sml
datatype real_lit =
    LitExact of exact_num
  | LitInexact of real
```

Real numeric literal: exact integer/rational or inexact binary64 flonum.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-litexact"></a>`LitExact` | `exact_num` |  |
| <a name="con-litinexact"></a>`LitInexact` | `real` |  |

### <a name="type-num_lit"></a>`num_lit`

```sml
datatype num_lit =
    LitReal of real_lit
  | LitComp of real_lit * real_lit
```

Scheme numeric literal: real or rectangular complex `(re, im)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-litreal"></a>`LitReal` | `real_lit` |  |
| <a name="con-litcomp"></a>`LitComp` | `real_lit * real_lit` |  |

## Datums and spanned wrappers

### <a name="type-datum"></a>`datum`

```sml
datatype datum =
    DNull
  | DBool of bool
  | DChar of int
  | DStr of string
  | DSym of string
  | DNum of num_lit
  | DBytevec of Word8Vector.vector
  | DPair of datum * datum
  | DVec of datum vector
  | DLabelDef of int * datum
  | DLabelRef of int
```

Unspanned Scheme datum, including `#n=`/`#n#` graph nodes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dnull"></a>`DNull` |  |  |
| <a name="con-dbool"></a>`DBool` | `bool` |  |
| <a name="con-dchar"></a>`DChar` | `int` |  |
| <a name="con-dstr"></a>`DStr` | `string` |  |
| <a name="con-dsym"></a>`DSym` | `string` |  |
| <a name="con-dnum"></a>`DNum` | `num_lit` |  |
| <a name="con-dbytevec"></a>`DBytevec` | `Word8Vector.vector` |  |
| <a name="con-dpair"></a>`DPair` | `datum * datum` |  |
| <a name="con-dvec"></a>`DVec` | `datum vector` |  |
| <a name="con-dlabeldef"></a>`DLabelDef` | `int * datum` |  |
| <a name="con-dlabelref"></a>`DLabelRef` | `int` |  |

### <a name="type-spanned_node"></a>`spanned_node`

```sml
datatype spanned_node =
    SNull
  | SBool of bool
  | SChar of int
  | SStr of string
  | SSym of string
  | SNum of num_lit
  | SBytevec of Word8Vector.vector
  | SPair of spanned * spanned
  | SVec of spanned vector
  | SLabelDef of int * spanned
  | SLabelRef of int
```

Spanned datum node paired with its source span at every level.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-snull"></a>`SNull` |  |  |
| <a name="con-sbool"></a>`SBool` | `bool` |  |
| <a name="con-schar"></a>`SChar` | `int` |  |
| <a name="con-sstr"></a>`SStr` | `string` |  |
| <a name="con-ssym"></a>`SSym` | `string` |  |
| <a name="con-snum"></a>`SNum` | `num_lit` |  |
| <a name="con-sbytevec"></a>`SBytevec` | `Word8Vector.vector` |  |
| <a name="con-spair"></a>`SPair` | `spanned * spanned` |  |
| <a name="con-svec"></a>`SVec` | `spanned vector` |  |
| <a name="con-slabeldef"></a>`SLabelDef` | `int * spanned` |  |
| <a name="con-slabelref"></a>`SLabelRef` | `int` |  |

### <a name="type-spanned"></a>`spanned`

```sml
datatype spanned = Spanned of spanned_node * ScmSource.span
```

A datum node annotated with its source span.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-spanned"></a>`Spanned` | `spanned_node * ScmSource.span` |  |

## Conversions and structural equality

### <a name="val-spanof"></a>`spanOf`

```sml
val spanOf : spanned -> ScmSource.span
```

`spanOf sp` returns the source span attached to `sp`.

### <a name="val-nodeof"></a>`nodeOf`

```sml
val nodeOf : spanned -> spanned_node
```

`nodeOf sp` returns the underlying node of `sp`.

### <a name="val-todatum"></a>`toDatum`

```sml
val toDatum : spanned -> datum
```

`toDatum sp` strips all source spans from `sp`.

### <a name="val-fromdatum"></a>`fromDatum`

```sml
val fromDatum : datum -> spanned
```

`fromDatum d` wraps `d` with [`ScmSource.noSpan`](../sig/SCM_SOURCE.md#val-nospan) at every node.

### <a name="val-realliteq"></a>`realLitEq`

```sml
val realLitEq : real_lit * real_lit -> bool
```

`realLitEq (a, b)` tests structural equality of [`real_lit`](#type-real_lit) values,
distinguishing `+0.0` from `-0.0` and treating identically signed NaNs
as equal.

### <a name="val-numliteq"></a>`numLitEq`

```sml
val numLitEq : num_lit * num_lit -> bool
```

`numLitEq (a, b)` tests structural equality of [`num_lit`](#type-num_lit) values.

### <a name="val-equal"></a>`equal`

```sml
val equal : datum * datum -> bool
```

`equal (a, b)` tests structural equality of two datums.

---

<sub>Generated by runedoc from lib/language/scheme/syntax/scm\_datum\_sig.sml; do not edit.</sub>
