# signature PL_AST

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_AST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/syntax/ast\_sig.sml](../../../../../lib/language/prolog/syntax/ast_sig.sml) |

## Synopsis

```sml
signature PL_AST
structure PlAst :> PL_AST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlAst`](../str/PlAst.md) |  | [lib/language/prolog/syntax/ast.sml](../../../../../lib/language/prolog/syntax/ast.sml) |

Abstract syntax trees for Prolog terms and source files.

Lists are represented canonically as `Atom ("[]", span)` and
`Compound (".", [head, tail], span)`, and curly-bracketed terms as
`Compound ("{}", [inner], span)`, keeping sugar and canonical syntax
identical across parsing, analysis, and printing.

## Interface

<pre>
signature PL_AST =
sig
  datatype <a href="#type-term">term</a> =
      <a href="#con-var">Var</a> of string * PlSource.span
    | <a href="#con-anon">Anon</a> of PlSource.span
    | <a href="#con-atom">Atom</a> of string * PlSource.span
    | <a href="#con-int">Int</a> of IntInf.int * PlSource.span
    | <a href="#con-float">Float</a> of real * PlSource.span
    | <a href="#con-rat">Rat</a> of (IntInf.int * IntInf.int) * PlSource.span
    | <a href="#con-string">String</a> of string * PlSource.span
    | <a href="#con-compound">Compound</a> of string * term list * PlSource.span
    | <a href="#con-dict">Dict</a> of term * (string * term) list * PlSource.span
  datatype <a href="#type-program_item">program_item</a> =
      <a href="#con-directive">Directive</a> of term * PlSource.span
    | <a href="#con-clause">Clause</a> of term * PlSource.span
  val <a href="#val-spanof">spanOf</a> : term -&gt; PlSource.span
  val <a href="#val-itemspan">itemSpan</a> : program_item -&gt; PlSource.span
  val <a href="#val-mknil">mkNil</a> : PlSource.span -&gt; term
  val <a href="#val-mkcons">mkCons</a> : term * term * PlSource.span -&gt; term
  val <a href="#val-mklist">mkList</a> : term list * PlSource.span -&gt; term
  val <a href="#val-mklisttail">mkListTail</a> : term list * term * PlSource.span -&gt; term
  val <a href="#val-mkcurly">mkCurly</a> : term * PlSource.span -&gt; term
  val <a href="#val-aslist">asList</a> : term -&gt; (term list * term option) option
  val <a href="#val-equal">equal</a> : term * term -&gt; bool
  val <a href="#val-itemequal">itemEqual</a> : program_item * program_item -&gt; bool
  val <a href="#val-stripspans">stripSpans</a> : term -&gt; term
end
</pre>

### <a name="type-term"></a>`term`

```sml
datatype term =
    Var of string * PlSource.span
  | Anon of PlSource.span
  | Atom of string * PlSource.span
  | Int of IntInf.int * PlSource.span
  | Float of real * PlSource.span
  | Rat of (IntInf.int * IntInf.int) * PlSource.span
  | String of string * PlSource.span
  | Compound of string * term list * PlSource.span
  | Dict of term * (string * term) list * PlSource.span
```

A parsed Prolog term carrying its source span.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-var"></a>`Var` | `string * PlSource.span` | named logic variable |
| <a name="con-anon"></a>`Anon` | `PlSource.span` | anonymous variable `_` |
| <a name="con-atom"></a>`Atom` | `string * PlSource.span` | atom |
| <a name="con-int"></a>`Int` | `IntInf.int * PlSource.span` | arbitrary-precision integer |
| <a name="con-float"></a>`Float` | `real * PlSource.span` | IEEE-754 binary64 float |
| <a name="con-rat"></a>`Rat` | `(IntInf.int * IntInf.int) * PlSource.span` | SWI-7 rational `(num, den)` |
| <a name="con-string"></a>`String` | `string * PlSource.span` | SWI-7 atomic string |
| <a name="con-compound"></a>`Compound` | `string * term list * PlSource.span` | compound term `f(t1, ..., tn)` |
| <a name="con-dict"></a>`Dict` | `term * (string * term) list * PlSource.span` | SWI-7 dict `Tag{k1:v1, ...}` |

### <a name="type-program_item"></a>`program_item`

```sml
datatype program_item =
    Directive of term * PlSource.span
  | Clause of term * PlSource.span
```

A top-level item read from a Prolog source file.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-directive"></a>`Directive` | `term * PlSource.span` | `:- Goal.` directive with unwrapped `Goal` |
| <a name="con-clause"></a>`Clause` | `term * PlSource.span` | fact, rule `H :- B.`, or DCG rule `H --> B.` |

### <a name="val-spanof"></a>`spanOf`

```sml
val spanOf : term -> PlSource.span
```

`spanOf t` is the source span attached to term `t`.

### <a name="val-itemspan"></a>`itemSpan`

```sml
val itemSpan : program_item -> PlSource.span
```

`itemSpan item` is the source span attached to program item `item`.

### <a name="val-mknil"></a>`mkNil`

```sml
val mkNil : PlSource.span -> term
```

`mkNil sp` constructs the empty list atom `Atom ("[]", sp)`.

### <a name="val-mkcons"></a>`mkCons`

```sml
val mkCons : term * term * PlSource.span -> term
```

`mkCons (head, tail, sp)` constructs the canonical list cell
`Compound (".", [head, tail], sp)`.

### <a name="val-mklist"></a>`mkList`

```sml
val mkList : term list * PlSource.span -> term
```

`mkList (elems, sp)` builds a proper canonical list ending in `Atom ("[]", sp)`.

### <a name="val-mklisttail"></a>`mkListTail`

```sml
val mkListTail : term list * term * PlSource.span -> term
```

`mkListTail (elems, tail, sp)` builds a canonical list with explicit `tail`.

### <a name="val-mkcurly"></a>`mkCurly`

```sml
val mkCurly : term * PlSource.span -> term
```

`mkCurly (inner, sp)` constructs `Compound ("{}", [inner], sp)`.

### <a name="val-aslist"></a>`asList`

```sml
val asList : term -> (term list * term option) option
```

`asList t` decomposes a canonical list into its elements and optional tail.

Returns `SOME (elems, NONE)` for a proper list, `SOME (elems, SOME tail)`
for an improper list, or `NONE` if `t` is neither `[]` nor `.`/2.

### <a name="val-equal"></a>`equal`

```sml
val equal : term * term -> bool
```

`equal (a, b)` tests structural equality of terms `a` and `b`, ignoring
source spans and distinguishing signed floating-point zeros.

### <a name="val-itemequal"></a>`itemEqual`

```sml
val itemEqual : program_item * program_item -> bool
```

`itemEqual (a, b)` tests structural equality of program items ignoring spans.

### <a name="val-stripspans"></a>`stripSpans`

```sml
val stripSpans : term -> term
```

`stripSpans t` replaces every source span in `t` with [`PlSource.noSpan`](../sig/PL_SOURCE.md#val-nospan).

---

<sub>Generated by runedoc from lib/language/prolog/syntax/ast\_sig.sml; do not edit.</sub>
